import '../core/parse/receipt_parser.dart' show cfValid;

/// 1234.5 → "1.234,50"
String euro(double v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2);
  final parts = s.split('.');
  final ip = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < ip.length; i++) {
    if (i > 0 && (ip.length - i) % 3 == 0) b.write('.');
    b.write(ip[i]);
  }
  return '${neg ? '-' : ''}$b,${parts[1]}';
}

/// "18,40" "18.40" "1.234,50" → numero; null se vuoto o non valido.
double? parseEuro(String s) {
  var t = s.trim().replaceAll('€', '').replaceAll(' ', '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  } else if (RegExp(r'^\d{1,3}(\.\d{3})+$').hasMatch(t)) {
    t = t.replaceAll('.', '');
  }
  return double.tryParse(t);
}

/// "2026-11-12" → "12/11/2026"
String isoToIt(String iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
  return m == null ? iso : '${m[3]}/${m[2]}/${m[1]}';
}

/// "12/11/2026" (anche 12-11-26) → "2026-11-12"; null se non valida.
String? itToIso(String s) {
  final m = RegExp(r'^\s*(\d{1,2})\s*[\/\-.]\s*(\d{1,2})\s*[\/\-.]\s*(\d{2}|\d{4})\s*$').firstMatch(s);
  if (m == null) return null;
  var y = int.parse(m[3]!);
  if (y < 100) y += 2000;
  final mo = int.parse(m[2]!), d = int.parse(m[1]!);
  final dt = DateTime.tryParse('$y-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}');
  if (dt == null || dt.month != mo || dt.day != d) return null;
  return '$y-${mo.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
}

String cfNormalize(String s) => s.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
bool isCfValid(String s) => cfValid(cfNormalize(s));
