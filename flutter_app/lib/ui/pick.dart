import 'dart:io';

import 'package:file_picker/file_picker.dart';

/// Sceglie uno o più file. Su Android (e iOS) il filtro per estensione passa dai tipi MIME, che per CSV,
/// JSON e simili cambiano da telefono a telefono: i file restano grigi e non si possono toccare. Lì si
/// mostrano tutti i file e il controllo del tipo lo fa l'app; sul PC si usa il filtro normale.
Future<List<PlatformFile>> pickAny(List<String> exts, {bool multiple = false}) async {
  final mobile = Platform.isAndroid || Platform.isIOS;
  if (multiple) {
    return mobile ? FilePicker.pickFiles() : FilePicker.pickFiles(type: FileType.custom, allowedExtensions: exts);
  }
  final f =
      mobile ? await FilePicker.pickFile() : await FilePicker.pickFile(type: FileType.custom, allowedExtensions: exts);
  return f == null ? const [] : [f];
}

/// Vero se il nome del file ha una delle estensioni indicate (senza punto, minuscole).
bool hasExt(PlatformFile f, List<String> exts) {
  final n = f.name.toLowerCase();
  return exts.any((e) => n.endsWith('.$e'));
}
