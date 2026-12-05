import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../core/calc/sim730.dart' show CuItem;
import '../core/ocr/raster.dart';
import '../core/pdf/pdfium.dart';

/// Una pagina di PDF pronta per il riconoscimento: l'immagine (per l'archivio e, se serve, per l'OCR)
/// e il testo che il PDF contiene già.
class PdfPageRead {
  final RgbaImage image;
  final String text;
  final int pages;
  const PdfPageRead(this.image, this.text, this.pages);

  /// Come nella web app: con almeno 60 caratteri di testo il PDF non è una scansione e non serve l'OCR.
  bool get hasText => text.replaceAll(RegExp(r'\s'), '').length >= 60;
}

bool isPdfFile(String path) => path.toLowerCase().endsWith('.pdf');

/// Numero di pagine del PDF.
Future<int> pdfPageCount(Uint8List bytes) => Isolate.run(() {
      final d = Pdfium.open().load(bytes);
      try {
        return d.pageCount;
      } finally {
        d.close();
      }
    });

/// Legge la pagina [page] (da 1). Se il PDF ne ha meno, legge l'ultima.
Future<PdfPageRead> pdfReadPage(Uint8List bytes, int page) => Isolate.run(() {
      final d = Pdfium.open().load(bytes);
      try {
        final n = d.pageCount;
        if (n == 0) throw const PdfException('il PDF non ha pagine');
        final i = (page.clamp(1, n)) - 1;
        // lato lungo 1800 pixel, come la web app: basta per l'OCR e per rileggere la foto
        return PdfPageRead(d.render(i, maxSide: 1800), d.text(i), n);
      } finally {
        d.close();
      }
    });

/// Testo di tutte le pagine (fino a [maxPages]), per i documenti come la Certificazione Unica.
Future<String> pdfAllText(Uint8List bytes, {int maxPages = 12}) => Isolate.run(() {
      final d = Pdfium.open().load(bytes);
      try {
        final n = d.pageCount < maxPages ? d.pageCount : maxPages;
        return [for (var i = 0; i < n; i++) d.text(i)].join('\n');
      } finally {
        d.close();
      }
    });

/// Salva l'immagine della pagina come PNG in [path] (serve come "foto" del documento).
Future<void> savePng(RgbaImage img, String path) async {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(img.data, img.width, img.height, ui.PixelFormat.rgba8888, c.complete);
  final image = await c.future;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  await File(path).writeAsBytes(data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
}

/// Pezzi di testo delle prime pagine con la posizione (y dall'alto), per leggere la Certificazione Unica.
Future<List<CuItem>> pdfCuItems(Uint8List bytes, {int maxPages = 12}) => Isolate.run(() {
      final d = Pdfium.open().load(bytes);
      try {
        final out = <CuItem>[];
        final n = d.pageCount < maxPages ? d.pageCount : maxPages;
        for (var i = 0; i < n; i++) {
          final h = d.pageHeight(i);
          for (final w in pdfWords(d.chars(i))) {
            out.add(CuItem(i + 1, w.s, w.l, h - w.y, w.h));
          }
        }
        return out;
      } finally {
        d.close();
      }
    });
