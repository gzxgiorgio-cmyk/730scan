import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/data/backup.dart';

// Un backup con foto grandi (milioni di caratteri) non deve fermare l'app con «Stack Overflow».
void main() {
  test('foto grande nel backup: si legge', () {
    final r = Random(1);
    final bytes = Uint8List.fromList(List.generate(6000000, (_) => r.nextInt(256)));
    final url = 'data:image/jpeg;base64,${base64.encode(bytes)}';
    final doc = {'id': 'a1', 'date': '2026-03-10', 'amount': 10, 'category': 'E1', 'image': url};
    final c = readBackup(jsonEncode({'app': '730scan', 'version': 2, 'docs': [doc], 'people': []}));
    expect(c.expenses.length, 1);
    expect(c.images['a1']!.$1.length, 6000000);
    expect(c.images['a1']!.$2, 'jpg');
  });

  test('foto con a capo nel testo e tipi non ammessi', () {
    expect(dataImage('data:image/png;base64,iVBO\nRw0K\nGgo=')?.$2, 'png');
    expect(dataImage('data:text/html;base64,PGI+'), isNull);
    expect(dataImage('data:image/svg+xml;base64,PHN2Zz4='), isNull);
  });
}
