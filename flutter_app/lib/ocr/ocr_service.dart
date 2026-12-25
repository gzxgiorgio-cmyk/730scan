import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;

import '../core/ocr/ocr_repair.dart';
import '../core/ocr/ort_ffi.dart';
import '../core/ocr/paddle_ocr.dart';
import '../core/ocr/raster.dart';

/// Esito della lettura di una foto.
class OcrOutput {
  final String text; // testo già corretto (repairOcrText), pronto per il riconoscimento dei campi
  final String rawText; // testo così come l'ha letto il modello
  final int lines;
  final int ms;
  final int rotation; // quarti di giro applicati per raddrizzare la foto
  final String sideText; // testo girato di traverso nella foto (scontrino POS pinzato), già corretto
  const OcrOutput(this.text, this.rawText, this.lines, this.ms, this.rotation, {this.sideText = ''});
}

/// Lettura OCR in un isolate separato, così l'interfaccia resta fluida.
/// I modelli si caricano una volta sola, alla prima lettura.
class OcrService {
  OcrService._();
  static final OcrService instance = OcrService._();

  SendPort? _worker;
  Future<void>? _starting;
  Future<void>? _handLoading;

  /// Modello per la scrittura a mano (PaddleOCR v5 per le lingue latine): si carica solo la prima volta che serve.
  Future<void> _loadHand() => _handLoading ??= () async {
        await warmUp();
        final rec = (await rootBundle.load('assets/models/rec_hand.onnx')).buffer.asUint8List();
        final chars = await rootBundle.loadString('assets/models/chars_hand.json');
        final reply = ReceivePort();
        _worker!.send([
          'hand',
          reply.sendPort,
          TransferableTypedData.fromList([rec]),
          chars
        ]);
        final r = await reply.first;
        if (r is String) throw OrtException(r);
      }()
          .catchError((Object e) {
        _handLoading = null;
        throw e;
      });

  Future<void> _start() async {
    final det = (await rootBundle.load('assets/models/det.onnx')).buffer.asUint8List();
    final rec = (await rootBundle.load('assets/models/rec.onnx')).buffer.asUint8List();
    final chars = await rootBundle.loadString('assets/models/chars.json');
    final ready = ReceivePort();
    await Isolate.spawn(_workerMain, [
      ready.sendPort,
      TransferableTypedData.fromList([det]),
      TransferableTypedData.fromList([rec]),
      chars,
    ]);
    final first = await ready.first;
    if (first is String) throw OrtException(first);
    _worker = first as SendPort;
  }

  /// Prepara il motore in anticipo (ad esempio all'apertura dell'app).
  Future<void> warmUp() => _starting ??= _start().catchError((Object e) {
        _starting = null;
        throw e;
      });

  /// Legge una foto (byte JPEG/PNG). [onStatus] riceve messaggio e avanzamento 0..1.
  /// Con [hand] usa il modello per la scrittura a mano.
  Future<OcrOutput> read(Uint8List encoded, {void Function(String msg, double p)? onStatus, bool hand = false}) async {
    onStatus?.call('Preparo la foto…', 0.05);
    final img = await decodeImage(encoded);
    return readImage(img, onStatus: onStatus, hand: hand);
  }

  /// Legge un'immagine già decodificata (ad esempio una pagina di PDF).
  Future<OcrOutput> readImage(RgbaImage img, {void Function(String msg, double p)? onStatus, bool hand = false}) async {
    onStatus?.call(hand ? 'Carico la lettura della scrittura a mano…' : 'Carico il motore di lettura…', 0.15);
    await warmUp();
    if (hand) await _loadHand();
    final reply = ReceivePort();
    _worker!.send([
      reply.sendPort,
      hand,
      img.width,
      img.height,
      TransferableTypedData.fromList([img.data])
    ]);
    final done = Completer<OcrOutput>();
    reply.listen((m) {
      final msg = m as List;
      switch (msg[0]) {
        case 'status':
          onStatus?.call(msg[1] as String, msg[2] as double);
        case 'done':
          done.complete(OcrOutput(
              repairOcrText(msg[1] as String), msg[1] as String, msg[2] as int, msg[3] as int, msg[4] as int,
              sideText: repairOcrText(msg[5] as String)));
          reply.close();
        case 'error':
          done.completeError(OrtException(msg[1] as String));
          reply.close();
      }
    });
    return done.future;
  }
}

/// Decodifica con il decoder nativo di Flutter (che applica l'orientamento EXIF della fotocamera)
/// e riduce le foto molto grandi: oltre 3200 pixel di lato non si guadagna precisione.
Future<RgbaImage> decodeImage(Uint8List bytes, {int maxSide = 3200}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final desc = await ui.ImageDescriptor.encoded(buffer);
  var w = desc.width, h = desc.height;
  if (w > maxSide || h > maxSide) {
    final s = maxSide / (w > h ? w : h);
    w = (w * s).round();
    h = (h * s).round();
  }
  final codec = await desc.instantiateCodec(targetWidth: w, targetHeight: h);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final out = RgbaImage(image.width, image.height, data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  image.dispose();
  codec.dispose();
  desc.dispose();
  buffer.dispose();
  return out;
}

void _workerMain(List<Object?> args) {
  final ready = args[0] as SendPort;
  final PaddleOcr ocr;
  PaddleOcr? handOcr;
  late final OrtRuntime rt;
  try {
    rt = OrtRuntime.open();
    final detSession = rt.load((args[1] as TransferableTypedData).materialize().asUint8List());
    final rec = rt.load((args[2] as TransferableTypedData).materialize().asUint8List());
    final dict = jsonDecode(args[3] as String) as Map<String, Object?>;
    ocr = PaddleOcr(
      det: detSession.run,
      rec: rec.run,
      idx: (dict['idx'] as List).cast<int>(),
      ch: (dict['ch'] as List).cast<String>(),
    );
  } catch (e) {
    ready.send('Il motore di lettura non si avvia: $e');
    return;
  }
  final port = ReceivePort();
  ready.send(port.sendPort);
  port.listen((m) {
    final msg = m as List;
    if (msg[0] == 'hand') {
      final r = msg[1] as SendPort;
      try {
        final rec = rt.load((msg[2] as TransferableTypedData).materialize().asUint8List());
        final dict = jsonDecode(msg[3] as String) as Map<String, Object?>;
        handOcr ??= PaddleOcr(
          det: ocr.det,
          rec: rec.run,
          idx: (dict['idx'] as List).cast<int>(),
          ch: (dict['ch'] as List).cast<String>(),
        );
        r.send(true);
      } catch (e) {
        r.send('Il modello per la scrittura a mano non si avvia: $e');
      }
      return;
    }
    final reply = msg[0] as SendPort;
    try {
      final sw = Stopwatch()..start();
      final reader = msg[1] == true ? (handOcr ?? ocr) : ocr;
      final img =
          RgbaImage(msg[2] as int, msg[3] as int, (msg[4] as TransferableTypedData).materialize().asUint8List());
      var best = reader.read(img, onStatus: (s, p) => reply.send(['status', s, p]));
      var rot = 0;
      // poche righe lette: la foto è probabilmente girata di lato, si provano le altre orientazioni
      if (best.lines.length < 4) {
        for (final k in const [1, 3, 2]) {
          reply.send(['status', 'Provo a girare la foto…', 0.9]);
          final r = reader.read(rotate90(img, k));
          if (_score(r) > _score(best) * 1.3) {
            best = r;
            rot = k;
          }
          if (best.lines.length >= 8) break;
        }
      }
      reply.send(['done', best.text, best.lines.length, sw.elapsedMilliseconds, rot, best.sideText]);
    } catch (e) {
      reply.send(['error', '$e']);
    }
  });
}

double _score(OcrResult r) => r.lines.fold<double>(0, (a, l) => a + l.text.length * l.conf);
