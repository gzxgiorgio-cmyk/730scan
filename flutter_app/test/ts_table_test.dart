import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/ts/ts_compare.dart';

// Elenco inventato nel formato CSV del Sistema TS.
const csv = '''Data emissione;Data pagamento;Numero documento;Emesso da;Denominazione;Partita IVA;Tipo spesa;Importo (in euro);Spesa detraibile;Importo totale (in euro);Detraibile;Pagamento;Rimborsato;Tipo spesa rimborso;Importo rimborso
10-03-2025;10-03-2025;'12/25';Professionista Sanitario;STUDIO ESEMPIO   ;'12345678903';;;;80;'SI';'Tracciato';NO;;
;;;;;;SR - Visita specialistica;80;'SI';;;;;;
12-04-2025;12-04-2025;'7';Professionista Sanitario;VETERINARIO ESEMPIO   ;'01234567890';;;;45;'SI';'Tracciato';NO;;
;;;;;;SV - Spese veterinarie;45;'SI';;;;;;
20-05-2025;20-05-2025;'99';Farmacia;FARMACIA ESEMPIO VIA ROMA 1;'09876543210';;;;12,5;'SI';'Non tracciato';NO;;
;;;;;;FC - Farmaco;12,5;'SI';;;;;;
''';

void main() {
  final l = parseTsCsv(csv, 'RSSMRA80A01H501U_spese_sanitarie.csv')!;

  test('le spese veterinarie SV restano fuori dal rigo E1', () {
    expect(l.rows[1].detrAmount, 0);
    expect(l.rows[0].detrAmount, 80);
  });

  test('due file con lo stesso contenuto hanno la stessa impronta, anche con nomi diversi', () {
    final other = parseTsCsv(csv, 'VRDLGU70B02F205X_spese_sanitarie.csv')!;
    expect(other.cf, isNot(l.cf));
    expect(tsSignature(other), tsSignature(l));
  });

  test('tabella: corrisponde, manca nell\'app, solo nell\'app, fuori dal rigo E1, in ordine di data', () {
    final docs = [
      const TsDoc('a', '2025-03-10', 80, 80, 0, 'Studio Esempio', '12345678903'),
      const TsDoc('b', '2025-06-01', 30, 30, 0, 'Ottica Esempio', ''),
    ];
    final t = tsTable(compareTs(l.rows, docs), const []);
    expect([for (final x in t) x.status], ['ok', 'out', 'missing', 'extra']);
    expect(t.first.ts, 80);
    expect(t.first.app, 80);
    expect(t[2].app, isNull);
    expect(t[3].ts, isNull);
  });

  test('si confronta il detraibile: stesso totale ma importo ammesso diverso dà importo diverso', () {
    final docs = [const TsDoc('a', '2025-03-10', 80, 60, 0, 'Studio Esempio', '12345678903')];
    final t = tsTable(compareTs(l.rows, docs), const []);
    final first = t.firstWhere((x) => x.docId == 'a');
    expect(first.status, 'diff');
    expect(first.ts, 80);
    expect(first.app, 60);
    expect(first.flag, 'SI');
    expect(t.firstWhere((x) => x.status == 'out').flag, 'SI');
  });
}
