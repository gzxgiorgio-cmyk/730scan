// Applica repairOcrText ai testi: modalità "bench" (aggiunge le varianti +fix a un risultato di ocr_bench)
// o "cases" (riscrive il campo text di un file di casi).
import 'dart:convert';
import 'dart:io';
import '../lib/core/ocr/ocr_repair.dart';

void main(List<String> a) {
  final data = jsonDecode(File(a[1]).readAsStringSync()) as List;
  if (a[0] == 'bench') {
    for (final x in data) {
      final res = x['res'] as Map;
      for (final k in res.keys.toList()) {
        res['$k+fix'] = {...(res[k] as Map), 'text': repairOcrText(res[k]['text'] as String)};
      }
    }
  } else {
    for (final x in data) {
      x['text'] = repairOcrText(x['text'] as String);
    }
  }
  File(a[2]).writeAsStringSync(jsonEncode(data));
}
