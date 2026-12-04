// Esegue il parser Dart su un file di casi (JSON: [{text, known, year}]) e scrive i risultati in JSON.
// Serve a confrontarlo con la web app: vedi tool/README.md.
import 'dart:convert';
import 'dart:io';

import '../lib/core/parse/receipt_parser.dart';

void main(List<String> args) {
  final cases = jsonDecode(File(args[0]).readAsStringSync()) as List;
  final out = [
    for (final c in cases)
      parseDocument(c['text'] as String,
              known: (c['known'] as List).cast<String>(), year: c['year'] as int, posText: c['pos'] as String?)
          .toJson()
  ];
  File(args[1]).writeAsStringSync(jsonEncode(out));
}
