// Miglioramenti della versione Flutter al riconoscimento della web app, applicati dopo parseDocument().
// parseDocument() resta identico alla web app (test/parser_parity_test.dart); qui stanno le correzioni
// misurate sui documenti reali (tool/supplier_check.dart).

import 'receipt_parser.dart' show cfValid, normLine, tidyName, vatValid;

/// Forme societarie: il nome che le contiene è la ragione sociale del fornitore.
final _legalForm = RegExp(
    r"\b(s\.?\s?r\.?\s?l|s\.?\s?p\.?\s?a|s\.?\s?n\.?\s?c|s\.?\s?a\.?\s?s|s\.?\s?s\.?\s?d|soc(\.|ietà|ieta)?\s*coop\w*|onlus|a\.?\s?s\.?\s?d)\b\.?"
    // forme lette male dall'OCR: "S.r.." "S.r.I" "S..."
    r"|\bs\.\s?r\.\s?[l1i.]|\bs\.{2,3}(?=\s|$)",
    caseSensitive: false);

/// Enti pubblici (avvisi pagoPA, ticket, rette, premi INAIL).
final _publicBody = RegExp(
    r"\basl(?=[a-z])|\b(a\.?\s?s\.?\s?l|aso|asst|ausl|ulss|ats|azienda\s+(ospedalier\w*|sanitari\w*|usl|ulss)|inail|inps|comune\s+di|universit\w*|istituto\s+naz\w*|regione)\b",
    caseSensitive: false);

/// Righe che non sono mai il fornitore: persone con un ruolo, indirizzi, intestazioni di moduli.
final _notSupplier = RegExp(
    r"(direttore|direzione|responsabile)\s*sanitari|dir\.\s*san|\b(via|viale|v\.le|corso|c\.so|largo|l\.?go|piazza|p\.zza|strada|loc\.|fraz\.)\s*[a-zà-ù]|"
    r"pago\s*p[aä]|avviso\s*di\s*pagamento|\brif\.?\s*ordine|metodo\s*di\s*pagamento|ente\s*creditore|destinatario|cod\.?\s*fiscale|c\.f\.|p\.?\s*iva",
    caseSensitive: false);

final _clientLabel =
    RegExp(r'^(spett\.?(le)?|cliente|intestatario|paziente|destinatario|sig\.?(ra)?)\b[\s:.]*', caseSensitive: false);

List<String> _segments(String line) =>
    line.split(RegExp(r'\s{2,}|\s[|]\s')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

/// Nome della ragione sociale fino alla forma societaria compresa: "Clipet S.r.l. Via Piola" → "Clipet S.r.l.".
/// Davanti alla forma si tengono al massimo tre parole; se una parola si ripete (il logo stampato accanto al
/// nome, "clipet ... Clipet S.r.l."), si parte dalla sua ultima comparsa.
String _upToLegalForm(String seg) {
  final m = _legalForm.firstMatch(seg);
  if (m == null) return seg;
  final form = seg.substring(m.start, m.end).trim();
  var words = seg.substring(0, m.start).trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  for (var i = 0; i < words.length; i++) {
    final j = words.lastIndexWhere((w) => w.toLowerCase() == words[i].toLowerCase());
    if (j > i) {
      words = words.sublist(j);
      break;
    }
  }
  if (words.length > 3) words = words.sublist(words.length - 3);
  // forma letta male dall'OCR ("S...", "S.r..", "S.r.I"): si scrive per esteso
  final f = (form.contains('..') || RegExp(r'[1Il]\.?$').hasMatch(form) && !RegExp(r'[lL]\.?$').hasMatch(form))
      ? 'S.r.l.'
      : form;
  return '${words.join(' ')} $f'.trim();
}

/// Il nome già trovato è una vera attività (farmacia, studio, clinica…): non va sostituito.
final _business = RegExp(
    r'farmaci|studio|clinica|poliambulator|ambulatori|centro|laboratori|ospedal|ottic|istituto|casa\s*di\s*cura|veterinari|dentist|odontoiatr|fisioterap|palestra|universit|scuola|asilo|agenzia|banca|assicura',
    caseSensitive: false);

bool _usable(String s) {
  final letters = RegExp(r'[A-Za-zÀ-ù]').allMatches(s).length;
  return letters >= 3 && !_notSupplier.hasMatch(s);
}

/// Sceglie la ragione sociale del fornitore quando quella trovata dalla web app è un nome di persona con un
/// ruolo (direttore sanitario), un indirizzo o un pezzo di modulo. [current] è il fornitore di parseDocument.
String refineSupplier(List<String> rawLines, String current) {
  // qui i doppi spazi contano: separano le colonne che l'OCR ha messo sulla stessa riga
  final lines = rawLines.map((l) => l.replaceAll('\u00a0', ' ').trim()).where((l) => l.isNotEmpty).toList();
  final low = lines.join('\n').toLowerCase();

  // 1) avvisi di pagamento: il fornitore è l'ente creditore
  if (RegExp(r'ente\s*creditore').hasMatch(low)) {
    for (final l in lines) {
      for (final s in _segments(l)) {
        if (_publicBody.hasMatch(s) && _usable(s)) {
          // "ASLNOVARA" (spazio perso dall'OCR) → "ASL NOVARA"
          final named = s
              .replaceFirst(_clientLabel, '')
              .replaceFirstMapped(RegExp(r'^(asl)(?=[a-z])', caseSensitive: false), (m) => '${m[1]} ');
          return tidyName(named);
        }
      }
    }
  }

  // 2) una ragione sociale con forma societaria (anche se sta su una riga con "Cliente": l'OCR unisce le colonne),
  //    solo se il nome trovato non è già una vera attività
  final weak = current.isEmpty || _notSupplier.hasMatch(current) || !_business.hasMatch(current);
  if (weak && !_legalForm.hasMatch(current)) {
    for (final l in lines.take(40)) {
      for (final raw in _segments(l)) {
        final s = raw.replaceFirst(_clientLabel, '');
        if (!_legalForm.hasMatch(s)) continue;
        final name = _upToLegalForm(s);
        final words = name.split(RegExp(r'\s+'));
        if (words.length > 8 || !_usable(name)) continue;
        // solo la forma societaria, senza un nome davanti: non basta
        if (RegExp(r'[A-Za-zÀ-ù]{3,}').allMatches(name.replaceAll(_legalForm, '')).isEmpty) {
          continue;
        }
        return tidyName(name);
      }
    }
  }

  // 3) il nome trovato è una persona con un ruolo, un indirizzo o un'intestazione: si prende il primo nome valido
  if (current.isEmpty ||
      _notSupplier.hasMatch(current) ||
      _publicBody.hasMatch(low) && !_publicBody.hasMatch(current)) {
    if (current.isNotEmpty && !_notSupplier.hasMatch(current)) return current;
    for (final l in lines.take(12)) {
      for (final s in _segments(l)) {
        if (_clientLabel.hasMatch(s)) break;
        final t = tidyName(s);
        if (t.length >= 4 && _usable(t) && !RegExp(r'\d{3,}').hasMatch(t)) {
          return t;
        }
      }
    }
  }
  return current;
}

// ---------------------------------------------------------------- quota a carico del paziente

final _shareLabel = RegExp(
    r'quota\s*(a\s*carico\s*(del(l.)?\s*)?)?(paziente|assistit\w|utente|cliente)|a\s*carico\s*(del\s*)?paziente|importo\s*a\s*suo\s*carico',
    caseSensitive: false);
final _amt = RegExp(r'(?<![\d.,])(\d{1,3}(?:\.\d{3})*,\d{2}|\d+[.,]\d{2})(?!\d)');

double _num(String s) => s.contains(',') ? double.parse(s.replaceAll('.', '').replaceFirst(',', '.')) : double.parse(s);

/// Fatture con l'intervento di un'assicurazione o di un ente: il documento è intestato per l'intero importo,
/// ma al paziente si chiede solo una quota ("Quota paziente 40,00", "Quota ente 247,00").
/// Restituisce la quota pagata dal paziente se è scritta ed è minore del totale [total].
double? patientShare(List<String> rawLines, double? total) {
  final lines = rawLines.map(normLine).where((l) => l.isNotEmpty).toList();
  for (var i = 0; i < lines.length; i++) {
    final m = _shareLabel.firstMatch(lines[i]);
    if (m == null) continue;
    // importo subito dopo la dicitura, sulla stessa riga o su quella sotto
    final after = lines[i].substring(m.end);
    final hit = _amt.firstMatch(after) ?? (i + 1 < lines.length ? _amt.firstMatch(lines[i + 1]) : null);
    if (hit == null) continue;
    final v = _num(hit.group(1)!);
    if (v > 0 && (total == null || v < total - 0.005)) return v;
  }
  return null;
}

/// L'OCR legge spesso gli scontrini del POS (caratteri a puntini) con 8 al posto di 0, 3 al posto di 8 e simili.
/// Se l'importo letto [pos] differisce da uno degli importi del documento [docAmounts] solo per queste cifre,
/// si usa quello del documento.
double fixPosAmount(double pos, Iterable<double> docAmounts) {
  const confusable = {'8': '063', '0': '86', '6': '085', '3': '8', '5': '6', '1': '7', '7': '1'};
  final a = pos.toStringAsFixed(2);
  for (final c in docAmounts) {
    final b = c.toStringAsFixed(2);
    if (b == a) return pos;
  }
  for (final c in docAmounts) {
    final b = c.toStringAsFixed(2);
    if (b.length != a.length) continue;
    var ok = true, diff = 0;
    for (var i = 0; i < a.length && ok; i++) {
      if (a[i] == b[i]) continue;
      diff++;
      ok = (confusable[a[i]] ?? '').contains(b[i]);
    }
    if (ok && diff > 0 && diff <= 3) return c;
  }
  return pos;
}

// ---------------------------------------------------------------------------------------------
// Codice fiscale: l'OCR lo spezza con uno spazio e scambia lettere e cifre (5↔S, 0↔O, 1↔I…).

const _toLetter = {'0': 'O', '1': 'I', '2': 'Z', '4': 'A', '5': 'S', '6': 'G', '7': 'T', '8': 'B'};
const _toDigit = {
  'O': '0',
  'D': '0',
  'Q': '0',
  'I': '1',
  'L': '1',
  'Z': '2',
  'S': '5',
  'G': '6',
  'B': '8',
  'T': '7',
  'A': '4'
};
const _letterPos = {0, 1, 2, 3, 4, 5, 8, 11, 15};
const _months = 'ABCDEHLMPRST';

/// Rimette a posto un candidato di 16 caratteri; null se non torna il carattere di controllo.
String? _fixCf(String c) {
  if (c.length != 16) return null;
  final b = StringBuffer();
  for (var i = 0; i < 16; i++) {
    final ch = c[i];
    if (_letterPos.contains(i)) {
      b.write(_toLetter[ch] ?? ch);
    } else {
      // cifre (le lettere dell'omocodia LMNPQRSTUV restano se non sono confusioni tipiche)
      b.write(RegExp('[0-9]').hasMatch(ch) ? ch : (_toDigit[ch] ?? ch));
    }
  }
  var s = b.toString();
  if (!_months.contains(s[8])) return null;
  if (cfValid(s)) return s;
  // ultimo tentativo: solo il carattere di controllo letto male
  for (final l in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) {
    final t = s.substring(0, 15) + l;
    if (cfValid(t) && _similar(l, s[15])) return t;
  }
  return null;
}

bool _similar(String a, String b) =>
    a == b ||
    const {'O0', 'D0', 'Q0', 'I1', 'L1', 'Z2', 'S5', 'G6', 'B8', 'T7', 'OD', 'DO', 'OQ', 'QO'}.contains('$a$b');

int _dist(String a, String b) {
  var d = 0;
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) d++;
  }
  return d + (a.length - b.length).abs();
}

/// Codice fiscale del documento. [current] è quello trovato dal riconoscimento della web app:
/// si tiene se è valido, altrimenti si cercano nelle righe codici spezzati o letti male.
/// Con [known] (persone già salvate) un codice che differisce di 1-2 caratteri diventa quello noto.
/// Le tre lettere del cognome (o del nome) nel codice fiscale.
String _cfPart(String w, {bool name = false}) {
  final u = w.toUpperCase().replaceAll(RegExp('[^A-Z]'), '');
  final cons = u.replaceAll(RegExp('[AEIOU]'), ''), voc = u.replaceAll(RegExp('[^AEIOU]'), '');
  if (name && cons.length > 3) return cons[0] + cons[2] + cons[3];
  return '$cons${voc}XXX'.substring(0, 3);
}

/// Vero se il codice fiscale sembra di chi ha emesso il documento (medico, titolare…).
bool _ofSupplier(String cf, String supplier) {
  final words = supplier.split(RegExp(r'\s+')).where((w) => w.length > 2).toList();
  return words.any((w) => _cfPart(w) == cf.substring(0, 3)) &&
      words.any((w) => _cfPart(w, name: true) == cf.substring(3, 6) || _cfPart(w) == cf.substring(3, 6));
}

({String? cf, bool certain}) refineCf(List<String> rawLines, String? current, bool currentCertain, List<String> known,
    {String supplier = ''}) {
  final okCurrent = current != null && cfValid(current);
  if (okCurrent && currentCertain) return (cf: current, certain: true);
  final found = <String>[];
  final labeled = <String>[];
  final label = RegExp(r'C\.?\s?F\b|CODICE\s*FISCALE|COD\.?\s*FISC|TESSERA|ASSISTITO|PAZIENTE', caseSensitive: false);
  for (var i = 0; i < rawLines.length; i++) {
    final up = rawLines[i].toUpperCase();
    // pezzi della riga senza spazi e punteggiatura, anche uniti a coppie ("RSSMRA 80A01H501U")
    final parts = up.split(RegExp(r'[^A-Z0-9]+')).where((x) => x.isNotEmpty).toList();
    final cands = <String>{
      ...parts,
      for (var j = 0; j + 1 < parts.length; j++) parts[j] + parts[j + 1],
      for (var j = 0; j + 2 < parts.length; j++) parts[j] + parts[j + 1] + parts[j + 2],
    };
    for (final c in cands) {
      if (c.length < 16 || c.length > 17) continue;
      for (final w in c.length == 16 ? [c] : [c.substring(0, 16), c.substring(1)]) {
        // un codice fiscale comincia con 6 lettere (o cifre lette al posto di lettere)
        if (!RegExp(r'^[A-Z0-9]{6}').hasMatch(w) || RegExp(r'^\d{6}').hasMatch(w)) continue;
        final f = _fixCf(w);
        if (f != null && !found.contains(f)) found.add(f);
        if (f != null && (label.hasMatch(rawLines[i]) || (i > 0 && label.hasMatch(rawLines[i - 1])))) labeled.add(f);
      }
    }
  }
  if (found.isNotEmpty) {
    final k = known.where(found.contains);
    if (k.isNotEmpty) return (cf: k.first, certain: true);
    final mine = labeled.where((c) => !_ofSupplier(c, supplier)).toList();
    if (mine.isNotEmpty) return (cf: mine.last, certain: true);
    if (labeled.isNotEmpty) return (cf: labeled.last, certain: false);
    if (okCurrent) return (cf: current, certain: false);
    return (cf: found.first, certain: false);
  }
  if (okCurrent) return (cf: current, certain: currentCertain);
  if (current != null) {
    // non valido: vicino a uno noto oppure scartato (spesso è testo qualsiasi lungo 16 caratteri)
    for (final k in known) {
      if (_dist(k, current) <= 2) return (cf: k, certain: false);
    }
  }
  return (cf: null, certain: false);
}

// ---------------------------------------------------------------------------------------------
// Partita IVA letta con una cifra sbagliata (0↔9, 0↔8, 3↔8…): se una sola correzione torna, si usa quella.

const _digitSwap = {
  '0': '986',
  '9': '04',
  '8': '036',
  '6': '085',
  '3': '8',
  '5': '6',
  '1': '7',
  '7': '1',
  '4': '1',
  '2': '7',
};

String refineVat(String vat, {Map<String, String> suppliers = const {}}) {
  if (!RegExp(r'^\d{11}$').hasMatch(vat) || vatValid(vat)) return vat;
  final ok = <String>{};
  for (var i = 0; i < 11; i++) {
    for (final d in (_digitSwap[vat[i]] ?? '').split('')) {
      final t = vat.substring(0, i) + d + vat.substring(i + 1);
      if (vatValid(t)) ok.add(t);
    }
  }
  final known = ok.where(suppliers.containsKey);
  if (known.length == 1) return known.first;
  if (ok.length == 1) return ok.first;
  // le partite IVA italiane cominciano quasi sempre con 0 o 1: un 9 o un 8 in testa è un 0 letto male
  if (!'01'.contains(vat[0])) {
    final lead = ok.where((t) => t[0] == '0').toList();
    if (lead.length == 1) return lead.first;
  }
  return vat;
}
