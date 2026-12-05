#!/usr/bin/env bash
# Prepara le cartelle di piattaforma (android, linux, windows) e il motore ONNX Runtime per l'OCR.
# Si lancia una volta dalla cartella flutter_app (anche su Windows, da Git Bash). Lo usa anche la
# compilazione automatica su GitHub (.github/workflows/flutter_app.yml).
set -euo pipefail

ORT_VERSION=1.22.0
cd "$(dirname "$0")/.."

# 1) cartelle di piattaforma generate da Flutter (non tocca lib/ né i file già presenti)
if [ ! -d android ] || [ ! -d linux ] || [ ! -d windows ]; then
  flutter create --project-name scan730 --org it.scan730 --platforms=android,linux,windows .
  rm -f test/widget_test.dart # esempio del modello di progetto, non serve
fi

# 2) Android: ONNX Runtime arriva come dipendenza Maven (libonnxruntime.so dentro l'APK)
GRADLE=android/app/build.gradle.kts
[ -f "$GRADLE" ] || GRADLE=android/app/build.gradle
if ! grep -q onnxruntime-android "$GRADLE"; then
  if [[ "$GRADLE" == *.kts ]]; then
    printf '\ndependencies {\n    implementation("com.microsoft.onnxruntime:onnxruntime-android:%s")\n}\n' "$ORT_VERSION" >> "$GRADLE"
  else
    printf "\ndependencies {\n    implementation 'com.microsoft.onnxruntime:onnxruntime-android:%s'\n}\n" "$ORT_VERSION" >> "$GRADLE"
  fi
fi
# Il controllo "lintVital" dei plugin in compilazione release va in errore con alcune combinazioni di versioni
# (errore interno di lint su image_picker_android): non cambia l'APK, quindi lo si salta.
ROOT_GRADLE=android/build.gradle.kts
[ -f "$ROOT_GRADLE" ] || ROOT_GRADLE=android/build.gradle
if ! grep -q lintVital "$ROOT_GRADLE"; then
  cat >> "$ROOT_GRADLE" <<'EOF'

subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
}
EOF
fi
# Firma dell'APK con una chiave fissa (android/app/upload.p12, messa dalla compilazione su GitHub dal segreto
# ANDROID_KEYSTORE): così ogni nuova versione si installa sopra la precedente senza perdere i dati.
# Senza il file si firma con la chiave di debug, come prima.
if ! grep -q '"upload"' "$GRADLE" && [[ "$GRADLE" == *.kts ]]; then
  "$(command -v python || command -v python3)" - "$GRADLE" <<'PYEOF'
import sys
p = sys.argv[1]; s = open(p).read()
cfg = """    signingConfigs {
        create("upload") {
            storeFile = file("upload.p12")
            storePassword = "scan730-firma"
            keyAlias = "scan730"
            keyPassword = "scan730-firma"
            storeType = "pkcs12"
        }
    }

    buildTypes {"""
assert s.count("    buildTypes {") == 1 and s.count('signingConfig = signingConfigs.getByName("debug")') == 1
s = s.replace("    buildTypes {", cfg, 1)
s = s.replace('signingConfig = signingConfigs.getByName("debug")',
              'signingConfig = signingConfigs.getByName(if (file("upload.p12").exists()) "upload" else "debug")', 1)
open(p, 'w').write(s)
PYEOF
fi
# Icona dell'app (disegno in assets/icon/icon.svg): Android con icona adattiva, Windows .ico
cp -R assets/icon/android/. android/app/src/main/res/
cp assets/icon/windows/app_icon.ico windows/runner/resources/app_icon.ico
sed -i.bak 's/android:label="scan730"/android:label="730 Scan"/' android/app/src/main/AndroidManifest.xml && rm -f android/app/src/main/AndroidManifest.xml.bak

# 3) Linux e Windows: la libreria nativa scaricata dalle release ufficiali e copiata accanto al programma
mkdir -p third_party/onnxruntime
# La libreria arriva dal pacchetto ufficiale ONNX Runtime per Python (PyPI), che contiene la stessa libreria
# nativa con l'API C usata dall'app. Si scarica il pacchetto della piattaforma e se ne estrae solo la libreria.
PY=$(command -v python || command -v python3)
ort_lib() { # $1 = piattaforma del pacchetto, $2 = file dentro il pacchetto, $3 = destinazione
  local tmp; tmp=$(mktemp -d)
  "$PY" -m pip download --quiet "onnxruntime==${ORT_VERSION}" --no-deps --only-binary=:all: \
    --platform "$1" --python-version 3.12 -d "$tmp"
  "$PY" - "$tmp" "$2" "$3" <<'PYEOF'
import glob, sys, zipfile
whl = glob.glob(sys.argv[1] + '/*.whl')[0]
with zipfile.ZipFile(whl) as z, open(sys.argv[3], 'wb') as out:
    out.write(z.read(sys.argv[2]))
PYEOF
}
if [ ! -f third_party/onnxruntime/linux/libonnxruntime.so ]; then
  mkdir -p third_party/onnxruntime/linux
  ort_lib manylinux_2_27_x86_64 "onnxruntime/capi/libonnxruntime.so.${ORT_VERSION}" third_party/onnxruntime/linux/libonnxruntime.so
fi
if [ ! -f third_party/onnxruntime/windows/onnxruntime.dll ]; then
  mkdir -p third_party/onnxruntime/windows
  ort_lib win_amd64 onnxruntime/capi/onnxruntime.dll third_party/onnxruntime/windows/onnxruntime.dll
fi

if ! grep -q onnxruntime linux/CMakeLists.txt; then
  cat >> linux/CMakeLists.txt <<'EOF'

# Motore OCR (ONNX Runtime), caricato dall'app con dart:ffi
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/onnxruntime/linux/libonnxruntime.so"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
EOF
fi
if ! grep -q onnxruntime windows/CMakeLists.txt; then
  cat >> windows/CMakeLists.txt <<'EOF'

# Motore OCR (ONNX Runtime), caricato dall'app con dart:ffi. Sta accanto al .exe, così ha la
# precedenza sulla vecchia onnxruntime.dll di sistema di Windows.
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/onnxruntime/windows/onnxruntime.dll"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
EOF
fi
# 4) PDFium per leggere i PDF (immagine della pagina e testo), dalle compilazioni di bblanchon/pdfium-binaries
PDFIUM_TAG=chromium/8193
pdfium_get() { # $1 = pacchetto, $2 = file dentro il pacchetto, $3 = destinazione
  [ -f "$3" ] && return 0
  local tmp; tmp=$(mktemp -d)
  curl -fsSL -o "$tmp/p.tgz" "https://github.com/bblanchon/pdfium-binaries/releases/download/${PDFIUM_TAG}/$1.tgz"
  tar -xzf "$tmp/p.tgz" -C "$tmp" "$2"
  mkdir -p "$(dirname "$3")"
  cp "$tmp/$2" "$3"
}
pdfium_get pdfium-android-arm64 lib/libpdfium.so android/app/src/main/jniLibs/arm64-v8a/libpdfium.so
pdfium_get pdfium-android-arm lib/libpdfium.so android/app/src/main/jniLibs/armeabi-v7a/libpdfium.so
pdfium_get pdfium-android-x64 lib/libpdfium.so android/app/src/main/jniLibs/x86_64/libpdfium.so
pdfium_get pdfium-linux-x64 lib/libpdfium.so third_party/pdfium/linux/libpdfium.so
pdfium_get pdfium-win-x64 bin/pdfium.dll third_party/pdfium/windows/pdfium.dll
if ! grep -q pdfium linux/CMakeLists.txt; then
  cat >> linux/CMakeLists.txt <<'EOF'

# PDFium per leggere i PDF, caricato dall'app con dart:ffi
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/pdfium/linux/libpdfium.so"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
EOF
fi
if ! grep -q pdfium windows/CMakeLists.txt; then
  cat >> windows/CMakeLists.txt <<'EOF'

# PDFium per leggere i PDF, caricato dall'app con dart:ffi
install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/pdfium/windows/pdfium.dll"
  DESTINATION "${INSTALL_BUNDLE_LIB_DIR}" COMPONENT Runtime)
EOF
fi

echo "Piattaforme pronte."
