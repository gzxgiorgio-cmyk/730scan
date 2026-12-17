// Scrittura di PDF semplici senza librerie esterne: testo in Helvetica (con le lettere accentate),
// linee e immagini JPEG o RGB. Basta per il report della documentazione delle spese.
import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

// Larghezze dei caratteri di Helvetica e Helvetica-Bold (codici 32-255 in WinAnsi), in millesimi del corpo.
const _helv = <int>[
  278,
  278,
  355,
  556,
  556,
  889,
  667,
  191,
  333,
  333,
  389,
  584,
  278,
  333,
  278,
  278,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  278,
  278,
  584,
  584,
  584,
  556,
  1015,
  667,
  667,
  722,
  722,
  667,
  611,
  778,
  722,
  278,
  500,
  667,
  556,
  833,
  722,
  778,
  667,
  778,
  722,
  667,
  611,
  722,
  667,
  944,
  667,
  667,
  611,
  278,
  278,
  278,
  469,
  556,
  333,
  556,
  556,
  500,
  556,
  556,
  278,
  556,
  556,
  222,
  222,
  500,
  222,
  833,
  556,
  556,
  556,
  556,
  333,
  500,
  278,
  556,
  500,
  722,
  500,
  500,
  500,
  334,
  260,
  334,
  584,
  761,
  556,
  0,
  222,
  556,
  333,
  1000,
  556,
  556,
  333,
  1000,
  667,
  333,
  1000,
  0,
  611,
  0,
  0,
  222,
  222,
  333,
  333,
  350,
  556,
  1000,
  333,
  1000,
  500,
  333,
  944,
  0,
  500,
  667,
  278,
  333,
  556,
  556,
  556,
  556,
  260,
  556,
  333,
  737,
  370,
  556,
  584,
  333,
  737,
  333,
  400,
  584,
  333,
  333,
  333,
  556,
  537,
  278,
  333,
  333,
  365,
  556,
  834,
  834,
  834,
  611,
  667,
  667,
  667,
  667,
  667,
  667,
  1000,
  722,
  667,
  667,
  667,
  667,
  278,
  278,
  278,
  278,
  722,
  722,
  778,
  778,
  778,
  778,
  778,
  584,
  778,
  722,
  722,
  722,
  722,
  667,
  667,
  611,
  556,
  556,
  556,
  556,
  556,
  556,
  889,
  500,
  556,
  556,
  556,
  556,
  278,
  278,
  278,
  278,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  584,
  611,
  556,
  556,
  556,
  556,
  500,
  556,
  500,
];
const _helvB = <int>[
  278,
  333,
  474,
  556,
  556,
  889,
  722,
  238,
  333,
  333,
  389,
  584,
  278,
  333,
  278,
  278,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  556,
  333,
  333,
  584,
  584,
  584,
  611,
  975,
  722,
  722,
  722,
  722,
  667,
  611,
  778,
  722,
  278,
  556,
  722,
  611,
  833,
  722,
  778,
  667,
  778,
  722,
  667,
  611,
  722,
  667,
  944,
  667,
  667,
  611,
  333,
  278,
  333,
  584,
  556,
  333,
  556,
  611,
  556,
  611,
  556,
  333,
  611,
  611,
  278,
  278,
  556,
  278,
  889,
  611,
  611,
  611,
  611,
  389,
  556,
  333,
  611,
  556,
  778,
  556,
  556,
  500,
  389,
  280,
  389,
  584,
  761,
  556,
  0,
  278,
  556,
  500,
  1000,
  556,
  556,
  333,
  1000,
  667,
  333,
  1000,
  0,
  611,
  0,
  0,
  278,
  278,
  500,
  500,
  350,
  556,
  1000,
  333,
  1000,
  556,
  333,
  944,
  0,
  500,
  667,
  278,
  333,
  556,
  556,
  556,
  556,
  280,
  556,
  333,
  737,
  370,
  556,
  584,
  333,
  737,
  333,
  400,
  584,
  333,
  333,
  333,
  611,
  556,
  278,
  333,
  333,
  365,
  556,
  834,
  834,
  834,
  611,
  722,
  722,
  722,
  722,
  722,
  722,
  1000,
  722,
  667,
  667,
  667,
  667,
  278,
  278,
  278,
  278,
  722,
  722,
  778,
  778,
  778,
  778,
  778,
  584,
  778,
  722,
  722,
  722,
  722,
  667,
  667,
  611,
  556,
  556,
  556,
  556,
  556,
  556,
  889,
  556,
  556,
  556,
  556,
  556,
  278,
  278,
  278,
  278,
  611,
  611,
  611,
  611,
  611,
  611,
  611,
  584,
  611,
  611,
  611,
  611,
  611,
  556,
  611,
  556,
];

/// Codici WinAnsi (cp1252) dei caratteri oltre Latin-1 che si usano nei testi italiani.
const _cp1252 = <int, int>{
  0x20AC: 0x80, 0x201A: 0x82, 0x0192: 0x83, 0x201E: 0x84, 0x2026: 0x85, 0x2020: 0x86, 0x2021: 0x87, 0x02C6: 0x88, //
  0x2030: 0x89, 0x0160: 0x8A, 0x2039: 0x8B, 0x0152: 0x8C, 0x017D: 0x8E, 0x2018: 0x91, 0x2019: 0x92, 0x201C: 0x93,
  0x201D: 0x94, 0x2022: 0x95, 0x2013: 0x96, 0x2014: 0x97, 0x02DC: 0x98, 0x2122: 0x99, 0x0161: 0x9A, 0x203A: 0x9B,
  0x0153: 0x9C, 0x017E: 0x9E, 0x0178: 0x9F, 0x2212: 0x2D, 0x00A0: 0x20,
};

List<int> _ansi(String s) {
  final out = <int>[];
  for (final r in s.runes) {
    if (r >= 32 && r < 127) {
      out.add(r);
    } else if (_cp1252.containsKey(r)) {
      out.add(_cp1252[r]!);
    } else if (r >= 160 && r <= 255) {
      out.add(r);
    } else {
      out.add(0x3F); // ?
    }
  }
  return out;
}

class _Image {
  final int w, h;
  final Uint8List data;
  final bool jpeg;
  final bool gray;
  _Image(this.w, this.h, this.data, this.jpeg, {this.gray = false});
}

/// Documento PDF in millimetri, con l'origine in alto a sinistra (come jsPDF nella web app).
class SimplePdf {
  static const pageW = 210.0, pageH = 297.0;
  static const _k = 72 / 25.4; // punti per millimetro
  final List<StringBuffer> _pages = [];
  final List<Set<int>> _pageImages = [];
  final List<_Image> _images = [];
  bool _bold = false;
  double _size = 10;
  (double, double, double) _rgb = (0, 0, 0);
  int _page = 0;

  SimplePdf() {
    addPage();
  }

  StringBuffer get _cur => _pages[_page];

  void addPage() {
    _pages.add(StringBuffer());
    _pageImages.add({});
    _page = _pages.length - 1;
  }

  int get pageCount => _pages.length;

  /// Torna a scrivere su una pagina già creata (ad esempio per i piè di pagina con il numero totale).
  void usePage(int i) => _page = i;

  void font({bool? bold, double? size}) {
    if (bold != null) _bold = bold;
    if (size != null) _size = size;
  }

  /// Grigio del testo: 0 nero, 1 bianco.
  void gray(double g) => _rgb = (g, g, g);

  /// Colore del testo (componenti da 0 a 1).
  void color(double r, double g, double b) => _rgb = (r, g, b);

  String _c((double, double, double) c) => '${_num(c.$1)} ${_num(c.$2)} ${_num(c.$3)}';

  /// Rettangolo pieno; con [radius] gli angoli sono arrotondati.
  void rect(double x, double y, double w, double h, (double, double, double) fill, {double radius = 0}) {
    if (radius <= 0) {
      _cur.write('${_c(fill)} rg ${_num(x * _k)} ${_num((pageH - y - h) * _k)} ${_num(w * _k)} ${_num(h * _k)} re f\n');
      return;
    }
    final r = radius.clamp(0, w < h ? w / 2 : h / 2).toDouble();
    const q = 0.5523; // approssimazione del quarto di cerchio
    double px(double v) => v * _k;
    double py(double v) => (pageH - v) * _k;
    final b = StringBuffer('${_c(fill)} rg ')
      ..write('${_num(px(x + r))} ${_num(py(y))} m ')
      ..write('${_num(px(x + w - r))} ${_num(py(y))} l ')
      ..write('${_num(px(x + w - r + r * q))} ${_num(py(y))} ${_num(px(x + w))} ${_num(py(y + r - r * q))} '
          '${_num(px(x + w))} ${_num(py(y + r))} c ')
      ..write('${_num(px(x + w))} ${_num(py(y + h - r))} l ')
      ..write('${_num(px(x + w))} ${_num(py(y + h - r + r * q))} ${_num(px(x + w - r + r * q))} ${_num(py(y + h))} '
          '${_num(px(x + w - r))} ${_num(py(y + h))} c ')
      ..write('${_num(px(x + r))} ${_num(py(y + h))} l ')
      ..write('${_num(px(x + r - r * q))} ${_num(py(y + h))} ${_num(px(x))} ${_num(py(y + h - r + r * q))} '
          '${_num(px(x))} ${_num(py(y + h - r))} c ')
      ..write('${_num(px(x))} ${_num(py(y + r))} l ')
      ..write('${_num(px(x))} ${_num(py(y + r - r * q))} ${_num(px(x + r - r * q))} ${_num(py(y))} '
          '${_num(px(x + r))} ${_num(py(y))} c f\n');
    _cur.write(b.toString());
  }

  /// Larghezza del testo in millimetri con il carattere corrente.
  double width(String s, {bool? bold, double? size}) {
    final t = (bold ?? _bold) ? _helvB : _helv;
    var w = 0;
    for (final c in _ansi(s)) {
      w += c >= 32 && c <= 255 ? t[c - 32] : 556;
    }
    return w / 1000 * (size ?? _size) / _k;
  }

  /// Taglia il testo alla larghezza [maxW] (mm), con i puntini se serve.
  String fit(String s, double maxW) {
    if (width(s) <= maxW) return s;
    var t = s;
    while (t.isNotEmpty && width('$t…') > maxW) {
      t = t.substring(0, t.length - 1);
    }
    return '${t.trimRight()}…';
  }

  String _num(double v) => v.toStringAsFixed(2);

  /// Scrive [s] con la linea di base a [y] mm dall'alto. [align]: 'left', 'right' (x è il bordo destro), 'center'.
  void text(String s, double x, double y, {String align = 'left'}) {
    if (s.isEmpty) return;
    final xx = align == 'right' ? x - width(s) : (align == 'center' ? x - width(s) / 2 : x);
    final bytes = _ansi(s);
    final esc = StringBuffer();
    for (final b in bytes) {
      if (b == 0x28 || b == 0x29 || b == 0x5C) {
        esc.write('\\${String.fromCharCode(b)}');
      } else if (b < 32 || b > 126) {
        esc.write('\\${b.toRadixString(8).padLeft(3, '0')}');
      } else {
        esc.writeCharCode(b);
      }
    }
    _cur.write('BT /${_bold ? 'F2' : 'F1'} ${_num(_size)} Tf ${_c(_rgb)} rg '
        '${_num(xx * _k)} ${_num((pageH - y) * _k)} Td ($esc) Tj ET\n');
  }

  void line(double x1, double y1, double x2, double y2,
      {double gray = 0.6, double w = 0.2, (double, double, double)? rgb}) {
    _cur.write('${_c(rgb ?? (gray, gray, gray))} RG ${_num(w * _k)} w ${_num(x1 * _k)} ${_num((pageH - y1) * _k)} m '
        '${_num(x2 * _k)} ${_num((pageH - y2) * _k)} l S\n');
  }

  /// Immagine JPEG (byte del file) nel riquadro x, y, w, h in millimetri.
  bool jpeg(Uint8List bytes, double x, double y, double w, double h) {
    final size = jpegSize(bytes);
    if (size == null) return false;
    _place(_Image(size.$1, size.$2, bytes, true, gray: size.$3 == 1), x, y, w, h);
    return true;
  }

  /// Immagine da pixel RGBA (ad esempio una pagina di PDF o una foto PNG decodificata).
  void rgba(int w, int h, Uint8List rgba, double x, double y, double ww, double hh) {
    final rgb = Uint8List(w * h * 3);
    for (var i = 0, j = 0; i < w * h * 4; i += 4, j += 3) {
      rgb[j] = rgba[i];
      rgb[j + 1] = rgba[i + 1];
      rgb[j + 2] = rgba[i + 2];
    }
    _place(_Image(w, h, Uint8List.fromList(ZLibCodec(level: 6).encode(rgb)), false), x, y, ww, hh);
  }

  void _place(_Image img, double x, double y, double w, double h) {
    _images.add(img);
    final n = _images.length;
    _pageImages[_page].add(n);
    _cur.write('q ${_num(w * _k)} 0 0 ${_num(h * _k)} ${_num(x * _k)} ${_num((pageH - y - h) * _k)} cm /Im$n Do Q\n');
  }

  /// Dimensioni (larghezza, altezza, componenti) di un JPEG dal segmento SOF.
  static (int, int, int)? jpegSize(Uint8List b) {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2;
    while (i + 9 < b.length) {
      if (b[i] != 0xFF) return null;
      final m = b[i + 1];
      final len = (b[i + 2] << 8) | b[i + 3];
      if ((m >= 0xC0 && m <= 0xC3) ||
          (m >= 0xC5 && m <= 0xC7) ||
          (m >= 0xC9 && m <= 0xCB) ||
          (m >= 0xCD && m <= 0xCF)) {
        final h = (b[i + 5] << 8) | b[i + 6], w = (b[i + 7] << 8) | b[i + 8];
        return (w, h, b[i + 9]);
      }
      i += 2 + len;
    }
    return null;
  }

  Uint8List save() {
    final out = BytesBuilder();
    final offsets = <int>[];
    void obj(String body, [Uint8List? stream]) {
      offsets.add(out.length);
      out.add(latin1.encode('${offsets.length} 0 obj\n$body'));
      if (stream != null) {
        out.add(latin1.encode('stream\n'));
        out.add(stream);
        out.add(latin1.encode('\nendstream'));
      }
      out.add(latin1.encode('\nendobj\n'));
    }

    out.add(latin1.encode('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n'));
    final nPages = _pages.length;
    // 1 catalogo, 2 pagine, 3-4 caratteri, poi immagini, poi per ogni pagina: pagina e contenuto
    const fontBase = 3;
    final imgBase = fontBase + 2;
    final pageBase = imgBase + _images.length;
    obj('<< /Type /Catalog /Pages 2 0 R >>');
    obj('<< /Type /Pages /Count $nPages /Kids [${[
      for (var i = 0; i < nPages; i++) '${pageBase + 2 * i} 0 R'
    ].join(' ')}] >>');
    obj('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>');
    obj('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>');
    for (final im in _images) {
      obj(
          '<< /Type /XObject /Subtype /Image /Width ${im.w} /Height ${im.h} /ColorSpace /${im.gray ? 'DeviceGray' : 'DeviceRGB'} '
          '/BitsPerComponent 8 /Filter /${im.jpeg ? 'DCTDecode' : 'FlateDecode'} /Length ${im.data.length} >>\n',
          im.data);
    }
    for (var i = 0; i < nPages; i++) {
      final xo = _pageImages[i].map((n) => '/Im$n ${imgBase + n - 1} 0 R').join(' ');
      obj('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${_num(pageW * _k)} ${_num(pageH * _k)}] '
          '/Resources << /Font << /F1 $fontBase 0 R /F2 ${fontBase + 1} 0 R >>${xo.isEmpty ? '' : ' /XObject << $xo >>'} >> '
          '/Contents ${pageBase + 2 * i + 1} 0 R >>');
      final content = Uint8List.fromList(ZLibCodec().encode(latin1.encode(_pages[i].toString())));
      obj('<< /Length ${content.length} /Filter /FlateDecode >>\n', content);
    }
    final xref = out.length;
    final sb = StringBuffer('xref\n0 ${offsets.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      sb.write('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    sb.write('trailer\n<< /Size ${offsets.length + 1} /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
    out.add(latin1.encode(sb.toString()));
    return out.toBytes();
  }
}
