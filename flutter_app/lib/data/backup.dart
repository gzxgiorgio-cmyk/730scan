// Backup e ripristino nello stesso formato della web app (versione 4), anche cifrato con password:
// un backup fatto dalla web app si apre qui e viceversa.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../core/backup/crypto.dart';
import '../core/parse/rules.g.dart' show CAT_META;
import 'calc.dart';
import 'models.dart';

const _iterations = 250000;

/// Categorie delle prime versioni della web app → righi attuali (come migrateCategory).
const _legacyCat = {
  'E1': 'E1', 'E2': 'E1', 'E3': 'E1', 'E4': 'E1', 'E5': 'E1', 'E6': 'E8-15', 'E7': 'E8-12', 'E8': 'E7', //
  'E9': 'E8-36', 'E10': 'E41', 'E11': 'ND', 'farmaci': 'E1', 'visite': 'E1', 'ricoveri': 'E1', 'protesi': 'E1',
  'disabilita': 'E8-15', 'istruzione': 'E8-12', 'mutuo': 'E7', 'assicurazioni': 'E8-36', 'ristrutturazione': 'E41',
  'altro': 'ND',
};

/// Il backup è cifrato e serve la password (o quella data è sbagliata).
class NeedsPassword implements Exception {
  final bool wrong;
  const NeedsPassword({this.wrong = false});
  @override
  String toString() => wrong ? 'Password errata o file danneggiato' : 'Il backup è cifrato: serve la password';
}

/// Contenuto letto da un backup, pronto da aggiungere all'archivio.
class BackupContent {
  final List<Expense> expenses;
  final List<Person> people;

  /// Foto per id del documento (byte e estensione), da salvare nella cartella dell'archivio.
  final Map<String, (Uint8List, String)> images;

  /// Dati del calcolo del 730 per anno.
  final List<CalcProfile> profiles;
  const BackupContent(this.expenses, this.people, this.images, {this.profiles = const []});
}

String _dataUrl(Uint8List b) {
  final png = b.length > 4 && b[0] == 0x89 && b[1] == 0x50;
  final webp = b.length > 12 && b[8] == 0x57 && b[9] == 0x45;
  return 'data:image/${png ? 'png' : webp ? 'webp' : 'jpeg'};base64,${base64.encode(b)}';
}

double _num(Object? v) {
  final d = v is num ? v.toDouble() : double.tryParse('$v'.replaceAll(',', '.')) ?? 0;
  return d.isFinite && d > 0 ? (d * 100).round() / 100 : 0;
}

String _str(Object? v, int max) {
  final s = v is String ? v.trim() : '';
  return s.length > max ? s.substring(0, max) : s;
}

/// Prepara il JSON del backup (in chiaro). [readImage] legge i byte della foto di un documento.
String buildBackupJson(List<Expense> expenses, List<Person> people, Uint8List? Function(Expense) readImage,
    {List<CalcProfile> profiles = const []}) {
  final docs = <Map<String, Object?>>[];
  for (final e in expenses) {
    final img = readImage(e);
    docs.add({
      'id': e.id,
      'date': e.date,
      'type': e.type,
      'category': e.category,
      'catv': 2,
      'supplier': e.supplier,
      'supplierVat': e.supplierVat,
      'amount': e.amount,
      'deductible': e.deductible ?? e.amount,
      'refund': e.refund,
      'refundAll': e.refundAll,
      'cf': e.cf,
      'summary': e.summary,
      'note': e.note,
      'ocr': e.rawText,
      'posText': e.posText ?? '',
      'posAmount': e.posAmount,
      'pay': e.pay,
      if (e.proposed.isNotEmpty) 'proposed': e.proposed,
      if (e.learned.isNotEmpty) 'learned': e.learned,
      'fiscalYear': '${e.fiscalYear}',
      'created': e.createdAt.toUtc().toIso8601String(),
      'image': img == null ? '' : _dataUrl(img),
    });
  }
  return const JsonEncoder.withIndent(' ').convert({
    'app': '730scan',
    'version': 4,
    'exported': DateTime.now().toUtc().toIso8601String(),
    'people': [for (final p in people) p.toJson()],
    'docs': docs,
    'profiles': [for (final p in profiles) p.toJson()],
  });
}

/// Cifra il backup come la web app (PBKDF2-SHA256 250.000 iterazioni, AES-256-GCM).
String encryptBackup(String json, String password, {Random? rnd}) {
  final r = rnd ?? Random.secure();
  final salt = Uint8List.fromList(List.generate(16, (_) => r.nextInt(256)));
  final iv = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
  final key = pbkdf2(utf8.encode(password), salt, _iterations, 32);
  final data = aesGcmEncrypt(key, iv, utf8.encode(json));
  return jsonEncode({
    'app': '730scan',
    'enc': 1,
    'kdf': 'PBKDF2-SHA256',
    'iter': _iterations,
    'salt': base64.encode(salt),
    'iv': base64.encode(iv),
    'data': base64.encode(data),
  });
}

/// Legge un backup della web app o di questa app. Lancia [NeedsPassword] se è cifrato e la password
/// manca o è sbagliata, FormatException se il file non è un backup.
BackupContent readBackup(String text, {String? password, int? fallbackYear}) {
  Object? j;
  try {
    j = jsonDecode(text);
  } catch (_) {
    throw const FormatException('il file non è un backup di 730scan');
  }
  if (j is Map && j['enc'] == 1) {
    if (password == null || password.isEmpty) throw const NeedsPassword();
    final it = (j['iter'] as num?)?.toInt() ?? 0;
    if (it < 100000 || it > 2000000) throw const FormatException('formato non valido');
    try {
      final key = pbkdf2(utf8.encode(password), base64.decode(j['salt'] as String), it, 32);
      j = jsonDecode(
          utf8.decode(aesGcmDecrypt(key, base64.decode(j['iv'] as String), base64.decode(j['data'] as String))));
    } on NeedsPassword {
      rethrow;
    } catch (_) {
      throw const NeedsPassword(wrong: true);
    }
  }
  final docs = j is List ? j : (j is Map ? j['docs'] : null);
  final ppl = j is Map ? (j['people'] as List? ?? const []) : const [];
  if (docs is! List) throw const FormatException('il file non è un backup di 730scan');
  if (docs.length > 20000 || ppl.length > 200) throw const FormatException('file troppo grande');

  final cfRe = RegExp(r'^[A-Z0-9]{16}$'), dateRe = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  final year = fallbackYear ?? DateTime.now().year;
  final expenses = <Expense>[];
  final images = <String, (Uint8List, String)>{};
  var n = 0;
  for (final d in docs) {
    if (d is! Map) continue;
    final rawId = d['id'];
    final id = (rawId is String && RegExp(r'^[\w.\-]{1,64}$').hasMatch(rawId)) || (rawId is num && rawId.isFinite)
        ? '$rawId'
        : 'imp${DateTime.now().microsecondsSinceEpoch}_${n++}';
    final amount = _num(d['amount']);
    final dedRaw = d['deductible'];
    final cat = d['category'] is String ? d['category'] as String : '';
    final category =
        d['catv'] == 2 && CAT_META.containsKey(cat) ? cat : _legacyCat[cat] ?? (CAT_META.containsKey(cat) ? cat : 'ND');
    final date = d['date'] is String && dateRe.hasMatch(d['date'] as String) ? d['date'] as String : '';
    final fy = int.tryParse('${d['fiscalYear'] ?? ''}') ?? (date.isNotEmpty ? int.parse(date.substring(0, 4)) : year);
    final cf =
        d['cf'] is String && cfRe.hasMatch((d['cf'] as String).toUpperCase()) ? (d['cf'] as String).toUpperCase() : '';
    final pa = d['posAmount'];
    final type = d['type'] is String ? d['type'] as String : 'altro';
    expenses.add(Expense(
      id: id,
      createdAt: DateTime.tryParse('${d['created'] ?? ''}')?.toLocal() ?? DateTime.now(),
      date: date,
      fiscalYear: fy,
      type: type,
      category: category,
      amount: amount,
      deductible: dedRaw == null || dedRaw == '' ? null : _num(dedRaw),
      refund: _num(d['refund']),
      refundAll: d['refundAll'] == true,
      cf: cf,
      supplier: _str(d['supplier'], 200),
      supplierVat: _str(d['supplierVat'], 40),
      summary: _str(d['summary'], 300),
      note: _str(d['note'], 1000),
      rawText: _str(d['ocr'], 30000),
      posText: _str(d['posText'], 2000).isEmpty ? null : _str(d['posText'], 2000),
      posAmount: pa == null || pa == '' || _num(pa) <= 0 ? null : _num(pa),
      pay: payValue(d['pay']),
      proposed: Expense.fieldsFromJson(d['proposed']),
      learned: Expense.fieldsFromJson(d['learned']),
    ));
    final img = d['image'] is String ? dataImage(d['image'] as String) : null;
    if (img != null) images[id] = img;
  }
  final people = <Person>[];
  for (final p in ppl) {
    if (p is! Map || p['cf'] is! String) continue;
    final cf = (p['cf'] as String).toUpperCase();
    if (!cfRe.hasMatch(cf) || people.any((x) => x.cf == cf)) continue;
    final rel = p['rel'];
    final birth = p['birth'];
    people.add(Person(_str(p['name'], 80), cf,
        rel: rel is String && const ['dich', 'con', 'fig', 'alt', 'nc'].contains(rel) ? rel : '',
        birth: birth is String && dateRe.hasMatch(birth) ? birth : '',
        dis: p['dis'] == true,
        quota: p['quota'] == 50 || p['quota'] == '50' ? 50 : 100,
        inc: Person.incomesFromJson(p['inc']),
        conv: p['conv'] != false));
  }
  final profiles = <CalcProfile>[];
  if (j is Map && j['profiles'] is List) {
    for (final x in (j['profiles'] as List).take(50)) {
      final pr = CalcProfile.fromJson(x);
      if (pr != null && !profiles.any((q) => q.year == pr.year)) profiles.add(pr);
    }
  }
  return BackupContent(expenses, people, images, profiles: profiles);
}

/// Byte della foto di un documento salvato (null se non c'è o non si legge).
Uint8List? readImageFile(Expense e) {
  final f = e.imageFile;
  if (f == null || f.isEmpty) return null;
  try {
    return File(f).readAsBytesSync();
  } catch (_) {
    return null;
  }
}

/// Foto nel backup: «data:image/jpeg;base64,...». Si legge senza espressioni regolari: su foto di milioni di
/// caratteri un'espressione come `(.+)$` esaurisce la memoria del motore e l'app si ferma con «Stack Overflow».
(Uint8List, String)? dataImage(String s) {
  const pre = 'data:image/';
  if (!s.startsWith(pre)) return null;
  final k = s.indexOf(';base64,', pre.length);
  if (k < 0 || k > pre.length + 8) return null;
  final mime = s.substring(pre.length, k);
  if (!const {'jpeg', 'png', 'webp', 'gif'}.contains(mime)) return null;
  var b = s.substring(k + 8);
  // spazi e a capo (alcuni programmi spezzano le righe) si tolgono carattere per carattere
  if (b.codeUnits.any((c) => c <= 32)) b = String.fromCharCodes(b.codeUnits.where((c) => c > 32));
  if (b.isEmpty) return null;
  try {
    return (base64.decode(b), mime == 'jpeg' ? 'jpg' : mime);
  } catch (_) {
    return null;
  }
}
