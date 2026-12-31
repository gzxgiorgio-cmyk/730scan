import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/calc/sim730.dart';

// Previdenza complementare (E27, E28, E30): tetto unico 5.164,57 euro fino al 2025, 5.300 dal 2026
// (legge di bilancio 2026, L. 199/2025, comma 201).
SimRow row(int year, List<SimDoc> docs) =>
    simulate730(docs, 40000, SimOptions(year: year)).rows.firstWhere((r) => r.cat == docs.first.cat);

void main() {
  test('2026: 5.300 euro in E27 sono tutti deducibili', () {
    final r = row(2026, const [SimDoc('E27', 5300)]);
    expect(r.base, 5300);
    expect(r.note.contains('5.300'), isTrue);
  });

  test('2025: con 5.300 euro si deduce fino a 5.164,57', () {
    final r = row(2025, const [SimDoc('E27', 5300)]);
    expect(r.base, 5164.57);
    expect(r.note.contains('5.164,57'), isTrue);
  });

  test('2026: il tetto è unico tra E27 e E30', () {
    final res = simulate730(const [SimDoc('E27', 4000), SimDoc('E30', 2000)], 40000, SimOptions(year: 2026));
    final tot = res.rows.where((r) => r.cat == 'E27' || r.cat == 'E30').fold(0.0, (a, r) => a + r.base);
    expect(tot, 5300);
  });
}
