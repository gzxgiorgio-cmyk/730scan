// Misura dell'immagine di una pagina PDF: una pagina senza misure dà un messaggio chiaro, non un errore interno.
import 'package:flutter_test/flutter_test.dart';
import 'package:scan730/core/pdf/pdfium.dart';

void main() {
  test('pagina A4 con il lato lungo di 1800 pixel', () {
    expect(pageRenderSize(595, 842, 1800), (1272, 1800));
  });

  test('una pagina di misura zero dà un messaggio chiaro', () {
    expect(() => pageRenderSize(0, 842, 1800), throwsA(isA<PdfException>()));
    expect(() => pageRenderSize(0, 0, 1800), throwsA(isA<PdfException>()));
    expect(() => pageRenderSize(double.nan, 842, 1800), throwsA(isA<PdfException>()));
  });
}
