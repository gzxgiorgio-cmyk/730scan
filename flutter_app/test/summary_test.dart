// Descrizione della spesa presa dalla tabella delle voci della fattura (testi inventati, con gli errori tipici dell'OCR).
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/parse/receipt_parser.dart';

const _head = '''CENTRO MEDICO ESEMPIO S.R.L.
VIA DELLE ROSE 1
00100 ROMA RM
Partita IVA 01234567890
Direttore sanitario: Dott. Mario Verdi
FATTURA  Data  10/03/2026  Numero  12
Destinatario
ROSSI MARIO
Codice fiscale RSSMRA80A01H501U
''';

const _tail =
    '''Operazione esente Iva art.10 comma 1, n.18, del D.P.R. n.633/1972
Codice IVA  Descrizione  Imponibile  Aliquota  Imposta
E10  Esente art.10 DPR633/72  e75,00  %000  0,00
Dettaglio Importi
Bancomat 40,00 e  Bonifico bancario MUTUA 35,00
Spese di trasporto  Spese di incasso  Merci e servizi  Sconti  Bolli
Totale documento  e75.00
''';

String _sum(String body) =>
    parseDocument('$_head$body\n$_tail', known: const [], year: 2026).summary;

void main() {
  test('la voce della tabella, non i pagamenti in fondo', () {
    expect(
      _sum('Codice  Descrizione  Q.ta  Prezzo unit.  Sconto  Importo  Iva\n'
          'ECOGRAFIAPROSTATICA TRANSRETTALE  1  e 75,00  E75.00  E10\n'
          'EFFETTUATODADOTT.BIANCHILUCA,\n'
          'APPUNTAMENTODEL10/03/2026'),
      'Ecografia prostatica transrettale',
    );
  });

  test('voce su due righe, senza il nome del medico', () {
    expect(
      _sum('Codice  Descrizione  Q.ta  Prezzo unit.  Sconto  Importo  IVA\n'
          'TRATTAMENTO PERLA RIABILITAZIONE  1  50,00  E50.,00  E10\n'
          'DELPAVIMENTO PELVICO EFFETTUATO\n'
          'DA DOTT.SSA NERI ANNA,FISIOTERAPISTA\n'
          'APPUNTAMENTODEL10/03/2026'),
      'Trattamento per la riabilitazione del pavimento pelvico',
    );
  });

  test('più voci con importo', () {
    expect(
      _sum('Codice  Descrizione  Q.ta  Prezzo unit.  Sconto  Importo  IVA\n'
          'VISITA SPECIALISTICAUROLOGICA  -  E70,00  70,00  E10\n'
          'ECOGRAFIA ADDOME INFERIORE  1  e 5,00  E5,00  E10'),
      'Visita specialistica urologica; Ecografia addome inferiore',
    );
  });

  test('ricevuta scritta a mano: data attaccata e totale senza virgola', () {
    // testo inventato, come lo legge il modello per la scrittura a mano
    const t = 'Dott ROSSI ANNA  Odontoiatra\n'
        'Partita IVA 01234567890  Data  141220.26  RICEVUTA n. 12\n'
        'C.F. RSSMRA80A01H501U\n'
        'DESCRIZIONE DELLA PRESTAZIONE SANITARIA O DELLA CESSIONE  IMPORTO\n'
        'VISITA DI CONTROLLO  58,00  90,00\n'
        'RITENUTA D\'ACCONTO  BONIFICO  TOTALE  E14800\n'
        'Bollo  IVA  %  200\n'
        'da Pagare €  150.  co\n';
    final r = parseDocument(t, known: const ['RSSMRA80A01H501U'], year: 2026);
    expect(r.date, '2026-12-14');
    expect(r.amount, 150);
    expect(r.summary.toLowerCase(), isNot(contains('cessione')));
    expect(handwritingFix('Data 1412120.26'), 'Data 14/12/2026');
    expect(handwritingFix('Totale 25,50'), 'Totale 25,50');
  });
}
