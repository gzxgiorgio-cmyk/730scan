import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/calc/sim730.dart';
import 'package:scan730/core/parse/js_compat.dart';
import 'package:scan730/data/calc.dart';

CalcProfile prof(Map<String, Object?> f) => CalcProfile('2025', {...calcDefaults, ...f});

void main() {
  test('i profili di prima diventano un rigo, con il loro tipo e il tempo determinato', () {
    final r = cRows(prof({'s-income': '18000', 's-kind': 'pensione', 's-det': false}));
    expect(r.length, 1);
    expect(r.first.t, '1');
    expect(r.first.amount, 18000);
  });

  test('più righi: totale, tipo del primo rigo e tempo determinato tenuti allineati', () {
    final p = prof({});
    setCRows(p, [CRow('2', d: true, r: '12000'), CRow('1', r: '8000.50')]);
    expect(p.text('s-income'), '20000.5');
    expect(p.text('s-kind'), 'dipendente');
    expect(p.flag('s-det'), isTrue);
    expect(cRows(p).length, 2);
  });

  test('lavoro e pensione: una detrazione per ciascuno, sui propri giorni', () {
    final p = prof({'s-days': '120', 's-days-p': '245'});
    setCRows(p, [CRow('2', r: '6000'), CRow('1', r: '9000')]);
    final parts = cParts(p, cRows(p));
    expect(parts.length, 2);
    expect(parts[0].kind, 'dipendente');
    expect(parts[0].days, 120);
    expect(parts[1].kind, 'pensione');
    expect(parts[1].days, 245);
    final base = detrazioniBase(15000, Famiglia(parts: parts), false);
    final atteso =
        round2(detrazioneReddito('dipendente', 15000, 120, false) + detrazioneReddito('pensione', 15000, 245, false));
    expect(base.lavoro, atteso);
  });

  test('senza giorni di pensione: restano quelli dopo il lavoro', () {
    final p = prof({'s-days': '300'});
    setCRows(p, [CRow('2', r: '6000'), CRow('1', r: '9000')]);
    expect(cDays(p, cRows(p)), (300, 65));
    final q = prof({'s-days': '365'});
    setCRows(q, [CRow('2', r: '6000'), CRow('1', r: '9000')]);
    expect(cParts(q, cRows(q)).map((x) => x.kind).toList(), ['dipendente']);
  });
}
