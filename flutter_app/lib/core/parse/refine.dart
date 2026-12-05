// Miglioramenti della versione Flutter al riconoscimento della web app, applicati dopo parseDocument().
// parseDocument() resta identico alla web app (test/parser_parity_test.dart); qui stanno le correzioni
// misurate sui documenti reali (tool/supplier_check.dart).

import 'receipt_parser.dart' show normLine, tidyName;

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
