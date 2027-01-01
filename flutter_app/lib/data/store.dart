import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'backup.dart';
import 'calc.dart';
import 'models.dart';

/// Archivio locale: un file JSON nella cartella documenti dell'app, più le foto. Niente server.
class Store extends ChangeNotifier {
  final Directory dir;
  final bool _memory;
  final List<Expense> expenses = [];

  /// Nome del fornitore per partita IVA, dai documenti già salvati (il più recente vince).
  Map<String, String> get suppliersByVat {
    final m = <String, String>{};
    final sorted = [...expenses]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    for (final e in sorted) {
      if (e.supplierVat.length == 11 && e.supplier.trim().isNotEmpty) m[e.supplierVat] = e.supplier.trim();
    }
    return m;
  }

  final List<Person> people = [];

  /// Dati del calcolo del 730 per anno d'imposta (redditi, aliquote, rate, CU).
  final Map<String, CalcProfile> profiles = {};

  /// Ultimo backup salvato (millisecondi dal 1970), 0 se mai.
  int lastBackup = 0;

  /// Guida dei primi passi nascosta dall'utente.
  bool guideHidden = false;

  /// Aspetto: 'auto' (come il sistema), 'light' o 'dark'.
  String look = 'auto';

  /// Colore principale (teal, blue, green, violet, rose) e dimensione del testo (m, l, xl).
  String accent = 'teal';
  String textSize = 'm';

  /// Stile dell'app: 'classico' (quello di sempre) o 'registro' (blu inchiostro, caratteri Inter e Manrope).
  String style = 'classico';

  Store._(this.dir, [this._memory = false]);

  /// Archivio solo in memoria, senza scritture su disco (per i test e le anteprime).
  factory Store.memory() => Store._(Directory.systemTemp, true);

  static Future<Store> open() async {
    final base = await getApplicationDocumentsDirectory();
    return inDirectory(Directory('${base.path}${Platform.pathSeparator}730scan'));
  }

  /// Archivio in una cartella qualsiasi (usato anche dai test).
  static Future<Store> inDirectory(Directory dir) async {
    await Directory('${dir.path}${Platform.pathSeparator}immagini').create(recursive: true);
    final s = Store._(dir);
    await s._load();
    return s;
  }

  File get _file => File('${dir.path}${Platform.pathSeparator}archivio.json');
  String get imagesDir => '${dir.path}${Platform.pathSeparator}immagini';

  Future<void> _load() async {
    if (!await _file.exists()) return;
    try {
      final j = jsonDecode(await _file.readAsString()) as Map<String, Object?>;
      // un elemento rovinato si salta, gli altri restano; il file originale si tiene da parte
      var damaged = false;
      for (final e in (j['expenses'] as List?) ?? const []) {
        try {
          expenses.add(Expense.fromJson((e as Map).cast()));
        } catch (_) {
          damaged = true;
        }
      }
      for (final p in (j['people'] as List?) ?? const []) {
        try {
          people.add(Person.fromJson((p as Map).cast()));
        } catch (_) {
          damaged = true;
        }
      }
      if (damaged) await _file.copy(_damagedName());
      for (final x in (j['profiles'] as List?) ?? const []) {
        final pr = CalcProfile.fromJson(x);
        if (pr != null) profiles[pr.year] = pr;
      }
      final lk = j['look'];
      if (lk is String) look = lk;
      if (j['accent'] is String) accent = j['accent'] as String;
      if (j['textSize'] is String) textSize = j['textSize'] as String;
      if (j['style'] == 'registro') style = 'registro';
      final lb = j['lastBackup'];
      if (lb is int) lastBackup = lb;
      guideHidden = j['guideHidden'] == true;
    } catch (e) {
      // file illeggibile: lo si mette da parte invece di perderlo
      await _file.rename(_damagedName());
    }
  }

  String _damagedName() => '${_file.path}.danneggiato-${DateTime.now().millisecondsSinceEpoch}';

  /// Salvataggio in corso, se c'è: i salvataggi si fanno uno dopo l'altro, mai sovrapposti.
  Future<void>? _pending;

  Future<void> _save() async {
    while (_pending != null) {
      try {
        await _pending;
      } catch (_) {} // l'errore lo riceve chi ha chiesto quel salvataggio
    }
    final f = _write();
    _pending = f;
    try {
      await f;
    } finally {
      if (identical(_pending, f)) _pending = null;
    }
  }

  Future<void> _write() async {
    if (_memory) {
      notifyListeners();
      return;
    }
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 1,
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'people': people.map((p) => p.toJson()).toList(),
        'profiles': profiles.values.map((p) => p.toJson()).toList(),
        'look': look,
        'lastBackup': lastBackup,
        if (guideHidden) 'guideHidden': true,
        'accent': accent,
        'textSize': textSize,
        'style': style,
      }),
    );
    await tmp.rename(_file.path); // scrittura atomica
    notifyListeners();
  }

  Future<void> upsert(Expense e) async {
    final i = expenses.indexWhere((x) => x.id == e.id);
    if (i >= 0) {
      expenses[i] = e;
    } else {
      expenses.add(e);
    }
    await _save();
  }

  Future<void> remove(Expense e) async {
    expenses.removeWhere((x) => x.id == e.id);
    final f = e.imageFile;
    if (f != null) {
      try {
        await File(f).delete();
      } catch (_) {}
    }
    await _save();
  }

  Future<void> markBackup() async {
    lastBackup = DateTime.now().millisecondsSinceEpoch;
    await _save();
  }

  /// Avviso se non si fa un backup da più di 14 giorni (null se non serve).
  String? get backupReminder {
    if (expenses.isEmpty) return null;
    if (lastBackup == 0) return 'Non hai ancora fatto un backup: salvalo da Altro → Salva backup.';
    final days = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(lastBackup)).inDays;
    return days > 14 ? 'Ultimo backup $days giorni fa: salvane uno nuovo da Altro → Salva backup.' : null;
  }

  Future<void> hideGuide() async {
    guideHidden = true;
    await _save();
  }

  Future<void> setAccent(String v) async {
    accent = v;
    await _save();
  }

  Future<void> setTextSize(String v) async {
    textSize = v;
    await _save();
  }

  Future<void> setStyle(String v) async {
    style = v == 'registro' ? 'registro' : 'classico';
    await _save();
  }

  Future<void> setLook(String v) async {
    look = v;
    await _save();
  }

  /// Aggiunge o aggiorna una persona (chiave: codice fiscale).
  Future<void> savePerson(Person p) async {
    final i = people.indexWhere((x) => x.cf == p.cf);
    if (i >= 0) {
      people[i] = p;
    } else {
      people.add(p);
    }
    await _save();
  }

  Future<void> removePerson(String cf) async {
    people.removeWhere((x) => x.cf == cf);
    await _save();
  }

  Person? personByCf(String cf) {
    for (final p in people) {
      if (p.cf == cf) return p;
    }
    return null;
  }

  Future<void> setPeople(List<Person> list) async {
    people
      ..clear()
      ..addAll(list);
    await _save();
  }

  /// Copia la foto nell'archivio dell'app e restituisce il nuovo percorso.
  Future<String> keepImage(String path, String id) async {
    final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')) : '.jpg';
    final dest = '$imagesDir${Platform.pathSeparator}$id$ext';
    await File(path).copy(dest);
    return dest;
  }

  /// Aggiunge il contenuto di un backup: i documenti con un id già presente e le persone già note
  /// restano come sono. Restituisce quanti documenti e persone sono stati aggiunti.
  /// Con [replace] i documenti dell'archivio (e le loro foto) vengono tolti prima; le persone restano.
  Future<(int, int)> importBackup(BackupContent c, {bool replace = false}) async {
    var docs = 0, ppl = 0;
    if (replace) {
      for (final e in expenses) {
        final f = e.imageFile;
        if (f != null && !_memory) {
          try {
            await File(f).delete();
          } catch (_) {}
        }
      }
      expenses.clear();
    }
    final ids = {for (final x in expenses) x.id};
    for (final e in c.expenses) {
      if (!ids.add(e.id)) continue;
      final img = c.images[e.id];
      if (img != null && !_memory) {
        final safe = e.id.replaceAll(RegExp(r'[^\w.\-]'), '_');
        final f = File('$imagesDir${Platform.pathSeparator}$safe.${img.$2}');
        await f.writeAsBytes(img.$1);
        e.imageFile = f.path;
      }
      expenses.add(e);
      docs++;
    }
    for (final pr in c.profiles) {
      // come la web app non sovrascrive un anno già compilato; uno vuoto (aperto ma mai riempito) sì
      final have = profiles[pr.year];
      if (have == null || replace || have.isBlank) profiles[pr.year] = pr;
    }
    for (final p in c.people) {
      final i = people.indexWhere((x) => x.cf == p.cf);
      if (i < 0) {
        people.add(p);
        ppl++;
      } else if (people[i].name.isEmpty && p.name.isNotEmpty) {
        people[i] = people[i].copyWith(name: p.name, rel: people[i].rel.isEmpty ? p.rel : null);
      }
    }
    await _save();
    return (docs, ppl);
  }

  /// Profilo del calcolo per [year]: se non c'è lo crea, riportando i dati ricorrenti dall'anno prima.
  CalcProfile profileFor(int year) {
    final y = '$year';
    final have = profiles[y];
    if (have != null) return have;
    final p = CalcProfile.start(y, profiles);
    profiles[y] = p;
    if (p.carried.isNotEmpty) _save();
    return p;
  }

  Future<void> saveProfile(CalcProfile p) async {
    p.saved = DateTime.now().toUtc().toIso8601String();
    profiles[p.year] = p;
    await _save();
  }

  String personName(String cf) => personByCf(cf)?.label ?? '';

  /// Anno da cui partire: quello in corso se ha già documenti, altrimenti l'ultimo che ne ha
  /// (a inizio anno i documenti sono tutti dell'anno prima: non si apre su un elenco vuoto).
  int get startYear {
    final now = DateTime.now().year;
    if (expenses.isEmpty || expenses.any((e) => e.fiscalYear == now)) return now;
    return expenses.map((e) => e.fiscalYear).reduce((a, b) => a > b ? a : b);
  }

  List<int> get years {
    final s = expenses.map((e) => e.fiscalYear).toSet()..add(DateTime.now().year);
    return s.toList()..sort((a, b) => b - a);
  }
}
