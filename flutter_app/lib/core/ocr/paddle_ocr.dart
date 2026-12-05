// Lettura OCR con PaddleOCR (stessi modelli ONNX della web app), eseguita in modo nativo.
// Pipeline come paddle.js: rilevamento delle righe di testo → riconoscimento di ogni riga → testo per righe.
// In più, rispetto alla web app (vedi OcrConfig): rilettura mirata delle righe incerte.

import 'dart:math' as math;
import 'dart:typed_data';

import 'raster.dart';

/// Esecutore di un modello: riceve il tensore NCHW float32 e restituisce l'uscita con la forma.
typedef ModelRunner = ({Float32List data, List<int> shape}) Function(
  Float32List input,
  List<int> shape,
);

class OcrConfig {
  /// Lato massimo dell'immagine passata al rilevatore (web app: 1600).
  final int detMax;
  final double detThresh, boxScore, unclip;

  /// Righe con fiducia inferiore vengono scartate (web app: 0.35).
  final double minConf;

  /// Rilegge con ritagli alternativi le parti con fiducia sotto questa soglia (0 = mai, come la web app).
  final double rereadBelow;

  const OcrConfig({
    this.detMax = 1600,
    this.detThresh = 0.3,
    this.boxScore = 0.5,
    this.unclip = 1.6,
    this.minConf = 0.35,
    this.rereadBelow = 0,
  });

  /// Comportamento identico alla web app.
  static const web = OcrConfig();

  /// Impostazioni della versione Flutter (scelte con le prove in tool/ocr_bench.dart).
  static const precise = OcrConfig(detMax: 1600, rereadBelow: 0.9);
}

class OcrLine {
  final String text;
  final double conf;
  final double y;
  const OcrLine(this.text, this.conf, this.y);
}

class OcrResult {
  final String text;
  final List<OcrLine> lines;
  final int detMs, recMs, rereads;

  /// Testo scritto di traverso nella stessa foto (es. scontrino del POS pinzato girato), letto a parte.
  final String sideText;
  const OcrResult(this.text, this.lines, this.detMs, this.recMs, this.rereads, {this.sideText = ''});
}

class OcrBox {
  final double cx, cy, th, w, h;
  late double y0, y1;
  OcrBox(this.cx, this.cy, this.th, this.w, this.h);
}

class _Row {
  double y0, y1;
  final List<OcrBox> items;
  _Row(this.y0, this.y1, this.items);
}

int _r32(double v) => math.max(32, (v / 32).round() * 32);

class PaddleOcr {
  final ModelRunner det, rec;
  final List<int> idx; // indici del vocabolario del modello ammessi (alfabeto latino)
  final List<String> ch;
  final OcrConfig cfg;

  PaddleOcr({
    required this.det,
    required this.rec,
    required this.idx,
    required this.ch,
    this.cfg = OcrConfig.precise,
  });

  /// Legge un'immagine. [onStatus] riceve messaggio e avanzamento 0..1.
  /// Se nella foto c'è un blocco di testo girato di 90° (uno scontrino del POS pinzato di traverso), lo
  /// ritaglia, lo raddrizza e lo legge a parte: il risultato è in [OcrResult.sideText].
  OcrResult read(RgbaImage src, {void Function(String msg, double p)? onStatus, bool lookSideways = true}) {
    onStatus?.call('Cerco le righe di testo…', 0.3);
    final sw = Stopwatch()..start();
    final boxes = _detect(src);
    final detMs = sw.elapsedMilliseconds;
    sw.reset();
    final tall = lookSideways ? sidewaysBoxes(boxes) : const <OcrBox>[];
    final main = tall.isEmpty ? boxes : boxes.where((b) => !tall.contains(b)).toList();
    final lines = _readBoxes(src, main, onStatus: onStatus);
    var side = '';
    if (tall.isNotEmpty) {
      onStatus?.call('Leggo lo scontrino girato…', 0.92);
      side = _readSideways(src, tall);
    }
    return OcrResult(lines.map((l) => l.text).join('\n'), lines, detMs, sw.elapsedMilliseconds, _rereads,
        sideText: side);
  }

  int _rereads = 0;

  List<OcrLine> _readBoxes(RgbaImage src, List<OcrBox> boxes, {void Function(String msg, double p)? onStatus}) {
    final rows = _rows(boxes);
    final lines = <OcrLine>[];
    var k = 0;
    _rereads = 0;
    for (final r in rows) {
      final parts = <({String t, double c})>[];
      for (final b in r.items) {
        var q = _recognize(src, b);
        if (cfg.rereadBelow > 0 && q.c < cfg.rereadBelow) {
          _rereads++;
          for (final alt in _variants(b)) {
            final a = _recognize(src, alt.box, flip: alt.flip);
            if (a.t.trim().isNotEmpty && a.c > q.c + 0.02) q = a;
          }
        }
        if (q.t.trim().isNotEmpty && q.c >= cfg.minConf) parts.add(q);
      }
      k++;
      if (onStatus != null && k % 4 == 0) {
        onStatus('Lettura del testo…', 0.3 + 0.6 * k / rows.length);
      }
      if (parts.isNotEmpty) {
        lines.add(
            OcrLine(parts.map((q) => q.t).join('  '), parts.fold<double>(0, (a, q) => a + q.c) / parts.length, r.y0));
      }
    }
    return lines;
  }

  /// Ritaglia la zona delle righe verticali, la gira nei due sensi e tiene la lettura migliore.
  String _readSideways(RgbaImage src, List<OcrBox> tall) {
    var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
    for (final b in tall) {
      x0 = math.min(x0, b.cx - b.w / 2);
      x1 = math.max(x1, b.cx + b.w / 2);
      y0 = math.min(y0, b.cy - b.h / 2);
      y1 = math.max(y1, b.cy + b.h / 2);
    }
    final m = 0.04 * math.max(x1 - x0, y1 - y0);
    final crop = cropRect(src, (x0 - m).floor(), (y0 - m).floor(), (x1 + m).ceil(), (y1 + m).ceil());
    var best = '';
    double bestScore = 0;
    for (final k in const [3, 1]) {
      final img = rotate90(crop, k);
      final lines = _readBoxes(img, _detect(img));
      final score = lines.fold<double>(0, (a, l) => a + l.text.length * l.conf);
      if (score > bestScore) {
        bestScore = score;
        best = lines.map((l) => l.text).join('\n');
      }
      // lettura già buona nel primo verso: l'altro verso non serve (risparmia tempo)
      if (bestScore > 250) break;
    }
    return best;
  }

  /// Ritagli alternativi per una riga incerta: un po' più alta (lettere tagliate sopra/sotto)
  /// e capovolta (scontrino fotografato al contrario).
  Iterable<({OcrBox box, bool flip})> _variants(OcrBox b) sync* {
    yield (box: OcrBox(b.cx, b.cy, b.th, b.w, b.h * 1.25), flip: false);
    yield (box: b, flip: true);
  }

  List<OcrBox> _detect(RgbaImage src) {
    final W = src.width, H = src.height;
    final s = math.min(1.0, cfg.detMax / math.max(W, H));
    final dw = _r32(W * s), dh = _r32(H * s);
    final img = resizeArea(src, dw, dh);
    final px = img.data, n = dw * dh, f = Float32List(3 * n);
    const mean = [0.485, 0.456, 0.406], std = [0.229, 0.224, 0.225];
    for (var i = 0; i < n; i++) {
      // ordine BGR come in PaddleOCR
      f[i] = (px[i * 4 + 2] / 255 - mean[0]) / std[0];
      f[n + i] = (px[i * 4 + 1] / 255 - mean[1]) / std[1];
      f[2 * n + i] = (px[i * 4] / 255 - mean[2]) / std[2];
    }
    final p = det(f, [1, 3, dh, dw]).data;
    // le coordinate tornano all'immagine originale dividendo per la scala usata in ciascun asse
    final sx = dw / W, sy = dh / H;
    return boxesFromProb(p, dw, dh, sx, sy, cfg);
  }

  List<_Row> _rows(List<OcrBox> boxes) {
    for (final b in boxes) {
      b.y0 = b.cy - b.h / 2;
      b.y1 = b.cy + b.h / 2;
    }
    final sorted = List.of(boxes)..sort((a, b) => a.cy.compareTo(b.cy));
    final out = <_Row>[];
    for (final b in sorted) {
      _Row? r;
      for (final x in out) {
        final ov = math.min(x.y1, b.y1) - math.max(x.y0, b.y0);
        if (ov > 0.5 * math.min(x.y1 - x.y0, b.h)) {
          r = x;
          break;
        }
      }
      if (r != null) {
        r.items.add(b);
        r.y0 = math.min(r.y0, b.y0);
        r.y1 = math.max(r.y1, b.y1);
      } else {
        out.add(_Row(b.y0, b.y1, [b]));
      }
    }
    out.sort((a, b) => a.y0.compareTo(b.y0));
    for (final r in out) {
      r.items.sort((a, b) => a.cx.compareTo(b.cx));
    }
    return out;
  }

  ({String t, double c}) _recognize(
    RgbaImage src,
    OcrBox b, {
    bool flip = false,
  }) {
    final bw = b.w + 0.6 * b.h, bh = b.h; // margine laterale: altrimenti si perde il primo/ultimo carattere
    if (bw < 4 || bh < 4) return (t: '', c: 0);
    var tw = (48 * bw / bh / 4).round() * 4;
    if (tw == 0) tw = 16;
    tw = math.max(16, math.min(2400, tw));
    final img = cropRotated(src, b.cx, b.cy, bw, bh, b.th, tw, 48, flip: flip);
    final px = img.data, n = tw * 48, f = Float32List(3 * n);
    for (var i = 0; i < n; i++) {
      f[i] = (px[i * 4 + 2] / 255 - 0.5) / 0.5;
      f[n + i] = (px[i * 4 + 1] / 255 - 0.5) / 0.5;
      f[2 * n + i] = (px[i * 4] / 255 - 0.5) / 0.5;
    }
    final o = rec(f, [1, 3, 48, tw]);
    return ctcDecode(o.data, o.shape[1], o.shape[2], idx, ch);
  }
}

/// Decodifica CTC limitata all'alfabeto ammesso (come la web app).
({String t, double c}) ctcDecode(
  Float32List d,
  int T,
  int K,
  List<int> idx,
  List<String> ch,
) {
  final txt = StringBuffer();
  var last = -1, nc = 0;
  double conf = 0;
  for (var t = 0; t < T; t++) {
    var best = -1;
    double bv = -1;
    final base = t * K;
    for (var j = 0; j < idx.length; j++) {
      final v = d[base + idx[j]];
      if (v > bv) {
        bv = v;
        best = j;
      }
    }
    if (best != last && best > 0) {
      txt.write(ch[best]);
      conf += bv;
      nc++;
    }
    last = best;
  }
  return (t: txt.toString(), c: nc > 0 ? conf / nc : 0.0);
}

/// Dalla mappa di probabilità del rilevatore ai rettangoli orientati delle righe di testo.
/// Port di detect() in paddle.js: soglia, dilatazione 2×2, componenti connesse, asse principale.
List<OcrBox> boxesFromProb(
  Float32List p,
  int dw,
  int dh,
  double sx,
  double sy,
  OcrConfig cfg,
) {
  final n = dw * dh;
  final bin = Uint8List(n);
  for (var i = 0; i < n; i++) {
    bin[i] = p[i] > cfg.detThresh ? 1 : 0;
  }
  final dil = Uint8List(n);
  for (var yy = 0; yy < dh; yy++) {
    for (var xx = 0; xx < dw; xx++) {
      final i = yy * dw + xx;
      dil[i] = bin[i] |
          (xx + 1 < dw ? bin[i + 1] : 0) |
          (yy + 1 < dh ? bin[i + dw] : 0) |
          (xx + 1 < dw && yy + 1 < dh ? bin[i + dw + 1] : 0);
    }
  }
  final seen = Uint8List(n), stack = Int32List(n), list = Int32List(n);
  final boxes = <OcrBox>[];
  for (var i0 = 0; i0 < n; i0++) {
    if (dil[i0] == 0 || seen[i0] != 0) continue;
    var sp = 0, cnt = 0;
    double sum = 0, sxx0 = 0, syy0 = 0;
    stack[sp++] = i0;
    seen[i0] = 1;
    while (sp > 0) {
      final i = stack[--sp], yy = i ~/ dw, xx = i - yy * dw;
      list[cnt++] = i;
      sum += p[i];
      sxx0 += xx;
      syy0 += yy;
      if (xx > 0 && dil[i - 1] != 0 && seen[i - 1] == 0) {
        seen[i - 1] = 1;
        stack[sp++] = i - 1;
      }
      if (xx + 1 < dw && dil[i + 1] != 0 && seen[i + 1] == 0) {
        seen[i + 1] = 1;
        stack[sp++] = i + 1;
      }
      if (yy > 0 && dil[i - dw] != 0 && seen[i - dw] == 0) {
        seen[i - dw] = 1;
        stack[sp++] = i - dw;
      }
      if (yy + 1 < dh && dil[i + dw] != 0 && seen[i + dw] == 0) {
        seen[i + dw] = 1;
        stack[sp++] = i + dw;
      }
    }
    if (cnt < 12 || sum / cnt < cfg.boxScore) continue;
    final mx = sxx0 / cnt, my = syy0 / cnt;
    double a = 0, b = 0, c = 0;
    for (var k = 0; k < cnt; k++) {
      final yy = list[k] ~/ dw, xx = list[k] - yy * dw, ux = xx - mx, uy = yy - my;
      a += ux * ux;
      b += uy * uy;
      c += ux * uy;
    }
    var th = 0.5 * math.atan2(2 * c, a - b);
    if (th.abs() > 0.35) {
      th = 0; // oltre ~20 gradi non è una riga storta: rettangolo dritto
    }
    final co = math.cos(th), si = math.sin(th);
    double u0 = 1e9, u1 = -1e9, v0 = 1e9, v1 = -1e9;
    for (var k = 0; k < cnt; k++) {
      final yy = list[k] ~/ dw, xx = list[k] - yy * dw, ux = xx - mx, uy = yy - my;
      final u = ux * co + uy * si, v = -ux * si + uy * co;
      if (u < u0) u0 = u;
      if (u > u1) u1 = u;
      if (v < v0) v0 = v;
      if (v > v1) v1 = v;
    }
    final bw = u1 - u0 + 1, bh = v1 - v0 + 1;
    if (math.min(bw, bh) < 3) continue;
    final d = bw * bh * cfg.unclip / (2 * (bw + bh));
    final cu = (u0 + u1) / 2, cv = (v0 + v1) / 2;
    // centro e lati in coordinate dell'immagine originale
    final cx = (mx + cu * co - cv * si) / sx, cy = (my + cu * si + cv * co) / sy;
    // con scale quasi uguali nei due assi, i lati si riportano con la scala media lungo la direzione della riga
    final ws = math.sqrt(math.pow(co / sx, 2) + math.pow(si / sy, 2));
    final hs = math.sqrt(math.pow(si / sx, 2) + math.pow(co / sy, 2));
    boxes.add(OcrBox(cx, cy, th, (bw + 2 * d) * ws, (bh + 2 * d) * hs));
  }
  return boxes;
}

/// Righe di testo girate di 90°: il rilevatore le vede come rettangoli alti e stretti.
/// Si considerano solo se sono parecchie (un blocco vero, non qualche segno sparso).
List<OcrBox> sidewaysBoxes(List<OcrBox> boxes) {
  final tall = boxes.where((b) => b.h > 2.2 * b.w && b.h > 40).toList();
  if (tall.length < 5) return const [];
  // solo quelle vicine tra loro: il blocco più numeroso
  tall.sort((a, b) => a.cx.compareTo(b.cx));
  final groups = <List<OcrBox>>[];
  for (final b in tall) {
    final g = groups.isEmpty ? null : groups.last;
    if (g != null && (b.cx - g.last.cx).abs() < 3 * math.max(b.w, g.last.w) + 20) {
      g.add(b);
    } else {
      groups.add([b]);
    }
  }
  groups.sort((a, b) => b.length.compareTo(a.length));
  return groups.first.length >= 5 ? groups.first : const [];
}
