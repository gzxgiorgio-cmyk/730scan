// Confronta il fornitore trovato (web app e versione Flutter) con quello giusto su un insieme di testi.
// Uso: dart run tool/supplier_check.dart <casi.json>   (casi: [{text, truth}])
import 'dart:convert';
import 'dart:io';

import '../lib/core/parse/receipt_parser.dart';
import '../lib/core/parse/refine.dart';

String norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[àá]'), 'a')
    .replaceAll(RegExp(r'[èé]'), 'e')
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\b(srl|s r l|spa|s p a|snc|sas|di|del|della|e)\b'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool same(String truth, String got) {
  final a = norm(truth).split(' ').where((x) => x.isNotEmpty).toSet();
  final b = norm(got).split(' ').where((x) => x.isNotEmpty).toList();
  if (a.isEmpty || b.isEmpty) return false;
  final ov = b.where(a.contains).length / (a.length < b.length ? a.length : b.length);
  return ov >= 0.5;
}

void main(List<String> args) {
  final cases = jsonDecode(File(args[0]).readAsStringSync()) as List;
  var web = 0, flutter = 0;
  for (var i = 0; i < cases.length; i++) {
    final c = cases[i];
    final p = parseDocument(c['text'] as String, year: 2026);
    final r = refineSupplier((c['text'] as String).split('\n'), p.supplier);
    final w = same(c['truth'] as String, p.supplier), f = same(c['truth'] as String, r);
    if (w) web++;
    if (f) flutter++;
    if (!f || !w || r != p.supplier) {
      stdout.writeln(
          '${c['id']}: giusto "${c['truth']}"  web "${p.supplier}"${w ? ' ✓' : ''}  flutter "$r"${f ? ' ✓' : ''}');
    }
  }
  stdout.writeln('fornitore giusto: web $web/${cases.length}, flutter $flutter/${cases.length}');
}
