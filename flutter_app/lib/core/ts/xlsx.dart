// Lettura minima di un file Excel (.xlsx): il primo foglio come righe di celle (testo o numero).
// Basta per l'elenco delle spese sanitarie scaricato dal 730 precompilato.
import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

/// File dentro lo zip: nome → byte (solo quelli che servono, decompressi su richiesta).
Map<String, Uint8List Function()> _zipEntries(Uint8List b) {
  final bd = ByteData.sublistView(b);
  // fine della directory centrale
  var eocd = -1;
  for (var i = b.length - 22; i >= 0 && i >= b.length - 65557; i--) {
    if (bd.getUint32(i, Endian.little) == 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw const FormatException('il file non è un Excel .xlsx');
  final count = bd.getUint16(eocd + 10, Endian.little);
  var p = bd.getUint32(eocd + 16, Endian.little);
  final out = <String, Uint8List Function()>{};
  for (var k = 0; k < count; k++) {
    if (bd.getUint32(p, Endian.little) != 0x02014b50) break;
    final method = bd.getUint16(p + 10, Endian.little);
    final csize = bd.getUint32(p + 20, Endian.little);
    final nlen = bd.getUint16(p + 28, Endian.little);
    final elen = bd.getUint16(p + 30, Endian.little);
    final clen = bd.getUint16(p + 32, Endian.little);
    final local = bd.getUint32(p + 42, Endian.little);
    final name = utf8.decode(b.sublist(p + 46, p + 46 + nlen), allowMalformed: true);
    out[name] = () {
      final ln = bd.getUint16(local + 26, Endian.little), le = bd.getUint16(local + 28, Endian.little);
      final start = local + 30 + ln + le;
      final data = Uint8List.sublistView(b, start, start + csize);
      if (method == 0) return Uint8List.fromList(data);
      if (method == 8) return Uint8List.fromList(ZLibDecoder(raw: true).convert(data));
      throw const FormatException('compressione non supportata');
    };
    p += 46 + nlen + elen + clen;
  }
  return out;
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)))
    .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)))
    .replaceAll('&amp;', '&');

/// Testo di un elemento con eventuali pezzi `t` (anche in rich text).
String _texts(String xml) =>
    _unescape(RegExp(r'<t(?:\s[^>]*)?>([\s\S]*?)</t>').allMatches(xml).map((m) => m[1]!).join());

int _col(String ref) {
  var n = 0;
  for (final c in ref.codeUnits) {
    if (c < 65 || c > 90) break;
    n = n * 26 + (c - 64);
  }
  return n - 1;
}

/// Righe del primo foglio: ogni cella è String o double; le celle vuote sono ''.
List<List<Object>> readXlsxRows(Uint8List bytes) {
  final z = _zipEntries(bytes);
  String text(String name) => utf8.decode(z[name]!(), allowMalformed: true);
  final shared = <String>[];
  if (z.containsKey('xl/sharedStrings.xml')) {
    for (final m in RegExp(r'<si>([\s\S]*?)</si>').allMatches(text('xl/sharedStrings.xml'))) {
      shared.add(_texts(m[1]!));
    }
  }
  // primo foglio secondo il workbook
  var sheet = 'xl/worksheets/sheet1.xml';
  if (z.containsKey('xl/workbook.xml') && z.containsKey('xl/_rels/workbook.xml.rels')) {
    final first = RegExp(r'<sheet\b[^>]*\br:id="([^"]+)"').firstMatch(text('xl/workbook.xml'));
    if (first != null) {
      final rel = RegExp('<Relationship\\b[^>]*Id="${RegExp.escape(first[1]!)}"[^>]*Target="([^"]+)"')
              .firstMatch(text('xl/_rels/workbook.xml.rels')) ??
          RegExp('<Relationship\\b[^>]*Target="([^"]+)"[^>]*Id="${RegExp.escape(first[1]!)}"')
              .firstMatch(text('xl/_rels/workbook.xml.rels'));
      if (rel != null) {
        final t = rel[1]!;
        final path = t.startsWith('/') ? t.substring(1) : 'xl/$t';
        if (z.containsKey(path)) sheet = path;
      }
    }
  }
  if (!z.containsKey(sheet)) throw const FormatException('foglio non trovato');
  final rows = <List<Object>>[];
  for (final rm in RegExp(r'<row\b[^>]*>([\s\S]*?)</row>').allMatches(text(sheet))) {
    final row = <Object>[];
    for (final cm in RegExp(r'<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)').allMatches(rm[1]!)) {
      final attrs = cm[1]!, body = cm[2] ?? '';
      final ref = RegExp(r'\br="([A-Z]+)\d+"').firstMatch(attrs)?[1];
      final type = RegExp(r'\bt="(\w+)"').firstMatch(attrs)?[1] ?? 'n';
      final v = RegExp(r'<v>([\s\S]*?)</v>').firstMatch(body)?[1];
      Object val = '';
      if (type == 's' && v != null) {
        final i = int.tryParse(v);
        val = i != null && i < shared.length ? shared[i] : '';
      } else if (type == 'inlineStr') {
        val = _texts(body);
      } else if (type == 'str' || type == 'e') {
        val = v == null ? '' : _unescape(v);
      } else if (type == 'b') {
        val = v == '1' ? 'TRUE' : 'FALSE';
      } else if (v != null) {
        val = double.tryParse(v) ?? _unescape(v);
      }
      final col = ref == null ? row.length : _col(ref);
      while (row.length < col) {
        row.add('');
      }
      if (row.length == col) {
        row.add(val);
      } else {
        row[col] = val;
      }
    }
    rows.add(row);
  }
  return rows;
}
