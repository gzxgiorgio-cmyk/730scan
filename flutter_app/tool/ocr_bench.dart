// Prova di lettura su immagini grezze RGBA (file: 4 byte larghezza, 4 byte altezza, poi i pixel).
// Uso: dart run tool/ocr_bench.dart <casi.json> <uscita.json> <cartella modelli> [config...]
// config: web | precise | det=<lato>,reread=<soglia>
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../lib/core/ocr/ort_ffi.dart';
import '../lib/core/ocr/paddle_ocr.dart';
import '../lib/core/ocr/raster.dart';

OcrConfig parseCfg(String s) {
  if (s == 'web') return OcrConfig.web;
  if (s == 'precise') return OcrConfig.precise;
  var det = 1600;
  double rr = 0;
  for (final kv in s.split(',')) {
    final p = kv.split('=');
    if (p[0] == 'det') det = int.parse(p[1]);
    if (p[0] == 'reread') rr = double.parse(p[1]);
  }
  return OcrConfig(detMax: det, rereadBelow: rr);
}

void main(List<String> args) {
  final cases = jsonDecode(File(args[0]).readAsStringSync()) as List;
  final models = args[2];
  final cfgs = args.length > 3 ? args.sublist(3) : ['web', 'precise'];
  final rt = OrtRuntime.open();
  final threads = Platform.numberOfProcessors;
  final det = rt.load(File('$models/det.onnx').readAsBytesSync(), threads: threads);
  final rec = rt.load(File('$models/rec.onnx').readAsBytesSync(), threads: threads);
  final dict = jsonDecode(File('$models/chars.json').readAsStringSync());
  final out = <Map<String, Object?>>[];
  for (final c in cases) {
    final bytes = File(c['file'] as String).readAsBytesSync();
    final bd = ByteData.sublistView(bytes);
    final w = bd.getUint32(0, Endian.little), h = bd.getUint32(4, Endian.little);
    final img = RgbaImage(w, h, Uint8List.sublistView(bytes, 8));
    final res = <String, Object?>{};
    for (final name in cfgs) {
      final ocr = PaddleOcr(
          det: det.run,
          rec: rec.run,
          idx: (dict['idx'] as List).cast<int>(),
          ch: (dict['ch'] as List).cast<String>(),
          cfg: parseCfg(name));
      final sw = Stopwatch()..start();
      final r = ocr.read(img);
      res[name] = {
        'text': r.text,
        'ms': sw.elapsedMilliseconds,
        'detMs': r.detMs,
        'recMs': r.recMs,
        'rereads': r.rereads,
        'side': r.sideText
      };
    }
    out.add({'file': c['file'], 'res': res});
    stderr.write('.');
  }
  File(args[1]).writeAsStringSync(jsonEncode(out));
}
