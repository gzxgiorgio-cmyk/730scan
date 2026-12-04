import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/ui/format.dart';

void main() {
  test('importi', () {
    expect(euro(1234.5), '1.234,50');
    expect(euro(0.19), '0,19');
    expect(parseEuro('18,40'), 18.4);
    expect(parseEuro('18.40'), 18.4);
    expect(parseEuro('1.234,50'), 1234.5);
    expect(parseEuro(''), isNull);
  });
  test('date', () {
    expect(itToIso('12/11/2026'), '2026-11-12');
    expect(itToIso('12-11-26'), '2026-11-12');
    expect(itToIso('31/02/2026'), isNull);
    expect(isoToIt('2026-11-12'), '12/11/2026');
  });
}
