// Backup compatibile con la web app (dati inventati). Il file cifrato in fixtures è stato creato con
// Web Crypto (lo stesso codice della web app), password "prova-password-1".
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/backup/crypto.dart';
import 'package:scan730/data/backup.dart';
import 'package:scan730/data/models.dart';
import 'package:scan730/data/store.dart';

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

Expense _e(String id, {String cf = 'RSSMRA80A01H501U'}) => Expense(
      id: id,
      createdAt: DateTime.utc(2026, 2, 1, 9),
      date: '2026-02-01',
      fiscalYear: 2026,
      type: 'farmacia',
      category: 'E1',
      amount: 42.5,
      deductible: 30,
      refund: 5,
      cf: cf,
      supplier: 'FARMACIA CENTRALE',
      supplierVat: '01234567890',
      summary: 'Farmaci',
      note: 'nota',
      rawText: 'TOTALE 42,50',
      posText: 'IMPORTO 30,00',
      posAmount: 30,
    );

void main() {
  group('cifratura', () {
    test('SHA-256 e HMAC sui vettori noti', () {
      expect(_hex(sha256(utf8.encode('abc'))), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(_hex(hmacSha256(utf8.encode('key'), utf8.encode('The quick brown fox jumps over the lazy dog'))),
          'f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8');
    });
    test('PBKDF2 (RFC 7914)', () {
      expect(_hex(pbkdf2(utf8.encode('passwd'), utf8.encode('salt'), 1, 64)),
          '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783');
    });
    test('AES-256-GCM: cifra e decifra, rifiuta un file alterato', () {
      final key = List.generate(32, (i) => i), iv = List.generate(12, (i) => 100 + i);
      final msg = utf8.encode('contenuto di prova àèéìòù' * 9);
      final sealed = aesGcmEncrypt(key, iv, msg);
      expect(utf8.decode(aesGcmDecrypt(key, iv, sealed)), utf8.decode(msg));
      sealed[5] ^= 1;
      expect(() => aesGcmDecrypt(key, iv, sealed), throwsFormatException);
    });
    // Valori di riferimento calcolati con la libreria "cryptography" di Python (OpenSSL); i primi due
    // sono i casi 13 e 14 delle prove ufficiali di GCM.
    test('AES-256-GCM uguale alla libreria di riferimento', () {
      expect(_hex(aesGcmEncrypt(List.filled(32, 0), List.filled(12, 0), const [])), '530f8afbc74536b9a963b4f1c4cb738b');
      expect(_hex(aesGcmEncrypt(List.filled(32, 0), List.filled(12, 0), List.filled(16, 0))),
          'cea7403d4d606b6e074ec5d3baf39d18d0d1c8a799996bf0265b98b5d48ab919');
      final key = List.generate(32, (i) => i), iv = List.generate(12, (i) => 100 + i);
      List<int> data(int n) => List.generate(n, (i) => (i * 7) % 256);
      expect(_hex(aesGcmEncrypt(key, iv, data(1))), '4871ab1d53dc3e4e439ac73c2135067109');
      expect(_hex(aesGcmEncrypt(key, iv, data(15))), '481cd07365ca7caf065d19a58e3e08ce31abdd01714fb5defb09562b89b40e');
      expect(
          _hex(aesGcmEncrypt(key, iv, data(17))), '481cd07365ca7caf065d19a58e3e089432e68b2489d6bd7f5d99cfc394f0528dd4');
      expect(_hex(sha256(aesGcmEncrypt(key, iv, data(1000)))),
          'aaa80275d775c897d0e0513bc436858e4cc6076b4cfc22e1cd16da6ebb69aa69');
      final big = aesGcmEncrypt(key, iv, data(70000));
      expect(_hex(sha256(big)), 'b1d66ef518bff610df7df5e6186c2dd333f5542fe6f7bbe56928e65dde91e1af');
      expect(aesGcmDecrypt(key, iv, big), data(70000));
    });
  });

  group('backup', () {
    test('si apre il backup cifrato della web app', () {
      final text = File('test/fixtures/backup_wa_cifrato.json').readAsStringSync();
      expect(() => readBackup(text), throwsA(isA<NeedsPassword>()));
      expect(() => readBackup(text, password: 'sbagliata'),
          throwsA(isA<NeedsPassword>().having((e) => e.wrong, 'wrong', true)));
      final c = readBackup(text, password: 'prova-password-1');
      expect(c.people.map((p) => p.name), ['Mario', 'Lucia']);
      expect(c.people.first.rel, 'dich');
      expect(c.expenses.length, 3);
      final a = c.expenses[0], b = c.expenses[1], d = c.expenses[2];
      expect(a.supplier, 'FARMACIA CENTRALE');
      expect(a.amount, 18.4);
      expect(a.rawText, contains('TOTALE'));
      expect(c.images['wa1']!.$2, 'png');
      // vecchia categoria "visite", importo scritto con la virgola, ammesso vuoto = totale, cf minuscolo
      expect(b.category, 'E1');
      expect(b.amount, 120);
      expect(b.deductible, isNull);
      expect(b.cf, 'BNCLCU85T50F205R');
      expect(b.posAmount, 120);
      expect(b.fiscalYear, 2026);
      // data non valida e codice fiscale non valido scartati
      expect(d.date, '');
      expect(d.cf, '');
      expect(d.fiscalYear, 2025);
      expect(d.deductible, 250);
    });

    test('salvato qui, si riapre uguale (in chiaro e con password)', () {
      final img = Uint8List.fromList([0xff, 0xd8, 0xff, 1, 2, 3]);
      final json = buildBackupJson([_e('a1'), _e('a2', cf: '')],
          const [Person('Mario', 'RSSMRA80A01H501U', rel: 'dich')], (e) => e.id == 'a1' ? img : null);
      final m = jsonDecode(json) as Map;
      expect(m['app'], '730scan');
      expect(m['version'], 4);
      expect((m['docs'] as List).first['image'], startsWith('data:image/jpeg;base64,'));
      for (final text in [json, encryptBackup(json, 'una-password', rnd: Random(1))]) {
        final c = readBackup(text, password: 'una-password');
        final e = c.expenses.first;
        expect(e.id, 'a1');
        expect(e.amount, 42.5);
        expect(e.deductible, 30);
        expect(e.refund, 5);
        expect(e.posAmount, 30);
        expect(e.posText, 'IMPORTO 30,00');
        expect(e.note, 'nota');
        expect(e.createdAt.toUtc(), DateTime.utc(2026, 2, 1, 9));
        expect(c.images['a1']!.$1, img);
        expect(c.images.containsKey('a2'), isFalse);
        expect(c.people.single.rel, 'dich');
      }
    });

    test('un file qualsiasi non è un backup', () {
      expect(() => readBackup('ciao'), throwsFormatException);
      expect(() => readBackup('{"a":1}'), throwsFormatException);
    });

    test('il ripristino aggiunge solo quello che manca', () async {
      final store = Store.memory();
      await store.upsert(_e('a1'));
      await store.savePerson(const Person('', 'RSSMRA80A01H501U'));
      final c = BackupContent([_e('a1'), _e('a2')], const [Person('Mario', 'RSSMRA80A01H501U', rel: 'dich')], const {});
      final (docs, ppl) = await store.importBackup(c);
      expect(docs, 1);
      expect(ppl, 0);
      expect(store.expenses.length, 2);
      expect(store.people.single.name, 'Mario'); // il nome mancante viene preso dal backup
    });

    test('il ripristino può sostituire tutti i documenti, le persone restano', () async {
      final store = Store.memory();
      await store.upsert(_e('vecchio1'));
      await store.upsert(_e('vecchio2'));
      await store.savePerson(const Person('Mario', 'RSSMRA80A01H501U'));
      final (docs, _) = await store.importBackup(BackupContent([_e('nuovo')], const [], const {}), replace: true);
      expect(docs, 1);
      expect(store.expenses.map((e) => e.id), ['nuovo']);
      expect(store.people.single.name, 'Mario');
    });
  });
}
