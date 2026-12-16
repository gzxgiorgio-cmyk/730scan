// Lettura dei PDF con PDFium (la libreria dei PDF di Chrome) tramite dart:ffi, senza pacchetti esterni:
// immagine di una pagina per l'OCR e testo della pagina, quando il PDF ce l'ha già (fatture elettroniche,
// CU, ricevute scaricate). Stesso comportamento della web app, che usa pdf.js.
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import '../ocr/raster.dart';

class PdfException implements Exception {
  final String message;
  const PdfException(this.message);
  @override
  String toString() => message;
}

typedef _VoidN = Void Function();
typedef _VoidD = void Function();
typedef _LoadMemN = Pointer<Void> Function(Pointer<Uint8>, Int32, Pointer<Uint8>);
typedef _LoadMemD = Pointer<Void> Function(Pointer<Uint8>, int, Pointer<Uint8>);
typedef _PtrN = Void Function(Pointer<Void>);
typedef _PtrD = void Function(Pointer<Void>);
typedef _CountN = Int32 Function(Pointer<Void>);
typedef _CountD = int Function(Pointer<Void>);
typedef _LoadPageN = Pointer<Void> Function(Pointer<Void>, Int32);
typedef _LoadPageD = Pointer<Void> Function(Pointer<Void>, int);
typedef _SizeN = Float Function(Pointer<Void>);
typedef _SizeD = double Function(Pointer<Void>);
typedef _BmpCreateN = Pointer<Void> Function(Int32, Int32, Int32);
typedef _BmpCreateD = Pointer<Void> Function(int, int, int);
typedef _FillN = Int32 Function(Pointer<Void>, Int32, Int32, Int32, Int32, UnsignedLong);
typedef _FillD = int Function(Pointer<Void>, int, int, int, int, int);
typedef _RenderN = Void Function(Pointer<Void>, Pointer<Void>, Int32, Int32, Int32, Int32, Int32, Int32);
typedef _RenderD = void Function(Pointer<Void>, Pointer<Void>, int, int, int, int, int, int);
typedef _BufN = Pointer<Uint8> Function(Pointer<Void>);
typedef _BufD = Pointer<Uint8> Function(Pointer<Void>);
typedef _TextLoadN = Pointer<Void> Function(Pointer<Void>);
typedef _TextLoadD = Pointer<Void> Function(Pointer<Void>);
typedef _UniN = Uint32 Function(Pointer<Void>, Int32);
typedef _UniD = int Function(Pointer<Void>, int);
typedef _BoxN = Int32 Function(
    Pointer<Void>, Int32, Pointer<Double>, Pointer<Double>, Pointer<Double>, Pointer<Double>);
typedef _BoxD = int Function(Pointer<Void>, int, Pointer<Double>, Pointer<Double>, Pointer<Double>, Pointer<Double>);
typedef _OriginN = Int32 Function(Pointer<Void>, Int32, Pointer<Double>, Pointer<Double>);
typedef _OriginD = int Function(Pointer<Void>, int, Pointer<Double>, Pointer<Double>);
typedef _FontN = Double Function(Pointer<Void>, Int32);
typedef _FontD = double Function(Pointer<Void>, int);
typedef _ErrN = UnsignedLong Function();
typedef _ErrD = int Function();
typedef _MallocN = Pointer<Void> Function(Size);
typedef _MallocD = Pointer<Void> Function(int);

/// Un pezzo di testo della pagina con la sua posizione (punti PDF, y verso l'alto).
class PdfChar {
  final String ch;

  /// Bordo sinistro e destro del carattere, linea di base, corpo del carattere.
  final double l, r, y, size;
  const PdfChar(this.ch, this.l, this.r, this.y, this.size);
}

class Pdfium {
  final DynamicLibrary _lib;
  late final _VoidD _init = _lib.lookupFunction<_VoidN, _VoidD>('FPDF_InitLibrary');
  late final _LoadMemD _loadMem = _lib.lookupFunction<_LoadMemN, _LoadMemD>('FPDF_LoadMemDocument');
  late final _PtrD _closeDoc = _lib.lookupFunction<_PtrN, _PtrD>('FPDF_CloseDocument');
  late final _CountD _pageCount = _lib.lookupFunction<_CountN, _CountD>('FPDF_GetPageCount');
  late final _LoadPageD _loadPage = _lib.lookupFunction<_LoadPageN, _LoadPageD>('FPDF_LoadPage');
  late final _PtrD _closePage = _lib.lookupFunction<_PtrN, _PtrD>('FPDF_ClosePage');
  late final _SizeD _width = _lib.lookupFunction<_SizeN, _SizeD>('FPDF_GetPageWidthF');
  late final _SizeD _height = _lib.lookupFunction<_SizeN, _SizeD>('FPDF_GetPageHeightF');
  late final _BmpCreateD _bmpCreate = _lib.lookupFunction<_BmpCreateN, _BmpCreateD>('FPDFBitmap_Create');
  late final _FillD _fill = _lib.lookupFunction<_FillN, _FillD>('FPDFBitmap_FillRect');
  late final _RenderD _render = _lib.lookupFunction<_RenderN, _RenderD>('FPDF_RenderPageBitmap');
  late final _BufD _buffer = _lib.lookupFunction<_BufN, _BufD>('FPDFBitmap_GetBuffer');
  late final _CountD _stride = _lib.lookupFunction<_CountN, _CountD>('FPDFBitmap_GetStride');
  late final _PtrD _bmpDestroy = _lib.lookupFunction<_PtrN, _PtrD>('FPDFBitmap_Destroy');
  late final _TextLoadD _textLoad = _lib.lookupFunction<_TextLoadN, _TextLoadD>('FPDFText_LoadPage');
  late final _PtrD _textClose = _lib.lookupFunction<_PtrN, _PtrD>('FPDFText_ClosePage');
  late final _CountD _textCount = _lib.lookupFunction<_CountN, _CountD>('FPDFText_CountChars');
  late final _UniD _unicode = _lib.lookupFunction<_UniN, _UniD>('FPDFText_GetUnicode');
  late final _BoxD _box = _lib.lookupFunction<_BoxN, _BoxD>('FPDFText_GetCharBox');
  late final _OriginD _origin = _lib.lookupFunction<_OriginN, _OriginD>('FPDFText_GetCharOrigin');
  late final _FontD _fontSize = _lib.lookupFunction<_FontN, _FontD>('FPDFText_GetFontSize');
  late final _ErrD _lastError = _lib.lookupFunction<_ErrN, _ErrD>('FPDF_GetLastError');

  static Pdfium? _instance;
  Pdfium._(this._lib) {
    _init();
  }

  /// Apre la libreria (una volta sola per isolate). [path] per i test o una posizione particolare.
  static Pdfium open({String? path}) {
    final i = _instance;
    if (i != null) return i;
    final env = Platform.environment['PDFIUM_LIB'];
    final lib = path != null
        ? DynamicLibrary.open(path)
        : env != null && env.isNotEmpty
            ? DynamicLibrary.open(env)
            : Platform.isWindows
                ? DynamicLibrary.open('pdfium.dll')
                : Platform.isMacOS
                    ? DynamicLibrary.open('libpdfium.dylib')
                    : _openLinux();
    return _instance = Pdfium._(lib);
  }

  static DynamicLibrary _openLinux() {
    if (Platform.isLinux) {
      // accanto al programma (cartella lib del bundle di Flutter)
      final exe = File(Platform.resolvedExecutable).parent.path;
      for (final p in ['$exe/lib/libpdfium.so', '$exe/libpdfium.so']) {
        if (File(p).existsSync()) return DynamicLibrary.open(p);
      }
    }
    return DynamicLibrary.open('libpdfium.so');
  }

  PdfDoc load(Uint8List bytes) {
    final buf = _malloc(bytes.length);
    buf.asTypedList(bytes.length).setAll(0, bytes);
    final doc = _loadMem(buf, bytes.length, nullptr);
    if (doc == nullptr) {
      _free(buf);
      final e = _lastError();
      throw PdfException(e == 4 ? 'il PDF è protetto da password' : 'PDF non leggibile (errore $e)');
    }
    return PdfDoc._(this, doc, buf);
  }
}

class PdfDoc {
  final Pdfium _p;
  Pointer<Void> _doc;
  final Pointer<Uint8> _data; // PDFium legge dal buffer finché il documento è aperto
  PdfDoc._(this._p, this._doc, this._data);

  int get pageCount => _p._pageCount(_doc);

  T _withPage<T>(int index, T Function(Pointer<Void>) f) {
    final page = _p._loadPage(_doc, index);
    if (page == nullptr) {
      throw PdfException('pagina ${index + 1} non leggibile');
    }
    try {
      return f(page);
    } finally {
      _p._closePage(page);
    }
  }

  /// Immagine della pagina [index] (da 0) con il lato lungo di [maxSide] pixel, su fondo bianco.
  RgbaImage render(int index, {int maxSide = 1800}) => _withPage(index, (page) {
        final (w, h) = pageRenderSize(_p._width(page), _p._height(page), maxSide);
        final bmp = _p._bmpCreate(w, h, 0);
        if (bmp == nullptr) {
          throw const PdfException('memoria insufficiente per la pagina');
        }
        try {
          _p._fill(bmp, 0, 0, w, h, 0xFFFFFFFF);
          _p._render(bmp, page, 0, 0, w, h, 0, 0x01 /* FPDF_ANNOT */);
          final stride = _p._stride(bmp);
          final src = _p._buffer(bmp).asTypedList(stride * h);
          final out = Uint8List(w * h * 4);
          for (var y = 0; y < h; y++) {
            var s = y * stride, d = y * w * 4;
            for (var x = 0; x < w; x++, s += 4, d += 4) {
              out[d] = src[s + 2]; // BGRx → RGBA
              out[d + 1] = src[s + 1];
              out[d + 2] = src[s];
              out[d + 3] = 255;
            }
          }
          return RgbaImage(w, h, out);
        } finally {
          _p._bmpDestroy(bmp);
        }
      });

  /// Caratteri della pagina con la loro posizione.
  List<PdfChar> chars(int index) => _withPage(index, (page) {
        final tp = _p._textLoad(page);
        if (tp == nullptr) return const <PdfChar>[];
        final box = _malloc(48).cast<Double>();
        try {
          final n = _p._textCount(tp);
          final out = <PdfChar>[];
          for (var i = 0; i < n; i++) {
            final u = _p._unicode(tp, i);
            if (u == 0 || u == 0xFFFE || u == 0xFFFF) continue;
            final ch = String.fromCharCode(u);
            if (ch.trim().isEmpty) {
              out.add(PdfChar(ch, 0, 0, 0, 0)); // spazio o a capo: separa le parole
              continue;
            }
            final fs = _p._fontSize(tp, i);
            final hasBox = _p._box(tp, i, box, box + 1, box + 2, box + 3) != 0;
            final hasOrigin = _p._origin(tp, i, box + 4, box + 5) != 0;
            if (!hasBox) continue;
            out.add(PdfChar(ch, box[0], box[1], hasOrigin ? box[5] : box[2], fs > 0.5 ? fs : (box[3] - box[2]).abs()));
          }
          return out;
        } finally {
          _free(box.cast());
          _p._textClose(tp);
        }
      });

  /// Altezza della pagina in punti PDF.
  double pageHeight(int index) => _withPage(index, (page) => _p._height(page));

  /// Testo della pagina, riga per riga (le colonne separate da due spazi, come nella web app).
  String text(int index) => pdfLines(chars(index));

  void close() {
    if (_doc == nullptr) return;
    _p._closeDoc(_doc);
    _doc = nullptr;
    _free(_data);
  }
}

/// Misura in pixel dell'immagine di una pagina di [pw]×[ph] punti, con il lato lungo di [maxSide] pixel.
(int, int) pageRenderSize(double pw, double ph, int maxSide) {
  if (!(pw > 0 && ph > 0 && pw.isFinite && ph.isFinite)) {
    throw const PdfException('la pagina del PDF non ha misure valide');
  }
  final scale = maxSide / (pw > ph ? pw : ph);
  return ((pw * scale).round().clamp(1, 8000), (ph * scale).round().clamp(1, 8000));
}

/// Parola del PDF: testo, bordo sinistro e destro, linea di base (y verso l'alto) e corpo del carattere.
typedef PdfWord = ({String s, double l, double r, double y, double h});

/// Parole dai caratteri: caratteri consecutivi sulla stessa riga, senza spazi né salti.
List<PdfWord> pdfWords(List<PdfChar> chars) {
  final items = <PdfWord>[];
  var cur = StringBuffer();
  double l = 0, r = 0, y = 0, h = 0;
  void flush() {
    final s = cur.toString().trim();
    if (s.isNotEmpty) items.add((s: s, l: l, r: r, y: y, h: h));
    cur = StringBuffer();
  }

  for (final c in chars) {
    if (c.ch.trim().isEmpty) {
      flush();
      continue;
    }
    final hh = c.size > 0.5 ? c.size : 8.0;
    if (cur.isNotEmpty) {
      final sameLine = (c.y - y).abs() < (hh > h ? hh : h) * 0.5;
      final gap = c.l - r;
      if (!sameLine || gap > (hh > h ? hh : h) * 0.6 || gap < -hh) flush();
    }
    if (cur.isEmpty) {
      l = c.l;
      y = c.y;
      h = hh;
    }
    cur.write(c.ch);
    r = c.r;
    if (hh > h) h = hh;
  }
  flush();
  return items;
}

/// Ricompone le righe dai caratteri: stessa riga se la base è vicina, colonne separate da due spazi.
String pdfLines(List<PdfChar> chars) {
  final items = pdfWords(chars);
  // righe: dall'alto in basso (y PDF cresce verso l'alto)
  items.sort((a, b) => (b.y - a.y) != 0 ? b.y.compareTo(a.y) : a.l.compareTo(b.l));
  final rows = <({double y, List<PdfWord> it})>[];
  for (final it in items) {
    final tol = it.h * 0.45 > 2 ? it.h * 0.45 : 2.0;
    final row = rows.where((rw) => (rw.y - it.y).abs() < tol).firstOrNull;
    if (row != null) {
      row.it.add(it);
    } else {
      rows.add((y: it.y, it: [it]));
    }
  }
  rows.sort((a, b) => b.y.compareTo(a.y));
  final out = <String>[];
  for (final rw in rows) {
    rw.it.sort((a, b) => a.l.compareTo(b.l));
    final b = StringBuffer();
    for (var i = 0; i < rw.it.length; i++) {
      final it = rw.it[i];
      if (i > 0) {
        final gap = it.l - rw.it[i - 1].r;
        b.write(gap > it.h * 0.9 ? '  ' : ' ');
      }
      b.write(it.s);
    }
    out.add(b.toString());
  }
  return out.join('\n');
}

// ---------------------------------------------------------------- memoria nativa

final DynamicLibrary _crt = Platform.isWindows ? DynamicLibrary.open('ole32.dll') : DynamicLibrary.process();
final _MallocD _cMalloc = _crt.lookupFunction<_MallocN, _MallocD>(Platform.isWindows ? 'CoTaskMemAlloc' : 'malloc');
final _PtrD _cFree = _crt.lookupFunction<_PtrN, _PtrD>(Platform.isWindows ? 'CoTaskMemFree' : 'free');

Pointer<Uint8> _malloc(int bytes) {
  final p = _cMalloc(bytes < 1 ? 1 : bytes);
  if (p == nullptr) throw const PdfException('memoria esaurita');
  return p.cast<Uint8>();
}

void _free(Pointer p) {
  if (p != nullptr) _cFree(p.cast());
}
