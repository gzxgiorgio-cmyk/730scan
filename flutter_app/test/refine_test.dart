// Correzioni della versione Flutter al riconoscimento della web app (dati di esempio inventati).
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/ocr/paddle_ocr.dart';
import 'package:scan730/core/parse/analyze.dart';
import 'package:scan730/core/parse/refine.dart';

void main() {
  group('fornitore', () {
    test('ragione sociale, non il direttore sanitario', () {
      const t = 'vetro  Vetrix S.r.l.  Via Roma 6 10100 Torino  vetro\nP.IVA 01234567890\n'
          'Direttore Sanitario Bianchi Carla\nFattura 12-2026  Spettabile\nMARIO ROSSI\nTotale fattura 74,00';
      expect(analyze(t, year: 2026).supplier, 'Vetrix S.r.l.');
    });
    test('forma societaria letta male', () {
      const t = 'vetro  Vetrix S.r..  Via Roma 6 10100 Torino\nP.IVA 01234567890\n'
          'Direttore Sanitario Bianchi Carla\nFattura 12-2026\nTotale fattura 74,00';
      expect(analyze(t, year: 2026).supplier, 'Vetrix S.r.l.');
    });
    test('avviso pagoPA: l’ente creditore', () {
      const t = 'pagoPA  AVVISO DI PAGAMENTO\nENTE CREDITORE  Cod.Fiscale  01522670031\nMARIO ROSSI\n'
          'ASLTORINO\nVIA ROMA 9\n21,15 Euro entro il 20/08/2026';
      expect(analyze(t, year: 2026).supplier, 'ASL TORINO');
    });
    test('colonne unite: la ragione sociale accanto a "Cliente"', () {
      const t = '23 novembre 2026  Documento commerciale\nCliente  PHARMA ONLINE ITALIA S.R.L  Via del Lavoro, 4\n'
          'MARIO ROSSI\nRif. ordine  Metodo di pagamento\nTotale IVA inclusa 11,88';
      expect(analyze(t, year: 2026).supplier, 'PHARMA ONLINE ITALIA S.R.L');
    });
    test('una farmacia resta la farmacia', () {
      const t = 'FARMACIA CENTRALE\nDI BIANCHI DR.SSA LUCIA & C SAS\nP.IVA 01234567890\nTOTALE COMPLESSIVO 6,00';
      expect(analyze(t, year: 2026).supplier, 'FARMACIA CENTRALE');
    });
  });

  group('quota del paziente e scontrino POS', () {
    test('quota paziente scritta sulla fattura', () {
      const t = 'CENTRO DIAGNOSTICO SRL\nFATTURA 1742 del 02/02/2026\nEsame 285,00\nBolli 2,00\n'
          'Totale Documento 287,00\nA Vostro Debito\nQuota Paziente 40,00\nQuota Ente 247,00';
      final a = analyze(t, year: 2026);
      expect(a.amount, 287);
      expect(a.deductible, 40);
      expect(a.note, contains('Quota a carico del paziente'));
    });
    test('scontrino POS letto di traverso con 8 al posto di 0', () {
      const t = 'CENTRO DIAGNOSTICO SRL\nFATTURA 1742 del 02/02/2026\nEsame 75,00\nTotale documento 75,00\n'
          'Bancomat 40,00  Bonifico bancario ASSICURAZIONE 35,00';
      const pos = 'nexi\nMASTERCARD\nACQUISTO\nTML 06889671 STAN 014175\nIMPORTO EUR 48,88\nTRANSAZIONE APPROVATA';
      final a = analyze(t, year: 2026, posText: pos);
      expect(a.parsed.pos?.amount, 40);
      expect(a.deductible, 40);
      expect(a.amount, 75);
    });
    test('fixPosAmount corregge solo cifre che l’OCR confonde', () {
      expect(fixPosAmount(48.88, [40.0, 75.0]), 40.0);
      expect(fixPosAmount(12.50, [40.0, 75.0]), 12.50);
    });
  });

  test('righe girate di 90°: un blocco di rettangoli alti e stretti', () {
    final boxes = [
      for (var i = 0; i < 8; i++) OcrBox(300.0 + i * 30, 500, 0, 20, 300), // scontrino di traverso
      for (var i = 0; i < 20; i++) OcrBox(400, 100.0 + i * 40, 0, 500, 24), // righe normali
    ];
    expect(sidewaysBoxes(boxes).length, 8);
    expect(sidewaysBoxes(boxes.skip(8).toList()), isEmpty);
  });

  test('codice fiscale spezzato e letto male', () {
    final r = refineCf(['CODICE FISCALE', 'RSSMRA 804O1H5O1U'], null, false, const []);
    expect(r.cf, 'RSSMRA80A01H501U');
  });
  test('codice fiscale del medico scartato, si prende quello del paziente', () {
    final r = refineCf(
        ['Cod.Fisc VRDGPP 70C10L219Q', 'Sig.ra Lucia Bianchi', 'Cod.Fisc.BNCLCU 85T5OF2O5R'], null, false, const [],
        supplier: 'Giuseppe Verdi');
    expect(r.cf, 'BNCLCU85T50F205R');
  });
  test('testo qualsiasi lungo 16 caratteri non è un codice fiscale', () {
    expect(refineCf(['PAGAMENTO CONTANTE 0,19'], 'ENTOCONTANTE019I', false, const []).cf, isNull);
  });
  test('partita IVA con il primo 0 letto 9', () {
    expect(refineVat('91798780035'), '01798780035');
    expect(refineVat('02332870035'), '02332870035');
  });
  test('avviso pagoPA: la data è la scadenza', () {
    final an = analyze(
        'AVVISO DI PAGAMENTO pagoPA\nENTE CREDITORE  Cod.Fiscale  01234567890\n21,15Euro  entroll 20/08/2026\n'
        'BANCHE E ALTRI CANALI  RATA UNICA  entroil 20/08/2026',
        year: 2026);
    expect(an.note, contains('scadenza'));
  });
}
