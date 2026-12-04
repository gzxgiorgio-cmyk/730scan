// Collegamento minimo e diretto alla libreria nativa ONNX Runtime (API C), senza pacchetti esterni.
// Gli indici delle funzioni nella tabella OrtApi vengono dall'header onnxruntime_c_api.h:
// la tabella cresce solo in coda, quindi restano validi per tutte le versioni recenti.

import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'dart:convert';

const _apiVersion = 14; // tutte le funzioni usate qui esistono da questa versione in poi

// Posizioni nella tabella OrtApi.
const _iGetErrorMessage = 2;
const _iCreateEnv = 3;
const _iCreateSessionFromArray = 8;
const _iRun = 9;
const _iCreateSessionOptions = 10;
const _iSetSessionGraphOptimizationLevel = 23;
const _iSetIntraOpNumThreads = 24;
const _iSessionGetInputName = 36;
const _iSessionGetOutputName = 37;
const _iCreateTensorWithDataAsOrtValue = 49;
const _iGetTensorMutableData = 51;
const _iGetDimensionsCount = 61;
const _iGetDimensions = 62;
const _iGetTensorTypeAndShape = 65;
const _iCreateCpuMemoryInfo = 69;
const _iAllocatorFree = 76;
const _iGetAllocatorWithDefaultOptions = 78;
const _iReleaseStatus = 93;
const _iReleaseSession = 95;
const _iReleaseValue = 96;
const _iReleaseTensorTypeAndShapeInfo = 99;
const _iReleaseSessionOptions = 100;

typedef _GetApiBaseN = Pointer<Pointer<Void>> Function();
typedef _GetApiN = Pointer<Pointer<Void>> Function(Uint32);
typedef _GetApiD = Pointer<Pointer<Void>> Function(int);
typedef _ErrMsgN = Pointer<Uint8> Function(Pointer<Void>);
typedef _CreateEnvN = Pointer<Void> Function(
  Int32,
  Pointer<Uint8>,
  Pointer<Pointer<Void>>,
);
typedef _CreateEnvD = Pointer<Void> Function(
  int,
  Pointer<Uint8>,
  Pointer<Pointer<Void>>,
);
typedef _CreateSessFromArrN = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Uint8>,
  Size,
  Pointer<Void>,
  Pointer<Pointer<Void>>,
);
typedef _CreateSessFromArrD = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Uint8>,
  int,
  Pointer<Void>,
  Pointer<Pointer<Void>>,
);
typedef _RunN = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Pointer<Uint8>>,
  Pointer<Pointer<Void>>,
  Size,
  Pointer<Pointer<Uint8>>,
  Size,
  Pointer<Pointer<Void>>,
);
typedef _RunD = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Void>,
  Pointer<Pointer<Uint8>>,
  Pointer<Pointer<Void>>,
  int,
  Pointer<Pointer<Uint8>>,
  int,
  Pointer<Pointer<Void>>,
);
typedef _OutPtrN = Pointer<Void> Function(Pointer<Pointer<Void>>);
typedef _PtrIntN = Pointer<Void> Function(Pointer<Void>, Int32);
typedef _PtrIntD = Pointer<Void> Function(Pointer<Void>, int);
typedef _GetNameN = Pointer<Void> Function(
  Pointer<Void>,
  Size,
  Pointer<Void>,
  Pointer<Pointer<Uint8>>,
);
typedef _GetNameD = Pointer<Void> Function(
  Pointer<Void>,
  int,
  Pointer<Void>,
  Pointer<Pointer<Uint8>>,
);
typedef _CreateTensorN = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Void>,
  Size,
  Pointer<Int64>,
  Size,
  Int32,
  Pointer<Pointer<Void>>,
);
typedef _CreateTensorD = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Void>,
  int,
  Pointer<Int64>,
  int,
  int,
  Pointer<Pointer<Void>>,
);
typedef _PtrOutN = Pointer<Void> Function(
  Pointer<Void>,
  Pointer<Pointer<Void>>,
);
typedef _DimCountN = Pointer<Void> Function(Pointer<Void>, Pointer<Size>);
typedef _DimsN = Pointer<Void> Function(Pointer<Void>, Pointer<Int64>, Size);
typedef _DimsD = Pointer<Void> Function(Pointer<Void>, Pointer<Int64>, int);
typedef _CpuMemN = Pointer<Void> Function(Int32, Int32, Pointer<Pointer<Void>>);
typedef _CpuMemD = Pointer<Void> Function(int, int, Pointer<Pointer<Void>>);
typedef _FreeN = Pointer<Void> Function(Pointer<Void>, Pointer<Void>);
typedef _ReleaseN = Void Function(Pointer<Void>);
typedef _ReleaseD = void Function(Pointer<Void>);

class OrtException implements Exception {
  final String message;
  OrtException(this.message);
  @override
  String toString() => 'ONNX Runtime: $message';
}

/// Percorso della libreria: [override] se dato, altrimenti il nome standard per la piattaforma.
DynamicLibrary _openLib(String? override) {
  if (override != null) return DynamicLibrary.open(override);
  final env = Platform.environment['ORT_LIB'];
  if (env != null && env.isNotEmpty) return DynamicLibrary.open(env);
  if (Platform.isWindows) return DynamicLibrary.open('onnxruntime.dll');
  if (Platform.isMacOS) return DynamicLibrary.open('libonnxruntime.dylib');
  if (Platform.isLinux) {
    // accanto all'eseguibile (cartella lib/ del pacchetto Linux di Flutter) o nel sistema
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    for (final p in [
      '$exeDir/lib/libonnxruntime.so',
      '$exeDir/libonnxruntime.so',
    ]) {
      if (File(p).existsSync()) return DynamicLibrary.open(p);
    }
  }
  return DynamicLibrary.open('libonnxruntime.so');
}

class OrtRuntime {
  final Pointer<Pointer<Void>> _api;
  final Pointer<Void> env;
  late final Pointer<Void> _mem;
  late final Pointer<Void> _alloc;

  OrtRuntime._(this._api, this.env);

  static OrtRuntime? _instance;

  /// Inizializza (una volta per isolate).
  static OrtRuntime open({String? libraryPath}) {
    final cur = _instance;
    if (cur != null) return cur;
    final lib = _openLib(libraryPath);
    final base = lib.lookupFunction<_GetApiBaseN, _GetApiBaseN>(
      'OrtGetApiBase',
    )();
    final getApi = base[0].cast<NativeFunction<_GetApiN>>().asFunction<_GetApiD>();
    final api = getApi(_apiVersion);
    if (api == nullptr) {
      throw OrtException('versione della libreria troppo vecchia');
    }
    final envOut = _calloc<Pointer<Void>>();
    try {
      final createEnv = api[_iCreateEnv].cast<NativeFunction<_CreateEnvN>>().asFunction<_CreateEnvD>();
      final name = _cstr('730scan');
      final rt = OrtRuntime._(api, nullptr);
      rt._check(createEnv(3 /* ERROR */, name, envOut));
      _free(name);
      final r = OrtRuntime._(api, envOut.value);
      final memOut = _calloc<Pointer<Void>>();
      r._check(
        api[_iCreateCpuMemoryInfo].cast<NativeFunction<_CpuMemN>>().asFunction<_CpuMemD>()(1, 0, memOut),
      );
      r._mem = memOut.value;
      r._check(
        api[_iGetAllocatorWithDefaultOptions].cast<NativeFunction<_OutPtrN>>().asFunction<_OutPtrN>()(memOut),
      );
      r._alloc = memOut.value;
      _free(memOut);
      return _instance = r;
    } finally {
      _free(envOut);
    }
  }

  void _check(Pointer<Void> status) {
    if (status == nullptr) return;
    final msg = _api[_iGetErrorMessage].cast<NativeFunction<_ErrMsgN>>().asFunction<_ErrMsgN>()(status).let(_dstr);
    _api[_iReleaseStatus].cast<NativeFunction<_ReleaseN>>().asFunction<_ReleaseD>()(status);
    throw OrtException(msg);
  }

  void _release(int idx, Pointer<Void> p) {
    if (p == nullptr) return;
    _api[idx].cast<NativeFunction<_ReleaseN>>().asFunction<_ReleaseD>()(p);
  }

  OrtModel load(Uint8List model, {int threads = 0}) {
    final opts = _calloc<Pointer<Void>>();
    final sess = _calloc<Pointer<Void>>();
    final buf = _malloc<Uint8>(model.length);
    try {
      _check(
        _api[_iCreateSessionOptions].cast<NativeFunction<_OutPtrN>>().asFunction<_OutPtrN>()(opts),
      );
      final setLvl = _api[_iSetSessionGraphOptimizationLevel].cast<NativeFunction<_PtrIntN>>().asFunction<_PtrIntD>();
      _check(setLvl(opts.value, 99 /* ORT_ENABLE_ALL */));
      if (threads > 0) {
        final setThr = _api[_iSetIntraOpNumThreads].cast<NativeFunction<_PtrIntN>>().asFunction<_PtrIntD>();
        _check(setThr(opts.value, threads));
      }
      buf.asTypedList(model.length).setAll(0, model);
      final create =
          _api[_iCreateSessionFromArray].cast<NativeFunction<_CreateSessFromArrN>>().asFunction<_CreateSessFromArrD>();
      _check(create(env, buf, model.length, opts.value, sess));
      final m = OrtModel._(this, sess.value);
      m._inName = _name(_iSessionGetInputName, sess.value);
      m._outName = _name(_iSessionGetOutputName, sess.value);
      return m;
    } finally {
      _release(_iReleaseSessionOptions, opts.value);
      _free(opts);
      _free(sess);
      _free(buf);
    }
  }

  String _name(int idx, Pointer<Void> session) {
    final out = _calloc<Pointer<Uint8>>();
    try {
      _check(
        _api[idx].cast<NativeFunction<_GetNameN>>().asFunction<_GetNameD>()(
          session,
          0,
          _alloc,
          out,
        ),
      );
      final s = out.value.let(_dstr);
      // OrtAllocator: { uint32_t version; void* Alloc; void* Free; ... } → Free è il secondo puntatore a funzione
      _check(
        _api[_iAllocatorFree].cast<NativeFunction<_FreeN>>().asFunction<_FreeN>()(_alloc, out.value.cast()),
      );
      return s;
    } finally {
      _free(out);
    }
  }
}

/// Un modello caricato. [run] accetta un tensore float32 e restituisce l'uscita float32 con la sua forma.
class OrtModel {
  final OrtRuntime _rt;
  Pointer<Void> _session;
  late final String _inName, _outName;
  OrtModel._(this._rt, this._session);

  ({Float32List data, List<int> shape}) run(
    Float32List input,
    List<int> shape,
  ) {
    final api = _rt._api;
    final dataPtr = _malloc<Float>(input.length);
    final shapePtr = _malloc<Int64>(shape.length);
    final inVal = _calloc<Pointer<Void>>();
    final outVal = _calloc<Pointer<Void>>();
    final inNames = _calloc<Pointer<Uint8>>();
    final outNames = _calloc<Pointer<Uint8>>();
    final inName = _cstr(_inName), outName = _cstr(_outName);
    final info = _calloc<Pointer<Void>>();
    final cnt = _calloc<Size>();
    final raw = _calloc<Pointer<Void>>();
    try {
      dataPtr.asTypedList(input.length).setAll(0, input);
      for (var i = 0; i < shape.length; i++) {
        shapePtr[i] = shape[i];
      }
      final mk =
          api[_iCreateTensorWithDataAsOrtValue].cast<NativeFunction<_CreateTensorN>>().asFunction<_CreateTensorD>();
      _rt._check(
        mk(
          _rt._mem,
          dataPtr.cast(),
          input.length * 4,
          shapePtr,
          shape.length,
          1 /* FLOAT */,
          inVal,
        ),
      );
      inNames[0] = inName;
      outNames[0] = outName;
      final run = api[_iRun].cast<NativeFunction<_RunN>>().asFunction<_RunD>();
      _rt._check(
        run(_session, nullptr, inNames, inVal, 1, outNames, 1, outVal),
      );
      _rt._check(
        api[_iGetTensorTypeAndShape].cast<NativeFunction<_PtrOutN>>().asFunction<_PtrOutN>()(outVal.value, info),
      );
      _rt._check(
        api[_iGetDimensionsCount].cast<NativeFunction<_DimCountN>>().asFunction<_DimCountN>()(info.value, cnt),
      );
      final nd = cnt.value;
      final dims = _calloc<Int64>(nd);
      final List<int> outShape;
      try {
        _rt._check(
          api[_iGetDimensions].cast<NativeFunction<_DimsN>>().asFunction<_DimsD>()(info.value, dims, nd),
        );
        outShape = [for (var i = 0; i < nd; i++) dims[i]];
      } finally {
        _free(dims);
      }
      _rt._check(
        api[_iGetTensorMutableData].cast<NativeFunction<_PtrOutN>>().asFunction<_PtrOutN>()(outVal.value, raw),
      );
      final n = outShape.fold<int>(1, (a, b) => a * b);
      final data = Float32List.fromList(raw.value.cast<Float>().asTypedList(n));
      return (data: data, shape: outShape);
    } finally {
      _rt._release(_iReleaseTensorTypeAndShapeInfo, info.value);
      _rt._release(_iReleaseValue, outVal.value);
      _rt._release(_iReleaseValue, inVal.value);
      for (final p in [inName, outName]) {
        _free(p);
      }
      _free(dataPtr);
      _free(shapePtr);
      _free(inVal);
      _free(outVal);
      _free(inNames);
      _free(outNames);
      _free(info);
      _free(cnt);
      _free(raw);
    }
  }

  void dispose() {
    _rt._release(_iReleaseSession, _session);
    _session = nullptr;
  }
}

// ---------------------------------------------------------------- memoria nativa senza pacchetti esterni

typedef _MallocN = Pointer<Void> Function(Size);
typedef _MallocD = Pointer<Void> Function(int);
typedef _FreeCN = Void Function(Pointer<Void>);
typedef _FreeCD = void Function(Pointer<Void>);

final DynamicLibrary _crt = Platform.isWindows ? DynamicLibrary.open('ole32.dll') : DynamicLibrary.process();
final _MallocD _cMalloc = _crt.lookupFunction<_MallocN, _MallocD>(Platform.isWindows ? 'CoTaskMemAlloc' : 'malloc');
final _FreeCD _cFree = _crt.lookupFunction<_FreeCN, _FreeCD>(Platform.isWindows ? 'CoTaskMemFree' : 'free');

Pointer<T> _malloc<T extends NativeType>([int count = 1]) {
  final p = _cMalloc(_sizeOf<T>() * count);
  if (p == nullptr) throw OrtException('memoria esaurita');
  return p.cast<T>();
}

Pointer<T> _calloc<T extends NativeType>([int count = 1]) {
  final bytes = _sizeOf<T>() * count;
  final p = _malloc<Uint8>(bytes);
  p.asTypedList(bytes).fillRange(0, bytes, 0);
  return p.cast<T>();
}

void _free(Pointer p) {
  if (p != nullptr) _cFree(p.cast());
}

int _sizeOf<T extends NativeType>() {
  if (T == Uint8) return 1;
  if (T == Float) return 4;
  if (T == Int64 || T == Size) return 8;
  return sizeOf<Pointer>(); // puntatori
}

Pointer<Uint8> _cstr(String s) {
  final b = utf8.encode(s);
  final p = _malloc<Uint8>(b.length + 1);
  p.asTypedList(b.length + 1)
    ..setAll(0, b)
    ..[b.length] = 0;
  return p;
}

String _dstr(Pointer<Uint8> p) {
  var n = 0;
  while (p[n] != 0) {
    n++;
  }
  return utf8.decode(p.asTypedList(n));
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
