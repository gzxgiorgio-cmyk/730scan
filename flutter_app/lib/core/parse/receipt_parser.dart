// Riconoscimento dei campi di uno scontrino/fattura a partire dal testo letto dall'OCR.
// Port fedele di parseDocument() della web app 730scan (index.html): stesse regole, stessi punteggi,
// stesse note. Le tabelle di regole sono in rules.g.dart, generate dal codice JavaScript originale.
// La parità con la web app è verificata da tool/diff_check.dart sugli stessi testi.

import 'js_compat.dart';
import 'rules.g.dart';

// ---------------------------------------------------------------- codice fiscale

int _cfIdx(String c) {
  final u = c.codeUnitAt(0);
  return (u >= 48 && u <= 57) ? u - 48 : u - 65;
}

String cfCheckChar(String e) {
  var t = 0;
  for (var a = 0; a < 15; a++) {
    final i = _cfIdx(e[a]);
    t += a % 2 == 0 ? CF_ODD[i] : i;
  }
  return String.fromCharCode(65 + (t % 26));
}

bool cfFormatOk(String? e) => e != null && CF_RE.hasMatch(e);
bool cfValid(String? e) => cfFormatOk(e) && cfCheckChar(e!.substring(0, 15)) == e[15];

String cfNorm(String e) => e
    .replaceAll(RegExp('[OQD]'), '0')
    .replaceAll(RegExp('[IL]'), '1')
    .replaceAll('Z', '2')
    .replaceAll('S', '5')
    .replaceAll('B', '8')
    .replaceAll('G', '6');

int _hamming(String e, String t) {
  var a = 0;
  for (var i = 0; i < e.length; i++) {
    if (i >= t.length || e[i] != t[i]) a++;
  }
  return a;
}

class CfResult {
  final String? value;
  final int line;
  final String method;
  final bool certain;
  const CfResult(this.value, this.line, this.method, this.certain);
}

class _CfWin {
  final String w;
  final int i;
  _CfWin(this.w, this.i);
}

class _CfHit {
  final String cf;
  final int dist, raw, i;
  final bool near;
  _CfHit(this.cf, this.dist, this.raw, this.i, this.near);
}

final _cfLabel = RegExp(
  r'codice\s*fiscale|cod\.?\s*fisc|c\.\s*f\.|\bcf\b|\bc\.f\b',
  caseSensitive: false,
);
final _notAlnum = RegExp('[^A-Z0-9]');

/// [known]: codici fiscali delle persone note (vuoto se non ce ne sono).
CfResult findCF(List<String> e, List<String> known) {
  final win = <_CfWin>[];
  void addWin(String s, int line) {
    final a = s.toUpperCase().replaceAll(_notAlnum, '');
    for (var k = 0; k + 16 <= a.length; k++) {
      win.add(_CfWin(a.substring(k, k + 16), line));
    }
  }

  for (var a = 0; a < e.length; a++) {
    addWin(e[a], a);
    if (a + 1 < e.length) addWin(e[a] + e[a + 1], a);
  }
  bool near(int t) => [
        t - 1,
        t,
        t + 1,
      ].any((x) => x >= 0 && x < e.length && _cfLabel.hasMatch(e[x]));

  if (known.isNotEmpty) {
    final people = known.map((cf) => (cf: cf, n: cfNorm(cf))).toList();
    _CfHit? o;
    int boundedLev(String a, String b, int max) {
      final i = a.length, oo = b.length;
      if ((i - oo).abs() > max) return max + 1;
      var n = List<int>.generate(oo + 1, (x) => x);
      for (var r = 1; r <= i; r++) {
        final row = <int>[r];
        var s = r;
        for (var c = 1; c <= oo; c++) {
          final v = [
            n[c] + 1,
            row[c - 1] + 1,
            n[c - 1] + (a[r - 1] == b[c - 1] ? 0 : 1),
          ].reduce((x, y) => x < y ? x : y);
          row.add(v);
          if (v < s) s = v;
        }
        if (s > max) return max + 1;
        n = row;
      }
      return n[oo];
    }

    final s = <_CfWin>[];
    final has12 = RegExp('[A-Za-z0-9]{12}');
    for (var a = 0; a < e.length; a++) {
      final t = e[a];
      if (!has12.hasMatch(t.replaceAll(RegExp(r'\s'), ''))) continue;
      for (final x in [t, a + 1 < e.length ? '$t ${e[a + 1]}' : t]) {
        final u = x.toUpperCase().replaceAll(_notAlnum, '');
        for (final len in const [15, 17]) {
          for (var k = 0; k + len <= u.length; k++) {
            s.add(_CfWin(u.substring(k, k + len), a));
          }
        }
      }
    }
    for (final w in win) {
      final t = cfNorm(w.w);
      for (final p in people) {
        final d = _hamming(t, p.n);
        if (d <= 2) {
          final h = _CfHit(p.cf, d, _hamming(w.w, p.cf), w.i, near(w.i));
          if (o == null || h.dist < o.dist || (h.dist == o.dist && h.near && !o.near)) {
            o = h;
          }
        }
      }
    }
    if (o == null) {
      for (final w in s) {
        final t = cfNorm(w.w);
        for (final p in people) {
          final d = boundedLev(t, p.n, 2);
          if (d <= 2 && (o == null || d < o.dist)) {
            o = _CfHit(p.cf, d, 1, w.i, near(w.i));
          }
        }
      }
    }
    if (o == null) {
      final t = <String, _CfHit>{};
      for (var i = 0; i < e.length; i++) {
        for (final m in RegExp(
          '[A-Z0-9]{11,16}',
        ).allMatches(e[i].toUpperCase())) {
          final on = cfNorm(m.group(0)!);
          if (on.length >= 16) continue;
          for (final p in people) {
            for (var a = 0; a + on.length <= 16; a++) {
              var r = 0;
              for (var k = 0; k < on.length && r < 2; k++) {
                if (on[k] != p.n[a + k]) r++;
              }
              if (r <= 1) t[p.cf] = _CfHit(p.cf, r + 1, 1, i, near(i));
            }
          }
        }
      }
      if (t.length == 1) o = t.values.first;
    }
    if (o != null) {
      final m = o.raw == 0
          ? 'Persona nota, letta correttamente'
          : 'Persona nota, ${o.raw} carattere/i corretto/i rispetto alla lettura OCR';
      return CfResult(o.cf, o.i, m, o.raw == 0);
    }
    return const CfResult(
      null,
      -1,
      'Nessuna delle persone note compare nel documento. Scegli a mano.',
      false,
    );
  }
  _CfWin? r;
  for (final w in win) {
    if (cfValid(w.w)) {
      return CfResult(
        w.w,
        w.i,
        'Codice fiscale valido letto dal documento${near(w.i) ? ' (vicino alla dicitura)' : ''}',
        true,
      );
    }
    if (r == null && cfFormatOk(w.w)) r = w;
  }
  if (r != null) {
    return CfResult(
      r.w,
      r.i,
      'Formato corretto ma carattere di controllo non valido: controlla',
      false,
    );
  }
  return const CfResult(
    null,
    -1,
    'Nessun codice fiscale trovato. Aggiungi le persone nella sezione Persone per una lettura più affidabile.',
    false,
  );
}

// ---------------------------------------------------------------- date

class _DateHit {
  final String iso, text;
  final int index;
  _DateHit(this.iso, this.text, this.index);
}

String _p2(int v) => v.toString().padLeft(2, '0');

List<_DateHit> _datesIn(String e, int year) {
  final a = <_DateHit>[];
  void add(int d, int m, int y, Match mt) {
    if (d < 1 || d > 31 || m < 1 || m > 12 || y < 2000 || y > year + 1) return;
    a.add(_DateHit('$y-${_p2(m)}-${_p2(d)}', mt.group(0)!, mt.start));
  }

  for (final t in DATE_RE.allMatches(e)) {
    var y = int.parse(t.group(3)!);
    if (t.group(3)!.length == 2) y += 2000;
    add(int.parse(t.group(1)!), int.parse(t.group(2)!), y, t);
  }
  for (final t in DATE_TXT_RE.allMatches(e)) {
    add(
      int.parse(t.group(1)!),
      MESI[t.group(2)!.toLowerCase()] ?? 0,
      int.parse(t.group(3)!),
      t,
    );
  }
  stableSort<_DateHit>(a, (x, y) => x.index - y.index);
  return a;
}

String stripDates(String e) => e.replaceAll(DATE_RE, ' ').replaceAll(DATE_TXT_RE, ' ');

final _placeDate = RegExp(
  r'[A-Za-zÀ-ù]{3,}[\s,]*(,|\bli\b|\bil\b|lì|,\s*li|,\s*il)\s*$',
  caseSensitive: false,
);
final _dalEnd = RegExp(r'(^|\s)dal\s*$');
final _dataWord = RegExp(r'\bdata\b');
final _delWord = RegExp(r'\bdel\b');
final _normRef = RegExp(
  r'agenzia\s*(delle)?\s*entrate|autorizzazion|d\.?\s?p\.?\s?r\b|decreto|\blegge\b|ufficio\s*di|assolt|prescrizion|\bnat[oa]\b',
  caseSensitive: false,
);

({int s, List<String> why}) _scoreDate(
  List<String> e,
  int t,
  _DateHit a,
  int year,
  int total,
) {
  final n = e[t], r = n.toLowerCase(), s = t > 0 ? e[t - 1].toLowerCase() : '';
  var l = 0;
  final c = <String>[];
  final d = n.substring(0, a.index).trim();
  final dl = d.toLowerCase();
  if (_placeDate.hasMatch(d) && !DATE_NEG.hasMatch(dl)) {
    l += 12;
    c.add('luogo e data');
  }
  if (DATE_POS_STRONG.hasMatch(r)) {
    l += 10;
    c.add('data di emissione/pagamento');
  } else if (DATE_POS_STRONG.hasMatch(s) && _datesIn(e[t - 1], year).isEmpty) {
    l += 7;
    c.add('etichetta nella riga sopra');
  }
  if (DATE_NEG.hasMatch(dl) || _dalEnd.hasMatch(dl)) {
    l -= 14;
    c.add('data di sottoscrizione/decorrenza/scadenza');
  } else if (DATE_NEG.hasMatch(r) && !DATE_POS_STRONG.hasMatch(r)) {
    l -= 9;
    c.add('contesto contrattuale');
  } else if (!(t > 0 && _datesIn(e[t - 1], year).isNotEmpty)) {
    if (t > 0 && DATE_NEG.hasMatch(s) && s.length < 60) {
      l -= 7;
      c.add('etichetta contrattuale sopra');
    }
  }
  if (_dataWord.hasMatch(r) && c.isEmpty) {
    l += 2;
    c.add('data');
  }
  if (_delWord.hasMatch(jsSlice(dl, -6))) l += 1;
  if (_normRef.hasMatch(r)) {
    l -= 9;
    c.add('riferimento normativo o storico');
  }
  if (int.parse(a.iso.substring(0, 4)) < year - 2) l -= 3;
  if (c.contains('luogo e data') && t > 0.6 * total) l += 2;
  return (s: l, why: c);
}

class DateResult {
  final String? value;
  final int line;
  final List<String> why;
  final String? skippedIso;
  final List<({String iso, int line, int s})> all;
  DateResult(this.value, this.line, this.why, this.skippedIso, this.all);
}

DateResult? findDate(List<String> e, int year) {
  final a = <({String iso, String text, int line, int s, List<String> why})>[];
  for (var i = 0; i < e.length; i++) {
    for (final o in _datesIn(e[i], year)) {
      final n = _scoreDate(e, i, o, year, e.length);
      a.add((iso: o.iso, text: o.text, line: i, s: n.s, why: n.why));
    }
  }
  if (a.isEmpty) return null;
  final sorted = List.of(a);
  stableSort(
    sorted,
    (x, y) => sgn(y.s - x.s) != 0 ? sgn(y.s - x.s) : x.line - y.line,
  );
  final best = sorted.first;
  final all = a.map((x) => (iso: x.iso, line: x.line, s: x.s)).toList();
  if (best.s <= -7) return DateResult(null, -1, const [], best.iso, all);
  return DateResult(best.iso, best.line, best.why, null, all);
}

// ---------------------------------------------------------------- importi

final _decSpace = RegExp(r'(\d)\s*([.,])\s+(\d{2})(?!\d)');
final _totalish = RegExp(
  r'total|importo|pagament|contant|da\s*pagare|\beur\b',
  caseSensitive: false,
);
final _oneDecimal = RegExp(
  r'(?<![\d.,])(\d{1,5})[.,](\d)(?:\s?[%$°oOsS])?\s*$',
);

String fixDecimals(String e) {
  e = replaceAllGroups(e, _decSpace, r'$1$2$3');
  if (_totalish.hasMatch(e)) e = replaceFirstGroups(e, _oneDecimal, r'$1,$20');
  return e;
}

double parseAmount(String e) =>
    e.contains(',') ? double.parse(e.replaceAll('.', '').replaceFirst(',', '.')) : double.parse(e);

class AmountPick {
  double? amount;
  String? match;
  int line;
  String? conf;
  int kw;
  double score;
  List<String> why;
  AmountPick({
    this.amount,
    this.match,
    this.line = -1,
    this.conf,
    this.kw = 0,
    this.score = 0,
    List<String>? why,
  }) : why = why ?? <String>[];
}

({int s, List<String> why}) _kwScore(String e) {
  var t = 0;
  final a = <String>[];
  for (final r in AMT_RULES) {
    if (r.re.hasMatch(e)) {
      t += r.score;
      a.add(r.why);
    }
  }
  return (s: t, why: a);
}

final _nonLetters = RegExp(r'[^a-zà-ù]', caseSensitive: false);
final _detraib = RegExp(r'detraib|deducib');

AmountPick? findAmount(List<String> e) {
  final t = e.length;
  final a = <AmountPick>[];
  for (var i = 0; i < t; i++) {
    final o = fixDecimals(stripDates(e[i]));
    final k = _kwScore(o.toLowerCase());
    final s = t > 1 ? i / (t - 1) * 100 : 0.0;
    final l = AMT_RE
        .allMatches(o)
        .where(
          (m) => !((parseAmount(m.group(1)!) - 77.47).abs() < 0.005 &&
              BOLLO_CTX.hasMatch(
                '${o.toLowerCase()} ${i > 0 ? e[i - 1].toLowerCase() : ''}',
              )),
        )
        .toList();
    if (l.isNotEmpty) {
      final m = l.last;
      a.add(
        AmountPick(
          amount: parseAmount(m.group(1)!),
          match: m.group(1),
          kw: k.s,
          score: k.s + s,
          why: List.of(k.why),
          line: i,
        ),
      );
    } else if (k.s >= 300 && i + 1 < t) {
      final nx = fixDecimals(stripDates(e[i + 1]));
      final ms = AMT_RE.allMatches(nx).toList();
      if (ms.isNotEmpty && nx.replaceAll(AMT_RE, '').replaceAll(_nonLetters, '').length <= 3) {
        final m = ms.last;
        a.add(
          AmountPick(
            amount: parseAmount(m.group(1)!),
            match: m.group(1),
            kw: k.s - 60,
            score: k.s - 60 + s,
            why: [...k.why, 'valore sulla riga sotto'],
            line: i + 1,
          ),
        );
      }
    }
  }
  final c = a.where((x) => x.amount! > 0 && x.amount! < 5e4).toList();
  if (c.isEmpty) return null;
  final counts = <String, int>{};
  for (final x in c) {
    if (x.kw > -400) {
      counts[toFixed2(x.amount!)] = (counts[toFixed2(x.amount!)] ?? 0) + 1;
    }
  }
  for (final x in c) {
    final n = counts[toFixed2(x.amount!)] ?? 0;
    if (n > 1 && x.kw > -400) {
      final b = 150 * (n - 1 < 2 ? n - 1 : 2);
      x.score += b;
      x.kw += b;
      x.why = [...x.why, 'importo ripetuto $n volte'];
    }
  }
  stableSort<AmountPick>(
    c,
    (x, y) => sgn(y.score - x.score) != 0 ? sgn(y.score - x.score) : y.line - x.line,
  );
  final n = c.first;
  n.conf = n.kw >= 500 ? 'alta' : (n.kw >= 200 ? 'media' : 'bassa');
  return n;
}

const invoiceTypes = ['fattura', 'parcella'];

class _LA {
  final double v;
  final String m;
  _LA(this.v, this.m);
}

List<_LA> _lineAmounts(String e) {
  final t = fixDecimals(stripDates(e)), a = t.toLowerCase();
  if (AMT_EXCLUDE.hasMatch(a)) return const [];
  final i = <_LA>[];
  for (final m in AMT_RE.allMatches(t)) {
    final o = parseAmount(m.group(1)!);
    if (o > 0 && o < 1e7) {
      if (t.substring(m.end).trimLeft().startsWith('%')) continue;
      if ((o - 77.47).abs() < 0.005 && BOLLO_CTX.hasMatch(a)) continue;
      i.add(_LA(o, m.group(1)!));
    }
  }
  return i;
}

class _AA {
  final double amount;
  final int line;
  final String text;
  _AA(this.amount, this.line, this.text);
}

List<_AA> _allAmounts(List<String> e) {
  final t = <_AA>[];
  for (var a = 0; a < e.length; a++) {
    for (final x in _lineAmounts(e[a])) {
      t.add(_AA(x.v, a, e[a]));
    }
  }
  return t;
}

AmountPick? findInvoiceAmount(List<String> e) {
  final t = e.length;
  final a = <({double amount, String match, int line, int pri, String name})>[];
  for (var i = 0; i < t; i++) {
    final o = fixDecimals(stripDates(e[i])).toLowerCase();
    var n = 0;
    var r = '';
    for (final k in INV_KEYS) {
      if (k.re.hasMatch(o) && k.score > n) {
        n = k.score;
        r = k.why;
      }
    }
    if (n == 0 || _detraib.hasMatch(o)) continue;
    if (n <= 400 && INV_NEG.hasMatch(o)) continue;
    var s = _lineAmounts(e[i]);
    var l = i;
    if (s.isEmpty && i + 1 < t) {
      final nx = _lineAmounts(e[i + 1]);
      if (nx.isNotEmpty &&
          fixDecimals(stripDates(e[i + 1])).replaceAll(AMT_RE, '').replaceAll(_nonLetters, '').length <= 6) {
        s = nx;
        l = i + 1;
      }
    }
    if (s.isEmpty) continue;
    final c = s.reduce((x, y) => y.v > x.v ? y : x);
    a.add((amount: c.v, match: c.m, line: l, pri: n, name: r));
  }
  if (a.isNotEmpty) {
    stableSort(a, (x, y) {
      if (y.pri != x.pri) return y.pri - x.pri;
      final d = sgn(y.amount - x.amount);
      if (d != 0) return d;
      return y.line - x.line;
    });
    final b = a.first;
    if (b.pri <= 400) {
      final all = _allAmounts(e).where((x) => !_detraib.hasMatch(x.text.toLowerCase())).toList();
      final mx = all.isNotEmpty ? all.reduce((x, y) => y.amount > x.amount ? y : x) : null;
      if (mx != null && mx.amount > b.amount + 0.005) {
        return AmountPick(
          amount: mx.amount,
          match: fmtComma(mx.amount),
          line: mx.line,
          conf: 'media',
          kw: 200,
          score: 200,
          why: [
            'nessuna dicitura «totale documento»: valore massimo del documento',
          ],
        );
      }
    }
    return AmountPick(
      amount: b.amount,
      match: b.match,
      line: b.line,
      conf: b.pri >= 600 ? 'alta' : 'media',
      kw: b.pri >= 600 ? 600 : 300,
      score: b.pri.toDouble(),
      why: [b.name],
    );
  }
  final i = <({double amount, String match, int line})>[];
  for (var k = 0; k < e.length; k++) {
    if (_detraib.hasMatch(e[k].toLowerCase())) continue;
    for (final x in _lineAmounts(e[k])) {
      i.add((amount: x.v, match: x.m, line: k));
    }
  }
  if (i.isEmpty) return null;
  final o = i.map((x) => x.amount).reduce((x, y) => y > x ? y : x);
  final r = i.where((x) => (x.amount - o).abs() < 0.005).last;
  return AmountPick(
    amount: r.amount,
    match: r.match,
    line: r.line,
    conf: 'media',
    kw: 200,
    score: 200,
    why: [
      'nessuna dicitura di totale trovata: valore massimo tra ${i.length} importi',
    ],
  );
}

class _Ded {
  final double amount;
  final int line;
  final bool strong;
  _Ded(this.amount, this.line, this.strong);
}

final _nonDed = RegExp(r'\bnon\s*(detraib|deducib)|indetraib|indeducib');
final _dedStrong = RegExp(r'totale|importo|spesa|di\s*cui');

({_Ded? ded, _Ded? non}) _findDeductible(List<String> e) {
  final t = e.length;
  final a = <_Ded>[], i = <_Ded>[];
  for (var o = 0; o < t; o++) {
    final n = e[o].toLowerCase();
    if (!_detraib.hasMatch(n)) continue;
    final r = _nonDed.hasMatch(n);
    var s = AMT_RE.allMatches(fixDecimals(stripDates(e[o]))).toList();
    var l = o;
    if (s.isEmpty && o + 1 < t) {
      final nx = fixDecimals(stripDates(e[o + 1]));
      final ms = AMT_RE.allMatches(nx).toList();
      if (ms.isNotEmpty && nx.replaceAll(AMT_RE, '').replaceAll(_nonLetters, '').length <= 3) {
        s = ms;
        l = o + 1;
      }
    }
    if (s.isEmpty) continue;
    final c = parseAmount(s.last.group(1)!);
    if (c >= 0 && c < 5e4) (r ? i : a).add(_Ded(c, l, _dedStrong.hasMatch(n)));
  }
  _Ded? pick(List<_Ded> x) => x.isEmpty ? null : x.firstWhere((d) => d.strong, orElse: () => x.last);
  return (ded: pick(a), non: pick(i));
}

// ---------------------------------------------------------------- tipo e categoria

final _dcRe = RegExp(
  r'documento\s*commerciale|tipi\s*spesa\s*730|id\s*730\s*onlin',
);
final _invWords = RegExp(r'\bfattura\b|\bparcella\b|\bnotula\b');
final _pharmaRe = RegExp(
  r'farmac|parafarmac|\bricetta\b|farmaco|medicinal|\bfar[a-z]{0,3}(cia|zia|macia)\b|tipi\s*spesa\s*730',
);

String guessType(String e) {
  if (_dcRe.hasMatch(e) && !_invWords.hasMatch(e)) {
    return _pharmaRe.hasMatch(e) ? 'farmacia' : 'scontrino';
  }
  var t = 'scontrino';
  var a = 0;
  for (final en in TYPE_RULES.entries) {
    final n = en.value.where((r) => r.hasMatch(e)).length + (en.key == 'fattura' && en.value[0].hasMatch(e) ? 1 : 0);
    if (n > a) {
      a = n;
      t = en.key;
    }
  }
  return t;
}

int _lev(String e, String t) {
  final a = e.length, i = t.length;
  var o = List<int>.generate(i + 1, (x) => x);
  for (var n = 1; n <= a; n++) {
    final row = List<int>.filled(i + 1, 0);
    row[0] = n;
    for (var r = 1; r <= i; r++) {
      final v1 = o[r] + 1, v2 = row[r - 1] + 1, v3 = o[r - 1] + (e[n - 1] == t[r - 1] ? 0 : 1);
      row[r] = v1 < v2 ? (v1 < v3 ? v1 : v3) : (v2 < v3 ? v2 : v3);
    }
    o = row;
  }
  return o[i];
}

final _word6 = RegExp(r'[a-zà-ù]{6,}');
bool _fuzzyHas(String e, List<String> t, int a) => _word6.allMatches(e).map((m) => m.group(0)!).any(
      (w) => t.any((x) => (w.length - x.length).abs() <= a && _lev(w, x) <= a),
    );

final _vetPatient = RegExp(
  r"paziente\s*:?\s*[a-zà-ù' ]{2,20}\(\s*\d{9,15}\s*\)|microchip|\b380\d{10,12}\b|profilassi\s*filaria|vaccinazione\s*(cane|gatto)",
);
final _physio = RegExp(
  r'massoterap|massagg\w*\s*(sportiv|decontrattur)|decontrattur|fisiochinesi|fisioterap|osteopat|riabilitaz',
);
final _doctor = RegExp(
  r'\bdott\.?(ssa)?\b|studio\s*(medico|dentistico)|\bpoliambulatorio\b',
);

/// Punteggi per rigo del 730 (ordine di inserimento come nella web app).
Map<String, int> categoryScores(String e, String type) {
  final a = <String, int>{};
  void add(String k, int v) => a[k] = (a[k] ?? 0) + v;
  for (final r in CAT_RULES) {
    if (r.re.hasMatch(e)) add(r.cat, r.score);
  }
  var o = 0;
  if (VET_STRONG.hasMatch(e) ||
      _fuzzyHas(
          e,
          const [
            'veterinario',
            'veterinaria',
            'veterinari',
            'veterinarie',
          ],
          2)) {
    o += 10;
  }
  if (VET_SPECIES.hasMatch(e)) o += 4;
  if (VET_TERMS.hasMatch(e)) o += 3;
  if (_vetPatient.hasMatch(e)) o += 8;
  if (o != 0) add('E8-29', o);
  final n = MED_WORDS.allMatches(e).length;
  if (n != 0) add('E1', 2 + n < 8 ? 2 + n : 8);
  if (type == 'farmacia') add('E1', 6);
  if (_physio.hasMatch(e)) add('E1', 6);
  if (type == 'parcella') add('E1', 3);
  if (type == 'assicurazione' && (a['E21'] ?? 0) == 0 && (a['ND'] ?? 0) == 0) {
    add('E8-36', 2);
  }
  if (type == 'mutuo') add('E7', 5);
  if (_doctor.hasMatch(e)) add('E1', 2);
  if ((a['E21'] ?? 0) >= 8) a.remove('E1');
  if ((a['E27'] ?? 0) >= 10) {
    a.remove('E1');
    a.remove('E21');
    a.remove('E8-36');
    a['E27'] = a['E27']! + 2;
  }
  if ((a['E8-29'] ?? 0) >= 7) {
    a.remove('E1');
    a['E8-29'] = a['E8-29']! + 4;
  }
  return a;
}

final _policyRe = RegExp(
  r'(?:stipul\w*|sottoscri\w*|decorrenz\w*|effetto|emission\w*\s*polizza)[^\d]{0,30}(?:\d{1,2}\s*[\/.\-]\s*\d{1,2}\s*[\/.\-]\s*|\d{1,2}\s+[a-zà-ù]+\s+)(20\d\d)',
);

String guessCategory(String e, String type) {
  final a = categoryScores(e, type);
  var i = 'ND';
  var o = 0;
  for (final en in a.entries) {
    if (en.value > o) {
      o = en.value;
      i = en.key;
    }
  }
  if (o < 3) return 'ND';
  if (i == 'E8-36') {
    final m = _policyRe.firstMatch(e);
    if (m != null && int.parse(m.group(1)!) >= 2025) return 'E8-51';
  }
  return i;
}

// ---------------------------------------------------------------- partita IVA e fornitore

bool vatValid(String e) {
  if (!RegExp(r'^\d{11}$').hasMatch(e)) return false;
  var t = 0;
  for (var a = 0; a < 11; a++) {
    var i = e.codeUnitAt(a) - 48;
    if (a % 2 == 1) {
      i *= 2;
      if (i > 9) i -= 9;
    }
    t += i;
  }
  return t % 10 == 0;
}

final _vatLabel = RegExp(
  r'(?:p\.?\s*iva|partita\s*iva|p\.?\s*i\.|piva|\bp\.?\s*iva\b|\biva\b)\s*[:.\-nº°]*\s*(?:it\s*)?([0-9OIlSB][0-9OIlSB\s]{9,14}[0-9OIlSB])',
  caseSensitive: false,
);
final _vatWord = RegExp(r'p\.?\s*iva|partita', caseSensitive: false);
final _eleven = RegExp(r'(?<!\d)(\d{11})(?!\d)');
final _cfLike = RegExp(r'[A-Z]{6}\d{2}');

({String vat, int line, bool valid})? findVat(List<String> e) {
  String norm(String s) => s
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp('[Oo]'), '0')
      .replaceAll(RegExp('[Il]'), '1')
      .replaceAll('S', '5')
      .replaceAll('B', '8');
  for (var i = 0; i < e.length; i++) {
    final o = _vatLabel.firstMatch(e[i]);
    if (o != null) {
      final t = jsSlice(norm(o.group(1)!), 0, 11);
      if (RegExp(r'^\d{11}$').hasMatch(t) && (vatValid(t) || _vatWord.hasMatch(e[i]))) {
        return (vat: t, line: i, valid: vatValid(t));
      }
    }
  }
  for (var t = 0; t < e.length; t++) {
    for (final m in _eleven.allMatches(e[t])) {
      if (vatValid(m.group(1)!) && !_cfLike.hasMatch(e[t])) {
        return (vat: m.group(1)!, line: t, valid: true);
      }
    }
  }
  return null;
}

final _splitBars = RegExp(r'\s*[|•·¦]\s*');
final _has3Letters = RegExp(r'[A-Za-zÀ-ù]{3}');
final _titleOnly = RegExp(
  r'^(studio|dott\.?(ssa)?|dr\.?|prof\.?|centro)$',
  caseSensitive: false,
);

String tidyName(String e) {
  final parts = e.split(_splitBars).where((x) => _has3Letters.hasMatch(x)).toList();
  if (parts.length > 1 && !_titleOnly.hasMatch(parts[0].trim())) e = parts[0];
  e = e.replaceAll(RegExp(r"[^A-Za-zÀ-ù0-9&.'’\/(),:\-\s]"), ' ');
  var t = e
      .replaceAll(RegExp('\\s[|\u2014\u2013]+\\s'), ' - ')
      .replaceAll(RegExp(r'[|_~*#=<>«»\[\]{}\\]+'), ' ')
      .replaceFirst(
        RegExp(
          r'\b(p\.?\s*iva|partita\s*iva|c\.?\s*f\.?|cod\.?\s*fisc\w*)\b.*$',
          caseSensitive: false,
        ),
        '',
      );
  t = t
      .replaceAll(RegExp(r'(?<=[A-ZÀ-Ý])0(?=[A-ZÀ-Ý])'), 'O')
      .replaceAll(
        RegExp(r'(?<=[A-ZÀ-Ý])1(?=[A-ZÀ-Ý])|(?<=[A-ZÀ-Ý]{3})1\b'),
        'I',
      )
      .replaceAll(
        RegExp(r'(?<=[A-Za-zÀ-ù])0(?=[A-Za-zÀ-ù])|(?<=[a-zà-ù])0\b'),
        'o',
      )
      .replaceAll(RegExp(r'(?<=[a-zà-ù])1(?=[a-zà-ù])'), 'l');
  final a = t
      .split(RegExp(r'\s+'))
      .where(
        (x) =>
            x.isNotEmpty &&
            !(x.length == 1 && !RegExp('[eE&-]').hasMatch(x)) &&
            !(RegExp(r'^[^A-Za-zÀ-ù0-9]+$').hasMatch(x) && x != '-') &&
            !RegExp(r'^\d+$').hasMatch(x),
      )
      .toList();
  while (a.length > 1 && a[0].length <= 2 && !NAME_SHORT_OK.hasMatch(a[0])) {
    a.removeAt(0);
  }
  while (a.length > 1 && a.last.length <= 2 && !NAME_SHORT_OK.hasMatch(a.last)) {
    a.removeLast();
  }
  t = replaceAllGroups(
    a.join(' ').replaceAll(RegExp(r'^[^A-Za-zÀ-ù0-9]+|[^A-Za-zÀ-ù0-9.)]+$'), ''),
    RegExp(r'\s+([,.;:])'),
    r'$1',
  ).trim();
  return jsSlice(t, 0, 64);
}

bool nameLike(String e) {
  final t = letterCount(e);
  final a = e.split(RegExp(r'\s+')).length;
  final compact = e.replaceAll(RegExp(r'\s'), '').length;
  return t >= 4 &&
      t / compact > 0.7 &&
      a <= 8 &&
      !SUP_SKIP.hasMatch(e) &&
      !ADDR_LINE.hasMatch(e) &&
      !RegExp(
        r'\d{3,}',
      ).hasMatch(e.replaceAll(RegExp(r'\d{1,2}[\/.]\d{1,2}[\/.]\d{2,4}'), ''));
}

double _letterRatio(String e) {
  final t = e.replaceAll(RegExp(r'\s'), '');
  return t.isEmpty ? 0 : letterCount(e) / t.length;
}

final _pharmaI = RegExp(r'farmaci|parafarmaci', caseSensitive: false);

String _receiptSupplier(List<String> e) {
  final t = e.take(10).toList();
  final a = t.indexWhere((x) => _pharmaI.hasMatch(x) && _letterRatio(x) > 0.6);
  if (a >= 0) {
    var n = tidyName(t[a]);
    if (n.split(RegExp(r'\s+')).length <= 1 && a + 1 < t.length && t[a + 1].isNotEmpty && nameLike(t[a + 1])) {
      n += ' ${tidyName(t[a + 1])}';
    }
    if (n.length >= 4) return n;
  }
  for (final x in t.take(6)) {
    if (nameLike(x)) return tidyName(x);
  }
  return '';
}

final _cedente = RegExp(
  r'^(?:cedente(?:\s*\/\s*prestatore)?|prestatore|denominazione|ragione\s*sociale|emittente)\s*[:\-]?\s*(.*)$',
  caseSensitive: false,
);
final _docStart = RegExp(
  r'^(fattura|ricevuta|parcella|nota|documento)\b',
  caseSensitive: false,
);
final _company = RegExp(
  r'\b(s\.?r\.?l|s\.?p\.?a|s\.?n\.?c|s\.?a\.?s)\b',
  caseSensitive: false,
);
final _prefixTitle = RegExp(
  r'^(studio|dott\.?(ssa)?|dr\.?|prof\.?|centro|ambulatorio|poliambulatorio|clinica)$',
  caseSensitive: false,
);
final _placeStart = RegExp(
  r'^(citt[àa]|comune|prov|loc)',
  caseSensitive: false,
);

String findSupplier(
  List<String> e,
  ({String vat, int line, bool valid})? vat,
  String type,
) {
  if (type == 'scontrino' || type == 'farmacia') {
    final t = _receiptSupplier(e);
    if (t.isNotEmpty) return t;
  }
  for (var t = 0; t < e.length && t < 25; t++) {
    final a = _cedente.firstMatch(e[t]);
    if (a != null) {
      final g = a.group(1) ?? '';
      final i = tidyName(g);
      if (i.length >= 4 && nameLike(i)) return i;
      if (g.isEmpty && t + 1 < e.length && e[t + 1].isNotEmpty && nameLike(e[t + 1])) {
        return tidyName(e[t + 1]);
      }
    }
  }
  final idx = <int>[];
  for (var t = 0; t < e.length && t < 14; t++) {
    final a = e[t];
    if (CUSTOMER_START.hasMatch(a) || _docStart.hasMatch(a)) break;
    if (nameLike(a)) {
      idx.add(t);
    } else if (ADDR_LINE.hasMatch(a) && idx.isNotEmpty) {
      break;
    }
  }
  if (idx.isNotEmpty) {
    for (final t in idx) {
      if (_company.hasMatch(e[t])) return tidyName(e[t]);
    }
    final a = idx[0];
    final hasNext = idx.contains(a + 1);
    var n = tidyName(e[a]);
    if (hasNext) {
      final t = tidyName(e[a + 1]);
      if (t.isNotEmpty && _prefixTitle.hasMatch(n)) n += ' $t';
    }
    if (n.length >= 4) return n;
  }
  if (vat != null) {
    for (var a = vat.line - 1; a >= 0 && a >= vat.line - 4; a--) {
      if (nameLike(e[a])) return tidyName(e[a]);
    }
  }
  for (final x in e.take(10)) {
    if (nameLike(x) && !CUSTOMER_START.hasMatch(x) && !_placeStart.hasMatch(x)) {
      return tidyName(x);
    }
  }
  return '';
}

// ---------------------------------------------------------------- descrizione

final _pct = RegExp(r'\d+\s*%');
final _junk = RegExp(r'[€|_~*#=<>«»\[\]{}\\]+');
final _qtyPrefix = RegExp(
  r'^\s*(\d+([.,]\d+)?\s*(x|pz|n\.?|nr\.?|h|ore)?\b[\s.\-:]*)+',
  caseSensitive: false,
);
final _codes = RegExp(r'\b[A-Z]{0,3}\d{4,}\b');

String _cleanDesc(String e) {
  var t = e.replaceAll(AMT_RE, ' ').replaceAll(_pct, ' ').replaceAll(_junk, ' ');
  t = t.replaceFirst(SUM_START, '').replaceFirst(_qtyPrefix, '').replaceAll(_codes, ' ');
  t = t.replaceAll(RegExp(r'(?<=[A-Za-zÀ-ù])0(?=[a-zà-ù])'), 'o');
  final a = t
      .split(RegExp(r'\s+'))
      .where(
        (x) =>
            x.isNotEmpty &&
            !(x.length == 1 && !RegExp('[aeoiAEOI&]').hasMatch(x)) &&
            !RegExp(r'^[^A-Za-zÀ-ù0-9]+$').hasMatch(x) &&
            !RegExp(r'^\d+$').hasMatch(x),
      )
      .toList();
  return a.join(' ').replaceAll(RegExp(r'^[^A-Za-zÀ-ù]+|[\s.\-–:,;]+$'), '').trim();
}

bool descOk(String e) {
  final t = letterCount(e);
  return t >= 8 &&
      e.split(RegExp(r'\s+')).length >= 2 &&
      t / e.replaceAll(RegExp(r'\s'), '').length > 0.75 &&
      !SUM_NOISE.hasMatch(e);
}

final _pharmaSum = RegExp(
  r'farmaci|parafarmaci|\bfar[a-z]{0,3}(cia|zia|macia)\b|tipi\s*spesa\s*730',
);
final _descHead = RegExp(
  r'^(descrizione|oggetto|causale|dettaglio)\b',
  caseSensitive: false,
);

// Prestazione letta dalla tabella delle voci della fattura: la riga d'intestazione con «Descrizione»
// (o «Prestazione») e le colonne di quantità e prezzi, poi le righe con un importo fino ai totali.
final _tabDesc = RegExp(r'\b(descrizione|prestazion[ei])\b', caseSensitive: false);
final _tabCols = RegExp(r'q\.?\s*t[aà]\b|quantit|prezzo|importo|\biva\b|codice|\bdente\b', caseSensitive: false);
final _tabNotItems =
    RegExp(r'aliquota|imponibil|imposta|codice\s*iva|dettaglio\s*(importi|pagament)', caseSensitive: false);
final _tabStop =
    RegExp(r'operazione\s*esente|esente\s*iva|dettaglio\s*importi|codice\s*iva|^\s*note\b', caseSensitive: false);
final _tabColWords = RegExp(
  r'\b(descrizione|prestazion[ei]|q\.?\s*t[aà]|quantit[aà]|prezzo|unit\w*|sconto|importo|iva|codice|cod|dente|totale|tariffa|onorario|tipo|prodotto|finale|detraibile|numero)\b\.*',
  caseSensitive: false,
);
final _tabDoctor = RegExp(r'\s*\b(effettuat\w*|eseguit\w*|appuntament\w*|erogat\w*)\b.*$', caseSensitive: false);
final _tabPerson = RegExp(r'dott|\bdr\b|fisioterapist|\bsig\.', caseSensitive: false);
final _tabCont = RegExp(r'^(del|della|delle|dello|dei|degli|di|da|per|con|come|e|ed|in|al|alla|allo|sul|sulla)\b',
    caseSensitive: false);
final _tabTailWord =
    RegExp(r'^(e|€|-|[A-Z]|[A-Z]\d{1,2}|del|della|delle|dei|di|da|per|con|ed|in|al)$', caseSensitive: false);
const _glueWords = {
  'ECOGRAFIA',
  'ECOGRAFICA',
  'ECOGRAFICO',
  'VISITA',
  'SPECIALISTICA',
  'SPECIALISTICO',
  'SEDUTA',
  'TRATTAMENTO',
  'RIABILITAZIONE',
  'VALUTAZIONE',
  'PAVIMENTO',
  'PELVICO',
  'PROSTATICA',
  'TRANSRETTALE',
  'UROLOGICA',
  'FISIATRICA',
  'CARDIOLOGICA',
  'ORTOPEDICA',
  'DERMATOLOGICA',
  'GINECOLOGICA',
  'OCULISTICA',
  'ADDOME',
  'INFERIORE',
  'SUPERIORE',
  'COMPLETO',
  'COMPLETA',
  'CONTRASTO',
  'CONTROLLO',
  'ESAME',
  'ELETTROCARDIOGRAMMA',
  'DOPPLER',
  'TIROIDE',
  'MAMMARIA',
  'RENALE',
  'PRIMA',
  'SUCCESSIVA',
  'PER',
  'LA',
  'LE',
  'IL',
  'DI',
  'DA',
  'DEL',
  'DELLA',
  'DELLE',
  'CON',
  'SENZA',
  'E',
  'ED',
  'IN',
  'AL',
  'TC',
  'RM',
  'RX',
  'ECG',
};
const _acronyms = {'TC', 'RM', 'RX', 'ECG', 'TAC', 'MOC', 'RMN'};

/// Parole in maiuscolo incollate dall'OCR («ECOGRAFIAPROSTATICA»): si separano solo se si scompongono
/// tutte in parole note e almeno una è lunga, così «ALLE» o «PERLA» restano come sono.
String _unglue(String w) {
  if (w == 'PERLA') return 'PER LA';
  if (w.length < 6 || !RegExp(r'^[A-Z]+$').hasMatch(w) || _glueWords.contains(w)) return w;
  final best = List<List<String>?>.filled(w.length + 1, null);
  best[0] = [];
  for (var i = 1; i <= w.length; i++) {
    for (var j = 0; j < i; j++) {
      final prev = best[j];
      final piece = w.substring(j, i);
      if (prev == null || !_glueWords.contains(piece)) continue;
      if (best[i] == null || prev.length + 1 < best[i]!.length) best[i] = [...prev, piece];
    }
  }
  final r = best[w.length];
  return r != null && r.length >= 2 && r.any((x) => x.length >= 5) ? r.join(' ') : w;
}

String _tidyItem(String raw) {
  var t = _cleanDesc(raw.replaceFirst(_tabDoctor, ''));
  t = t.split(' ').map(_unglue).join(' ');
  // codici di voce o IVA (TC021, C0079, E10), cifre attaccate alle parole, simboli dell'euro letti come «e»
  t = t
      .split(' ')
      .where((x) => !RegExp(r'^[A-Z]{1,4}\d{2,}[A-Z]?$').hasMatch(x) && !RegExp(r"^[A-Za-z€]?\d[\d.,']*$").hasMatch(x))
      .map((x) => x.replaceFirst(RegExp(r'(?<=[A-Za-zÀ-ù]{4})\d+$'), ''))
      .join(' ');
  final p = t.indexOf('(');
  if (p > 0 && descOk(t.substring(0, p).trim())) t = t.substring(0, p);
  final a = t.split(' ').where((x) => x.isNotEmpty).toList();
  while (a.isNotEmpty && _tabTailWord.hasMatch(a.last)) {
    a.removeLast();
  }
  // in testa: simboli e la colonna «detraibile» (Sì / No)
  while (a.isNotEmpty && RegExp(r'^(-|[^A-Za-zÀ-ù]+|no|si|sì)$', caseSensitive: false).hasMatch(a.first)) {
    a.removeAt(0);
  }
  t = a.join(' ').replaceAll(RegExp(r'[\s.\-–:,;]+$'), '').trim();
  if (!RegExp(r'[a-zà-ù]').hasMatch(t) && t.isNotEmpty) {
    // tutto maiuscolo: in minuscolo con l'iniziale maiuscola, tenendo le sigle
    t = t.split(' ').map((x) => _acronyms.contains(x) ? x : x.toLowerCase()).join(' ');
  }
  return t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);
}

String tableSummary(List<String> e, String supplier) {
  final h = e.indexWhere((x) =>
      _tabDesc.hasMatch(x) &&
      (_tabCols.hasMatch(x.replaceFirst(_tabDesc, ' ')) || _descHead.hasMatch(x.trim())) &&
      !_tabNotItems.hasMatch(x));
  if (h < 0) return '';
  final items = <String>[], plain = <String>[];
  var lastIsItem = false;
  bool ok(String x) =>
      x.isNotEmpty &&
      descOk(x) &&
      !(supplier.isNotEmpty && x.toLowerCase().contains(jsSlice(supplier.toLowerCase(), 0, 16)));
  void add(List<String> to, String x) {
    if (!to.any((y) => y.toLowerCase() == x.toLowerCase())) to.add(x);
  }

  // testo sulla stessa riga dell'intestazione, dopo «Descrizione»
  final m = _tabDesc.firstMatch(e[h])!;
  // nei moduli prestampati («Descrizione della prestazione sanitaria o della cessione») il resto è il titolo
  final inline = RegExp(r'cessione|sanitari', caseSensitive: false).hasMatch(e[h])
      ? ''
      : _tidyItem(e[h].substring(m.end).replaceAll(_tabColWords, ' '));
  if (ok(inline)) {
    add(items, inline);
    lastIsItem = true;
  }
  for (var a = h + 1; a < e.length && a <= h + 10; a++) {
    final l = e[a];
    if (SUM_END.hasMatch(l) || _tabStop.hasMatch(l)) break;
    final hasAmt = _lineAmounts(l).isNotEmpty;
    final c = _tidyItem(l);
    if (hasAmt) {
      lastIsItem = ok(c);
      if (lastIsItem) add(items, c);
    } else if (lastIsItem && !_tabPerson.hasMatch(l) && _tabCont.hasMatch(c) && items.last.length + c.length < 90) {
      // la descrizione continua sulla riga sotto («… per la riabilitazione / del pavimento pelvico»)
      items[items.length - 1] = '${items.last} ${c.toLowerCase()}';
    } else {
      lastIsItem = false;
      if (!_tabPerson.hasMatch(l) && SUM_KEY.hasMatch(c) && ok(c)) add(plain, c);
    }
  }
  final r = items.isNotEmpty ? items : plain;
  // al massimo tre voci, senza tagliarne una a metà
  var out = '';
  for (final x in r.take(3)) {
    final next = out.isEmpty ? x : '$out; $x';
    if (out.isNotEmpty && next.length > 110) break;
    out = next;
  }
  return jsSlice(out, 0, 110);
}

String makeSummary(
  List<String> e,
  String cat,
  String low,
  String supplier,
  String type,
) {
  if ((type == 'scontrino' || type == 'farmacia') && _pharmaSum.hasMatch(low)) {
    return RegExp('parafarmaci').hasMatch(low) && !RegExp(r'\bfarmacia\b').hasMatch(low)
        ? 'Scontrino parafarmacia'
        : 'Scontrino farmacia';
  }
  if (cat == 'E21' && RegExp('casalinghe|casalinga|domestic').hasMatch(low)) {
    return 'Premio assicurazione contro gli infortuni domestici (casalinghe)';
  }
  final tab = tableSummary(e, supplier);
  if (tab.isNotEmpty) return tab;
  final n = <String>[];
  void push(String x) {
    if (x.isEmpty || !descOk(x)) return;
    if (n.any((y) => y.toLowerCase() == x.toLowerCase())) return;
    if (supplier.isNotEmpty && x.toLowerCase().contains(jsSlice(supplier.toLowerCase(), 0, 16))) {
      return;
    }
    n.add(jsSlice(x, 0, 70));
  }

  for (var t = 0; t < e.length && n.isEmpty; t++) {
    if ((SUM_START.hasMatch(e[t]) || _descHead.hasMatch(e[t])) && !_tabNotItems.hasMatch(e[t])) {
      for (var a = t; a < e.length && a < t + 6 && n.isEmpty && !(a > t && SUM_END.hasMatch(e[a])); a++) {
        push(_cleanDesc(e[a]));
      }
      if (n.isNotEmpty) break;
    }
  }
  if (n.isEmpty) {
    for (final t in e) {
      if (n.isNotEmpty) break;
      final c = _cleanDesc(t);
      if (SUM_KEY.hasMatch(c) && !SUM_NOISE.hasMatch(t.replaceAll(AMT_RE, ' '))) {
        push(c);
      }
    }
  }
  if (n.isNotEmpty) return n.join('; ');
  final s = CAT_META[cat];
  return cat != 'ND' && s != null ? s.label.replaceFirst(RegExp(r'^.*? - '), '') : '';
}

// ---------------------------------------------------------------- fatture e parcelle

List<({double v, int line})> _lastAmountOn(
  List<String> e,
  RegExp t,
  RegExp? a,
) {
  final i = <({double v, int line})>[];
  for (var o = 0; o < e.length; o++) {
    final n = fixDecimals(stripDates(e[o])).toLowerCase();
    if (!t.hasMatch(n) || (a != null && a.hasMatch(n)) || _detraib.hasMatch(n)) {
      continue;
    }
    final r = _lineAmounts(e[o]);
    if (r.isNotEmpty) i.add((v: r.last.v, line: o));
  }
  return i;
}

double _max(Iterable<double> x) => x.reduce((a, b) => b > a ? b : a);

AmountPick? _reconcileInvoice(List<String> e, AmountPick? t) {
  final a = _lastAmountOn(e, LBL_I, RegExp(r'totale|cassa|contribut'));
  final i = _lastAmountOn(e, LBL_C, RegExp(r'totale\s*doc'));
  final o = _lastAmountOn(
    e,
    RegExp(r'\bbollo\b'),
    RegExp(r'superior|limite|soglia|virtual|assolt'),
  );
  if (a.isEmpty || i.isEmpty) return t;
  final n = _max(a.map((x) => x.v));
  final r = i.map((x) => x.v).where((x) => x <= 0.35 * n && x > 0).toList();
  if (r.isEmpty) return t;
  final s = _max(r);
  final l = _allAmounts(e);
  final c = l.any(
    (x) => (x.amount - round2(n - s)).abs() < 0.005 && !a.any((y) => y.line == x.line),
  );
  final d = round2(c ? n : n + s);
  final u = o.isNotEmpty ? o.last.v : 0.0;
  final p = u > 0 && u <= 20 ? u : 0.0;
  final m = _lastAmountOn(
    e,
    RegExp(r'\biva\b|imposta'),
    RegExp(r'esente|imponibil|totale|aliquota|bollo'),
  ).map((x) => x.v).where((x) => x < 0.3 * n && x > 0).toList();
  final f = m.isNotEmpty ? _max(m) : 0.0;
  final g = <double>[];
  for (final x in [d, round2(d + p), round2(d + f), round2(d + f + p)]) {
    if (!g.contains(x)) g.add(x);
  }
  final h = t?.amount ?? 0.0;
  final b = (h - n).abs() < 0.005 || (h - d).abs() < 0.005;
  if (h > d + 0.005 || (h >= d - 0.005 && !b) || (b && f == 0 && p == 0 && h >= d - 0.005)) {
    return t;
  }
  final v = f > 0 || p > 0;
  final cand = g
      .where(
        (x) => (!(b && v) || x > h + 0.005) && l.any((y) => (y.amount - x).abs() < 0.005),
      )
      .toList();
  stableSort<double>(cand, (x, y) => sgn(y - x));
  if (cand.isNotEmpty) {
    final E = cand.first;
    final hit = l.firstWhere((x) => (x.amount - E).abs() < 0.005);
    return AmountPick(
      amount: E,
      match: fmtComma(E),
      line: hit.line,
      conf: 'alta',
      kw: 500,
      score: 500,
      why: [
        '${c ? 'quadra con imponibile (cassa inclusa)' : 'quadra con imponibile + cassa'}${E > d ? ' + IVA/bollo' : ''}',
      ],
    );
  }
  final y = round2(d + f + p);
  return AmountPick(
    amount: y,
    match: fmtComma(y),
    line: -1,
    conf: 'media',
    kw: 300,
    score: 300,
    why: [
      'calcolato: imponibile ${fmtComma(n)} + cassa ${fmtComma(s)}${f != 0 ? ' + IVA ${fmtComma(f)}' : ''}${p != 0 ? ' + bollo ${fmtComma(p)}' : ''} (totale non letto)',
    ],
  );
}

final _cassaLine = RegExp(
  r'contribut\w*\s*previd\w*|\bcassa\b|\brivalsa\b|\benpa\w*',
  caseSensitive: false,
);
final _totDocI = RegExp(r'totale\s*doc', caseSensitive: false);
final _nettoCorr = RegExp(
  r'netto\s*(corrisposto|incassato|percepito)',
  caseSensitive: false,
);
final _word4 = RegExp(r'[a-z]{4,}', caseSensitive: false);

AmountPick? _reconstructNet(List<String> e, AmountPick? t) {
  final a = e.indexWhere(
    (x) => _cassaLine.hasMatch(x) && !_totDocI.hasMatch(x),
  );
  if (a < 0) return t;
  if (!e.any((x) => _nettoCorr.hasMatch(x))) return t;
  for (var k = 0; k < e.length; k++) {
    if (_nettoCorr.hasMatch(e[k]) &&
        (_lineAmounts(e[k]).isNotEmpty ||
            (k + 1 < e.length &&
                e[k + 1].isNotEmpty &&
                _lineAmounts(e[k + 1]).isNotEmpty &&
                !_word4.hasMatch(e[k + 1].replaceAll(AMT_RE, ''))))) {
      return t;
    }
  }
  final i = <double>[];
  for (var k = 0; k < a; k++) {
    for (final x in _lineAmounts(e[k])) {
      i.add(x.v);
    }
  }
  if (i.isEmpty) return t;
  final o = _max(i);
  final n = _lineAmounts(e[a]);
  final pm = RegExp(r'(\d{1,2})\s*%').firstMatch(e[a]);
  final pv = pm != null ? int.parse(pm.group(1)!) : -1;
  final r = (pv == 2 || pv == 4) ? pv : 4;
  final s = n.isNotEmpty ? n.last.v : round2(o * r / 100);
  var l = round2(o + s);
  if ((l - jsRound(l)).abs() <= 0.03) l = jsRound(l);
  if (t != null && t.amount != null && t.amount! >= l - 0.005) return t;
  return AmountPick(
    amount: l,
    match: fmtComma(l),
    line: -1,
    conf: 'media',
    kw: 300,
    score: 300,
    why: [
      'ricostruito: prestazione ${fmtComma(o)} + contributo $r% (totale «netto corrisposto» non leggibile)',
    ],
  );
}

// ---------------------------------------------------------------- scontrino POS allegato

class PosResult {
  final double amount;
  final int line;
  final String conf;
  final int signals;
  final String text;
  const PosResult(this.amount, this.line, this.conf, this.signals, this.text);
}

final _posSkip = RegExp(
  r'stan|terminal|\baid\b|\*{2,}|\bora\b|\bcarta\s*n|\bpan\b',
  caseSensitive: false,
);
final _posEuro = RegExp(r'import|eur|euro', caseSensitive: false);
final _posTot = RegExp(
  r'i?m?p\w{0,3}rto|\btotale\b|\beur\b|euro|pagat|addebit|\bsale\b|\bacquisto\b',
  caseSensitive: false,
);

/// Legge l'importo da uno scontrino del POS (pagamento con carta) fotografato a parte.
PosResult? parsePos(String? e) {
  if (e == null || e.isEmpty) return null;
  final t = e.split('\n').map(normLine).where((x) => x.isNotEmpty).toList();
  final sig = POS_SIGNAL.allMatches(e).map((m) => m.group(0)!.toLowerCase()).toSet();
  if (sig.length < 2) return null;
  ({double amount, int line, int w, String text})? best;
  for (var i = 0; i < t.length; i++) {
    final a = fixDecimals(stripDates(t[i]));
    if (_posSkip.hasMatch(a) && !_posEuro.hasMatch(a)) continue;
    final ms = AMT_RE.allMatches(a).toList();
    if (ms.isEmpty) continue;
    final n = parseAmount(ms.last.group(1)!);
    if (!(n > 0 && n < 5e4)) continue;
    final r = _posTot.hasMatch(a) ? 2 : 1;
    if (best == null || r > best.w || (r == best.w && n > best.amount)) {
      best = (amount: n, line: i, w: r, text: t[i]);
    }
  }
  if (best == null) return null;
  return PosResult(
    best.amount,
    best.line,
    best.w == 2 && sig.length >= 3 ? 'alta' : 'media',
    sig.length,
    best.text,
  );
}

// ---------------------------------------------------------------- documento completo

class ParsedDocument {
  final String raw;
  final List<String> lines;
  final List<({double amount, String label})> alts;
  final Map<String, int> catScores;
  final String supplier;
  final String supplierVat;
  final bool vatValid;
  final String summary;
  final double? deductible;
  final double? nonDeductible;
  final String dedNote;
  final int dedLine;
  final double? amount;
  final String? amountConf;
  final List<String> amountWhy;
  final int amountLine;
  final String? amountMatch;
  final String? date;
  final int dateLine;
  final String dateWhy;
  final String dateSkipped;
  final List<String> dateAlts;
  final String? cf;
  final int cfLine;
  final String cfMethod;
  final bool cfCertain;
  final String type;
  final String category;
  final PosResult? pos;

  ParsedDocument({
    required this.raw,
    required this.lines,
    required this.alts,
    required this.catScores,
    required this.supplier,
    required this.supplierVat,
    required this.vatValid,
    required this.summary,
    required this.deductible,
    required this.nonDeductible,
    required this.dedNote,
    required this.dedLine,
    required this.amount,
    required this.amountConf,
    required this.amountWhy,
    required this.amountLine,
    required this.amountMatch,
    required this.date,
    required this.dateLine,
    required this.dateWhy,
    required this.dateSkipped,
    required this.dateAlts,
    required this.cf,
    required this.cfLine,
    required this.cfMethod,
    required this.cfCertain,
    required this.type,
    required this.category,
    this.pos,
  });

  /// Stessa forma dell'oggetto restituito dalla web app (senza il POS), per i confronti.
  Map<String, Object?> toJson() => {
        'raw': raw,
        'lines': lines,
        'alts': [
          for (final a in alts) {'amount': a.amount, 'label': a.label},
        ],
        'catScores': catScores,
        'supplier': supplier,
        'supplierVat': supplierVat,
        'vatValid': vatValid,
        'summary': summary,
        'deductible': deductible,
        'nonDeductible': nonDeductible,
        'dedNote': dedNote,
        'dedLine': dedLine,
        'amount': amount,
        'amountConf': amountConf,
        'amountWhy': amountWhy,
        'amountLine': amountLine,
        'amountMatch': amountMatch,
        'date': date,
        'dateLine': dateLine,
        'dateWhy': dateWhy,
        'dateSkipped': dateSkipped,
        'dateAlts': dateAlts,
        'cf': cf,
        'cfLine': cfLine,
        'cfMethod': cfMethod,
        'cfCertain': cfCertain,
        'type': type,
        'category': category,
        'pos': pos == null
            ? null
            : {
                'amount': pos!.amount,
                'line': pos!.line,
                'conf': pos!.conf,
                'signals': pos!.signals,
                'text': pos!.text,
              },
      };
}

String normLine(String e) => e.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

final _dateGlued = RegExp(
  r'(\d{1,2}[-\/.]\d{1,2}[-\/.]20\d{2})(?=\d{2}[:.]\d{2})',
);
final _euroAsSix = RegExp(r'(?<![\d.,])6(\d{1,3}[.,]\d{2})(?!\d)');
final _parcellaHint = RegExp(r'cassa|rivalsa|enpa|contributo\s*integr');
final _dcHint = RegExp(r'documento\s*commerciale|tipi\s*spesa\s*730|id\s*730');
final _pensionCat = RegExp(r'^E(27|28|30)$');
final _aderente = RegExp(
  r'carico\s*(dell.?\s*)?(aderente|lavorator\w*|iscritto)|versament\w*\s*(volontar|dirett)|contribut\w*\s*(volontar|aderente|personal)',
);
final _versTot = RegExp(
  r'totale\s*(versat|contribut|versament)|contribut\w*\s*versat|importo\s*versat|totale\s*complessiv|versamenti\s*dell.?\s*anno',
);

// Ricevute scritte a mano: data senza separatori dopo «Data» («141220.26») e totali senza virgola
// («TOTALE E14800», «da Pagare € 150. co»), che altrimenti si perdono o diventano importi enormi.
final _handDate =
    RegExp(r'(\bdata\b[^\d\n]{0,8})(\d{2})[ .]?(\d{2})[ .]?\d?[ .]?20[ .]?(\d{2})(?!\d)', caseSensitive: false);
final _handTotLine = RegExp(r'da\s*pagare|totale', caseSensitive: false);
final _handCents = RegExp(r'(?<![\d.,])[€eE]?\s?(\d{1,4})(?:[.,]\s*|\s+)(?:00|oo|co|0o|o0|c0)(?![\w])');
final _handGlued = RegExp(r'(?<![\d.,])[€E]?(\d{3,4})00(?!\d)');

String handwritingFix(String text) => text.split('\n').map((l) {
      var x = l.replaceAllMapped(_handDate, (m) {
        final d = int.parse(m.group(2)!), mo = int.parse(m.group(3)!);
        if (d < 1 || d > 31 || mo < 1 || mo > 12) return m.group(0)!;
        return '${m.group(1)}${m.group(2)}/${m.group(3)}/20${m.group(4)}';
      });
      if (_handTotLine.hasMatch(x) && !AMT_RE.hasMatch(stripDates(x))) {
        x = x.replaceAllMapped(_handCents, (m) => ' ${m.group(1)},00');
        if (!AMT_RE.hasMatch(stripDates(x))) x = x.replaceAllMapped(_handGlued, (m) => ' ${m.group(1)},00');
      }
      return x;
    }).join('\n');

/// Analizza il testo letto dall'OCR.
/// [known]: codici fiscali delle persone note. [year]: anno fiscale (date oltre l'anno successivo scartate).
/// [forcedType]: tipo di documento scelto dall'utente, se c'è. [posText]: testo dello scontrino POS allegato.
ParsedDocument parseDocument(
  String text, {
  List<String> known = const [],
  int? year,
  String? forcedType,
  String? posText,
}) {
  final y = year ?? DateTime.now().year;
  var e = handwritingFix(replaceAllGroups(text, _dateGlued, r'$1 '));
  final whole = e;
  e = e.replaceAllMapped(_euroAsSix, (m) {
    final full = m.group(0)!, t = m.group(1)!;
    final esc = t.replaceFirst('.', r'\.');
    final without = whole.replaceFirst(full, ' ');
    if (RegExp('(?<![\\d.,])$esc(?!\\d)').hasMatch(without) || RegExp('[eE€]$esc(?!\\d)').hasMatch(whole)) {
      return t;
    }
    return full;
  });
  final n = e.split('\n').map(normLine).where((x) => x.isNotEmpty).toList();
  final r = e.toLowerCase();
  var s = forcedType ?? guessType(r);
  if (forcedType == null &&
      s == 'scontrino' &&
      RegExp('imponibil').hasMatch(r) &&
      _parcellaHint.hasMatch(r) &&
      !_dcHint.hasMatch(r)) {
    s = 'parcella';
  }
  final isInv = invoiceTypes.contains(s);
  var l = isInv ? findInvoiceAmount(n) : findAmount(n);
  if (isInv) {
    l = _reconcileInvoice(n, l);
    l = _reconstructNet(n, l);
  }
  if (!isInv || (l != null && (l.amount == 2 || l.amount == 16))) {
    final counts = <double, int>{};
    for (final line in n) {
      final seen = <double>{};
      for (final m in AMT_RE.allMatches(line)) {
        final v = parseAmount(m.group(1)!);
        if (seen.add(v)) counts[v] = (counts[v] ?? 0) + 1;
      }
    }
    final cur = l != null ? (counts[l.amount] ?? 0) : 0;
    ({double v, int n})? best;
    final small = l != null && (l.amount == 2 || l.amount == 16);
    for (final en in counts.entries) {
      final v = en.key, c = en.value;
      if ((c >= 3 || (small && c >= 2 && v != 2 && v != 16 && v > l.amount!)) &&
          (best == null || c > best.n || (c == best.n && v > best.v))) {
        best = (v: v, n: c);
      }
    }
    if (best != null && best.v != l?.amount && (cur <= 1 || (small && cur <= 3)) && best.v < 1e5) {
      l = AmountPick(
        amount: best.v,
        match: fmtComma(best.v),
        line: -1,
        conf: 'media',
        kw: 150,
        score: 150,
        why: ['valore ripetuto ${best.n} volte nel documento'],
      );
    }
  }
  final c = findDate(n, y);
  final d = findCF(n, known);
  final u = _findDeductible(n);
  double? p = l?.amount;
  double? m = u.ded?.amount;
  final f = u.non?.amount;
  var g = '';
  if (p == null && m != null && f != null) p = round2(m + f);
  if (m == null && f != null && p != null && f <= p) {
    m = round2(p - f);
    g = 'Detraibile calcolato come totale meno non detraibile.';
  }
  if (m != null && p != null) {
    if (m > p + 0.005) {
      g = 'Attenzione: il detraibile supera il totale, controlla quale dei due è stato letto male.';
    } else if (f != null && (m + f - p).abs() > 0.011 && g.isEmpty) {
      g = 'Detraibile e non detraibile non sommano al totale: controlla.';
    }
  }
  final h = guessCategory(r, s);
  if (_pensionCat.hasMatch(h)) {
    final ad = _lastAmountOn(n, _aderente, RegExp(r'datore|azienda'));
    final tot = _lastAmountOn(n, _versTot, RegExp('tfr'));
    if (tot.isNotEmpty) p = _max(tot.map((x) => x.v));
    if (ad.isNotEmpty) {
      m = _max(ad.map((x) => x.v));
      if (p == null || m > p) p = m;
      g = "Quota a carico dell'aderente. Nel limite (5.164,57 EUR fino al 2025, 5.300 EUR dal 2026) concorre anche il versamento del datore; se i contributi passano dal datore usa i punti 412 e 413 della CU.";
    } else if (p != null) {
      g = "Importo dei versamenti: se parte è passata dal datore usa i punti 412 e 413 della CU; se hai versato direttamente al fondo indica l'importo versato.";
    }
  }
  final b = parsePos(posText);
  if (b != null) {
    if (p == null) {
      p = b.amount;
      m = b.amount;
      g = 'Totale e importo presi dallo scontrino POS allegato.';
    } else if (b.amount <= p + 0.005) {
      m = b.amount;
      g = 'Importo ammesso preso dallo scontrino POS allegato (${fmtComma(b.amount)} EUR).';
    } else if (b.amount <= 1.4 * p + 5) {
      final prev = p;
      p = b.amount;
      m = b.amount;
      l = AmountPick(
        conf: 'media',
        why: ['totale corretto con lo scontrino POS'],
        line: -1,
      );
      g = 'Il totale letto (${fmtComma(prev)}) era inferiore allo scontrino POS: adottato l\'importo del POS (${fmtComma(b.amount)} EUR). Controlla.';
    } else {
      g = 'Lo scontrino POS (${fmtComma(b.amount)} EUR) supera il totale letto: controlla.';
    }
  }
  final seen = <String>{};
  final alts = <({double amount, String label})>[];
  final all = _allAmounts(n);
  stableSort<_AA>(all, (x, y) => sgn(y.amount - x.amount));
  for (final x in all) {
    final k = toFixed2(x.amount);
    if (!seen.contains(k) && alts.length < 8) {
      seen.add(k);
      alts.add((
        amount: x.amount,
        label: jsSlice(
          x.text.replaceAll(AMT_RE, '').replaceAll(RegExp(r'\s+'), ' ').trim(),
          0,
          32,
        ),
      ));
    }
  }
  if (b != null) alts.insert(0, (amount: b.amount, label: 'scontrino POS'));
  final scores = categoryScores(r, s);
  final w = guessCategory(r, s);
  final vat = findVat(n);
  final sup = findSupplier(n, vat, s);
  List<String> dateAlts = const [];
  if (c != null) {
    final good = c.all.where((x) => x.s > -7).toList();
    stableSort(good, (x, y) => sgn(y.s - x.s));
    final uniq = <String>[];
    for (final x in good) {
      if (!uniq.contains(x.iso)) uniq.add(x.iso);
    }
    dateAlts = uniq.take(5).toList();
  }
  return ParsedDocument(
    raw: e,
    lines: n,
    alts: alts,
    catScores: scores,
    supplier: sup,
    supplierVat: vat?.vat ?? '',
    vatValid: vat != null && vat.valid,
    summary: makeSummary(n, w, r, sup, s),
    deductible: m,
    nonDeductible: f,
    dedNote: g,
    dedLine: u.ded?.line ?? -1,
    amount: p,
    amountConf: l?.conf,
    amountWhy: l?.why ?? const [],
    amountLine: l?.line ?? -1,
    amountMatch: l?.match,
    date: c?.value,
    dateLine: c?.line ?? -1,
    dateWhy: c != null ? c.why.join(', ') : '',
    dateSkipped: c?.skippedIso ?? '',
    dateAlts: dateAlts,
    cf: d.value,
    cfLine: d.line,
    cfMethod: d.method,
    cfCertain: d.certain,
    type: s,
    category: w,
    pos: b,
  );
}
