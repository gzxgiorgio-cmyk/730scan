// Piccoli aiuti per riprodurre in Dart il comportamento esatto del codice JavaScript della web app.

/// Ordinamento stabile (come Array.prototype.sort): List.sort di Dart non garantisce stabilità.
void stableSort<T>(List<T> list, int Function(T a, T b) compare) {
  if (list.length < 2) return;
  final tmp = List<T>.of(list);
  _mergeSort(list, tmp, 0, list.length, compare);
}

void _mergeSort<T>(List<T> a, List<T> tmp, int lo, int hi, int Function(T, T) cmp) {
  if (hi - lo < 2) return;
  final mid = (lo + hi) >> 1;
  _mergeSort(a, tmp, lo, mid, cmp);
  _mergeSort(a, tmp, mid, hi, cmp);
  var i = lo, j = mid, k = lo;
  while (i < mid && j < hi) {
    if (cmp(a[j], a[i]) < 0) {
      tmp[k++] = a[j++];
    } else {
      tmp[k++] = a[i++];
    }
  }
  while (i < mid) {
    tmp[k++] = a[i++];
  }
  while (j < hi) {
    tmp[k++] = a[j++];
  }
  for (var x = lo; x < hi; x++) {
    a[x] = tmp[x];
  }
}

/// Converte la differenza di un comparatore JS (numero qualsiasi) in -1/0/1.
int sgn(num v) => v < 0 ? -1 : (v > 0 ? 1 : 0);

/// Math.round di JavaScript: la metà va verso +infinito.
double jsRound(double x) {
  final r = x.floorToDouble();
  return (x - r) >= 0.5 ? r + 1 : r;
}

double round2(double e) => jsRound(100 * e) / 100;

/// Number.prototype.toFixed(2).
String toFixed2(double v) => v.toStringAsFixed(2);

/// Importo all'italiana con due decimali e la virgola.
String fmtComma(double v) => toFixed2(v).replaceFirst('.', ',');

/// String.prototype.slice(start, end) con indici tolleranti.
String jsSlice(String s, int start, [int? end]) {
  final n = s.length;
  var a = start < 0 ? (n + start).clamp(0, n) : start.clamp(0, n);
  var b = end == null ? n : (end < 0 ? (n + end).clamp(0, n) : end.clamp(0, n));
  if (b < a) return '';
  return s.substring(a, b);
}

/// Sostituzioni stile JS con "$1", "$2"… nella stringa di rimpiazzo.
String replaceAllGroups(String s, RegExp re, String template) => s.replaceAllMapped(re, (m) => _expand(m, template));

String replaceFirstGroups(String s, RegExp re, String template) =>
    s.replaceFirstMapped(re, (m) => _expand(m, template));

String _expand(Match m, String t) {
  final out = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    if (c == r'$' && i + 1 < t.length) {
      final d = t.codeUnitAt(i + 1) - 48;
      if (d >= 1 && d <= 9 && d <= m.groupCount) {
        out.write(m.group(d) ?? '');
        i++;
        continue;
      }
    }
    out.write(c);
  }
  return out.toString();
}

/// Conta le lettere (stesso insieme della web app: A-Z, a-z e le accentate À-ù).
final _letter = RegExp(r'[A-Za-zÀ-ù]');
int letterCount(String s) => _letter.allMatches(s).length;
