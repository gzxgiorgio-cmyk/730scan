// Familiari a carico (limiti di reddito e convivenza) e modo di pagamento: dati inventati.
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/calc/sim730.dart';
import 'package:scan730/data/models.dart';

void main() {
  test('figlio fino a 24 anni: limite 4.000 euro, poi 2.840,51', () {
    const giovane = FamPerson('RSSLCU04M15H501Y', rel: 'fig', income: 3500); // 22 anni nel 2026
    const grande = FamPerson('RSSLCU00M15H501Y', rel: 'fig', income: 3500); // 26 anni nel 2026
    expect(notCaricoReason(giovane, 2026), isNull);
    expect(notCaricoReason(grande, 2026), contains('2.840,51'));
  });

  test('chi non è a carico esce dal calcolo con le sue spese', () {
    final f = familyFromPeople(const [
      FamPerson('RSSMRA80A01H501U', rel: 'dich'),
      FamPerson('BNCNNA82C41H501X', rel: 'con', income: 9000),
      FamPerson('VRDGNN50A01H501Z', rel: 'alt', conv: false),
    ], 2026)!;
    expect(f.coniuge, isFalse);
    expect(f.altri, 0);
    expect(f.cfs, ['RSSMRA80A01H501U']);
    expect(f.esclusi, hasLength(2));
  });

  test('pagamento tracciabile: farmaci esclusi, visite private incluse', () {
    expect(needsTraceableFor('E1', 'farmacia', 'FARMACIA CENTRALE'), isFalse);
    expect(needsTraceableFor('E1', 'fattura', 'AZIENDA OSPEDALIERA'), isFalse);
    expect(needsTraceableFor('E1', 'fattura', 'Studio dentistico Bianchi'), isTrue);
    expect(needsTraceableFor('E1', 'scontrino', 'FARMACIA CENTRALE'), isFalse);
    expect(needsTraceableFor('E1', 'scontrino', 'Ottica Vista Chiara'), isFalse);
    expect(needsTraceableFor('E8-29', 'fattura', 'Clinica veterinaria'), isTrue);
    expect(needsTraceableFor('E21', 'altro', ''), isFalse);
    expect(payWarning('E1', 'fattura', 'Studio', 'cont'), contains('contanti'));
    expect(guessPayment('TOTALE 50,00\nPAGAMENTO ELETTRONICO'), 'tracc');
    expect(guessPayment('TOTALE 50,00\nCONTANTI 50,00'), 'cont');
    expect(guessPayment('TOTALE 50,00'), '');
    expect(guessPayment('', pos: true), 'tracc');
  });
}
