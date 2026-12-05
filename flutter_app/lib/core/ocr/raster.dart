import 'dart:math' as math;
import 'dart:typed_data';

/// Immagine RGBA 8 bit in memoria (stessa disposizione di ImageData nel browser).
class RgbaImage {
  final int width, height;
  final Uint8List data; // width*height*4
  RgbaImage(this.width, this.height, this.data) : assert(data.length == width * height * 4);

  factory RgbaImage.white(int w, int h) => RgbaImage(w, h, Uint8List(w * h * 4)..fillRange(0, w * h * 4, 255));

  /// Componente [c] (0=R,1=G,2=B) del pixel; fuori dall'immagine è bianco, come il fondo del canvas.
  int at(int x, int y, int c) {
    if (x < 0 || y < 0 || x >= width || y >= height) return 255;
    return data[(y * width + x) * 4 + c];
  }
}

/// Ridimensiona su un fondo bianco. Per ridurre usa la media dell'area coperta da ogni pixel
/// (più fedele della bilineare quando la foto è molto più grande del formato del modello).
RgbaImage resizeArea(RgbaImage src, int dw, int dh) {
  final out = Uint8List(dw * dh * 4);
  final sx = src.width / dw, sy = src.height / dh;
  if (sx <= 1 && sy <= 1) {
    for (var y = 0; y < dh; y++) {
      for (var x = 0; x < dw; x++) {
        final o = (y * dw + x) * 4;
        _bilinear(src, (x + 0.5) * sx - 0.5, (y + 0.5) * sy - 0.5, out, o);
      }
    }
    return RgbaImage(dw, dh, out);
  }
  final w = src.width, d = src.data;
  for (var y = 0; y < dh; y++) {
    final y0 = y * sy, y1 = math.min((y + 1) * sy, src.height.toDouble());
    final iy0 = y0.floor(), iy1 = math.min(y1.ceil(), src.height);
    for (var x = 0; x < dw; x++) {
      final x0 = x * sx, x1 = math.min((x + 1) * sx, w.toDouble());
      final ix0 = x0.floor(), ix1 = math.min(x1.ceil(), w);
      double r = 0, g = 0, b = 0, tot = 0;
      for (var yy = iy0; yy < iy1; yy++) {
        final wy = math.min(yy + 1.0, y1) - math.max(yy.toDouble(), y0);
        if (wy <= 0) continue;
        var p = (yy * w + ix0) * 4;
        for (var xx = ix0; xx < ix1; xx++, p += 4) {
          final wx = math.min(xx + 1.0, x1) - math.max(xx.toDouble(), x0);
          if (wx <= 0) continue;
          final k = wx * wy;
          r += d[p] * k;
          g += d[p + 1] * k;
          b += d[p + 2] * k;
          tot += k;
        }
      }
      final o = (y * dw + x) * 4;
      out[o] = (r / tot).round();
      out[o + 1] = (g / tot).round();
      out[o + 2] = (b / tot).round();
      out[o + 3] = 255;
    }
  }
  return RgbaImage(dw, dh, out);
}

void _bilinear(RgbaImage s, double fx, double fy, Uint8List out, int o) {
  final x0 = fx.floor(), y0 = fy.floor();
  final ax = fx - x0, ay = fy - y0;
  for (var c = 0; c < 3; c++) {
    final v = (s.at(x0, y0, c) * (1 - ax) + s.at(x0 + 1, y0, c) * ax) * (1 - ay) +
        (s.at(x0, y0 + 1, c) * (1 - ax) + s.at(x0 + 1, y0 + 1, c) * ax) * ay;
    out[o + c] = v.round();
  }
  out[o + 3] = 255;
}

/// Ritaglia un rettangolo ruotato (centro cx,cy, lati bw×bh, angolo th) e lo porta a tw×th2 pixel.
/// È la stessa trasformazione del canvas nella web app (scale → translate → rotate(-th) → translate).
/// [flip] lo ruota di 180° (righe lette capovolte). Quando si riduce molto, media più campioni per pixel.
RgbaImage cropRotated(
  RgbaImage src,
  double cx,
  double cy,
  double bw,
  double bh,
  double th,
  int tw,
  int th2, {
  bool flip = false,
}) {
  final out = Uint8List(tw * th2 * 4);
  final co = math.cos(th), si = math.sin(th);
  final scale = math.max(bw / tw, bh / th2);
  final n = scale > 1.5 ? math.min(4, scale.ceil()) : 1; // campioni per lato
  final tmp = Uint8List(4);
  for (var y = 0; y < th2; y++) {
    for (var x = 0; x < tw; x++) {
      double r = 0, g = 0, b = 0;
      for (var j = 0; j < n; j++) {
        for (var i = 0; i < n; i++) {
          var px = x + (i + 0.5) / n, py = y + (j + 0.5) / n;
          if (flip) {
            px = tw - px;
            py = th2 - py;
          }
          final u = px * bw / tw - bw / 2, v = py * bh / th2 - bh / 2;
          final sx = u * co - v * si + cx, sy = u * si + v * co + cy;
          _bilinear(src, sx - 0.5, sy - 0.5, tmp, 0);
          r += tmp[0];
          g += tmp[1];
          b += tmp[2];
        }
      }
      final o = (y * tw + x) * 4, k = n * n;
      out[o] = (r / k).round();
      out[o + 1] = (g / k).round();
      out[o + 2] = (b / k).round();
      out[o + 3] = 255;
    }
  }
  return RgbaImage(tw, th2, out);
}

/// Ruota di 90° in senso orario (k=1), 180° (k=2) o antiorario (k=3).
RgbaImage rotate90(RgbaImage s, int k) {
  k %= 4;
  if (k == 0) return s;
  final w = s.width, h = s.height;
  final nw = k == 2 ? w : h, nh = k == 2 ? h : w;
  final out = Uint8List(nw * nh * 4);
  final aligned = s.data.offsetInBytes % 4 == 0 ? s.data : Uint8List.fromList(s.data);
  final src = Uint32List.view(aligned.buffer, aligned.offsetInBytes, w * h);
  final dst = Uint32List.view(out.buffer, 0, nw * nh);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final int nx, ny;
      if (k == 1) {
        nx = h - 1 - y;
        ny = x;
      } else if (k == 2) {
        nx = w - 1 - x;
        ny = h - 1 - y;
      } else {
        nx = y;
        ny = w - 1 - x;
      }
      dst[ny * nw + nx] = src[y * w + x];
    }
  }
  return RgbaImage(nw, nh, out);
}

/// Ritaglio rettangolare (i bordi oltre l'immagine diventano bianchi).
RgbaImage cropRect(RgbaImage s, int x0, int y0, int x1, int y1) {
  final w = math.max(1, x1 - x0), h = math.max(1, y1 - y0);
  final out = RgbaImage.white(w, h);
  for (var y = 0; y < h; y++) {
    final sy = y0 + y;
    if (sy < 0 || sy >= s.height) continue;
    for (var x = 0; x < w; x++) {
      final sx = x0 + x;
      if (sx < 0 || sx >= s.width) continue;
      final si = (sy * s.width + sx) * 4, di = (y * w + x) * 4;
      out.data[di] = s.data[si];
      out.data[di + 1] = s.data[si + 1];
      out.data[di + 2] = s.data[si + 2];
    }
  }
  return out;
}
