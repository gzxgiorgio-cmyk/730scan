// Lettura minima di un file Excel 97-2003 (.xls, formato BIFF8 dentro un contenitore OLE):
// il primo foglio come righe di celle (testo o numero). È il formato dell'elenco «documenti di spesa»
// che si scarica dal Sistema Tessera Sanitaria.
import 'dart:typed_data';

/// Vero se i byte sono un contenitore OLE (i vecchi file di Office: .xls, .doc).
bool isOleFile(Uint8List b) =>
    b.length >= 8 &&
    b[0] == 0xD0 &&
    b[1] == 0xCF &&
    b[2] == 0x11 &&
    b[3] == 0xE0 &&
    b[4] == 0xA1 &&
    b[5] == 0xB1 &&
    b[6] == 0x1A &&
    b[7] == 0xE1;

const _endOfChain = 0xFFFFFFFE;

/// Flusso «Workbook» (o «Book») del contenitore OLE.
Uint8List _workbookStream(Uint8List b) {
  if (!isOleFile(b)) throw const FormatException('il file non è un Excel .xls');
  final bd = ByteData.sublistView(b);
  int u16(int o) => bd.getUint16(o, Endian.little);
  int u32(int o) => bd.getUint32(o, Endian.little);
  final secSize = 1 << u16(30), miniSize = 1 << u16(32);
  final dirStart = u32(48), cutoff = u32(56), miniFatStart = u32(60), difatStart = u32(68), difatCount = u32(72);
  int secOff(int s) => 512 + s * secSize;
  // settori della FAT: i primi 109 nell'intestazione, gli altri nella catena DIFAT
  final fatSecs = <int>[];
  for (var i = 0; i < 109; i++) {
    final s = u32(76 + 4 * i);
    if (s < 0xFFFFFFFA) fatSecs.add(s);
  }
  var d = difatStart;
  for (var k = 0; k < difatCount && d < 0xFFFFFFFA; k++) {
    final o = secOff(d);
    for (var i = 0; i < secSize ~/ 4 - 1; i++) {
      final s = u32(o + 4 * i);
      if (s < 0xFFFFFFFA) fatSecs.add(s);
    }
    d = u32(o + secSize - 4);
  }
  final fat = <int>[];
  for (final s in fatSecs) {
    final o = secOff(s);
    if (o + secSize > b.length) break;
    for (var i = 0; i < secSize ~/ 4; i++) {
      fat.add(u32(o + 4 * i));
    }
  }
  Uint8List chain(int start, {int? size}) {
    final out = BytesBuilder(copy: false);
    var s = start, guard = 0;
    while (s != _endOfChain && s < fat.length && guard++ < fat.length) {
      final o = secOff(s);
      if (o >= b.length) break;
      out.add(Uint8List.sublistView(b, o, (o + secSize).clamp(0, b.length)));
      s = fat[s];
    }
    final all = out.toBytes();
    return size == null || size >= all.length ? all : Uint8List.sublistView(all, 0, size);
  }

  final dir = chain(dirStart);
  final dd = ByteData.sublistView(dir);
  int? found, foundSize;
  late int rootStart, rootSize;
  for (var e = 0; e + 128 <= dir.length; e += 128) {
    final nameLen = dd.getUint16(e + 64, Endian.little);
    final type = dir[e + 66];
    if (type == 0 || nameLen < 2) continue;
    final name = String.fromCharCodes([
      for (var i = 0; i < (nameLen ~/ 2) - 1; i++) dd.getUint16(e + 2 * i, Endian.little),
    ]);
    final start = dd.getUint32(e + 116, Endian.little), size = dd.getUint32(e + 120, Endian.little);
    if (type == 5) {
      rootStart = start;
      rootSize = size;
    } else if (type == 2 && (name == 'Workbook' || name == 'Book') && found == null) {
      found = start;
      foundSize = size;
    }
  }
  if (found == null) throw const FormatException('il file .xls non contiene un foglio di lavoro');
  if (foundSize! >= cutoff) return chain(found, size: foundSize);
  // flusso piccolo: sta nel mini-flusso della radice
  final mini = chain(rootStart, size: rootSize);
  final miniFatBytes = chain(miniFatStart);
  final mf = ByteData.sublistView(miniFatBytes);
  final out = BytesBuilder(copy: false);
  var s = found, guard = 0;
  while (s != _endOfChain && 4 * s + 4 <= miniFatBytes.length && guard++ < 1 << 20) {
    final o = s * miniSize;
    if (o >= mini.length) break;
    out.add(Uint8List.sublistView(mini, o, (o + miniSize).clamp(0, mini.length)));
    s = mf.getUint32(4 * s, Endian.little);
  }
  final all = out.toBytes();
  return foundSize < all.length ? Uint8List.sublistView(all, 0, foundSize) : all;
}

/// Pezzi di un record con i suoi CONTINUE: le stringhe possono spezzarsi a cavallo.
class _Pieces {
  final List<Uint8List> parts;
  int i = 0, p = 0;
  _Pieces(this.parts);
  bool get done => i >= parts.length;
  void _next() {
    while (i < parts.length && p >= parts[i].length) {
      i++;
      p = 0;
    }
  }

  int byte() {
    _next();
    if (done) throw const FormatException('record troncato');
    return parts[i][p++];
  }

  int u16() => byte() | (byte() << 8);
  int u32() => u16() | (u16() << 16);
  void skip(int n) {
    for (var k = 0; k < n; k++) {
      byte();
    }
  }

  /// Stringa Unicode di Excel (XLUnicodeRichExtendedString).
  String string() {
    final cch = u16();
    var flags = byte();
    final rich = flags & 8 != 0 ? u16() : 0;
    final ext = flags & 4 != 0 ? u32() : 0;
    final out = StringBuffer();
    var left = cch;
    while (left > 0) {
      _next();
      if (done) break;
      final wide = flags & 1 != 0;
      while (left > 0 && p < parts[i].length) {
        if (wide) {
          if (p + 1 >= parts[i].length) break;
          out.writeCharCode(parts[i][p] | (parts[i][p + 1] << 8));
          p += 2;
        } else {
          out.writeCharCode(parts[i][p++]);
        }
        left--;
      }
      if (left > 0) {
        // la stringa continua nel CONTINUE successivo, che ricomincia con un nuovo byte di opzioni
        i++;
        p = 0;
        if (done) break;
        flags = parts[i][p++];
      }
    }
    skip(4 * rich + ext);
    return out.toString();
  }
}

double _rk(int v) {
  final div = v & 1 != 0;
  double x;
  if (v & 2 != 0) {
    x = (v >> 2).toSigned(30).toDouble();
  } else {
    final bd = ByteData(8)..setUint32(4, v & 0xFFFFFFFC, Endian.little);
    x = bd.getFloat64(0, Endian.little);
  }
  return div ? x / 100 : x;
}

/// Righe del primo foglio: ogni cella è String o double; le celle vuote sono ''.
List<List<Object>> readXlsRows(Uint8List bytes) {
  final w = _workbookStream(bytes);
  final bd = ByteData.sublistView(w);
  // record: tipo, lunghezza, dati
  final recs = <(int, int, Uint8List)>[]; // (tipo, posizione, dati)
  for (var o = 0; o + 4 <= w.length;) {
    final t = bd.getUint16(o, Endian.little), n = bd.getUint16(o + 2, Endian.little);
    if (o + 4 + n > w.length) break;
    recs.add((t, o, Uint8List.sublistView(w, o + 4, o + 4 + n)));
    o += 4 + n;
  }
  List<Uint8List> withContinue(int k) => [
        recs[k].$3,
        for (var j = k + 1; j < recs.length && recs[j].$1 == 0x3C; j++) recs[j].$3,
      ];
  if (recs.isEmpty || recs.first.$1 != 0x809) throw const FormatException('il file .xls non è leggibile');
  final bof = ByteData.sublistView(recs.first.$3);
  if (recs.first.$3.length >= 2 && bof.getUint16(0, Endian.little) != 0x600) {
    throw const FormatException('formato Excel troppo vecchio (prima del 97)');
  }
  final sst = <String>[];
  int? sheetPos;
  for (var k = 0; k < recs.length; k++) {
    final (t, _, data) = recs[k];
    if (t == 0x0A) break; // fine della parte generale
    if (t == 0xFC) {
      final r = _Pieces(withContinue(k));
      r.u32();
      final n = r.u32();
      for (var j = 0; j < n && !r.done; j++) {
        sst.add(r.string());
      }
    } else if (t == 0x85 && sheetPos == null && data.length >= 6) {
      // BOUNDSHEET: solo i fogli di lavoro normali (tipo 0)
      if (data[5] == 0) sheetPos = ByteData.sublistView(data).getUint32(0, Endian.little);
    }
  }
  if (sheetPos == null) throw const FormatException('il file .xls non contiene fogli');
  final cells = <int, Map<int, Object>>{};
  void put(int r, int c, Object v) => (cells[r] ??= {})[c] = v;
  var k = recs.indexWhere((x) => x.$2 == sheetPos);
  if (k < 0) throw const FormatException('foglio non trovato');
  ({int r, int c})? pendingFormula;
  for (k++; k < recs.length; k++) {
    final (t, _, data) = recs[k];
    if (t == 0x0A) break;
    final d = ByteData.sublistView(data);
    int u16(int o) => d.getUint16(o, Endian.little);
    switch (t) {
      case 0xFD: // LABELSST
        final i = d.getUint32(6, Endian.little);
        put(u16(0), u16(2), i < sst.length ? sst[i] : '');
      case 0x203: // NUMBER
        put(u16(0), u16(2), d.getFloat64(6, Endian.little));
      case 0x27E: // RK
        put(u16(0), u16(2), _rk(d.getUint32(6, Endian.little)));
      case 0xBD: // MULRK
        final r = u16(0), first = u16(2), n = (data.length - 6) ~/ 6;
        for (var j = 0; j < n; j++) {
          put(r, first + j, _rk(d.getUint32(4 + 6 * j + 2, Endian.little)));
        }
      case 0x204: // LABEL
        put(u16(0), u16(2), _Pieces([Uint8List.sublistView(data, 6)]).string());
      case 0x06: // FORMULA: valore già calcolato
        if (u16(12) == 0xFFFF) {
          if (data[6] == 0) pendingFormula = (r: u16(0), c: u16(2));
        } else {
          put(u16(0), u16(2), d.getFloat64(6, Endian.little));
        }
      case 0x207: // STRING (risultato testuale della formula precedente)
        final f = pendingFormula;
        if (f != null) put(f.r, f.c, _Pieces(withContinue(k)).string());
        pendingFormula = null;
    }
  }
  if (cells.isEmpty) return [];
  final maxRow = cells.keys.reduce((a, b) => a > b ? a : b);
  return [
    for (var r = 0; r <= maxRow; r++)
      () {
        final m = cells[r];
        if (m == null || m.isEmpty) return <Object>[];
        final maxCol = m.keys.reduce((a, b) => a > b ? a : b);
        return [for (var c = 0; c <= maxCol; c++) m[c] ?? ''];
      }(),
  ];
}
