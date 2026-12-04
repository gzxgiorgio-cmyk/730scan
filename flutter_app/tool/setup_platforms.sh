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
sed -i.bak 's/android:label="scan730"/android:label="730 Scan"/' android/app/src/main/AndroidManifest.xml && rm -f android/app/src/main/AndroidManifest.xml.bak

# 3) Linux e Windows: la libreria nativa scaricata dalle release ufficiali e copiata accanto al programma
mkdir -p third_party/onnxruntime
# Scarica un archivio della release ufficiale. Con gh (e GH_TOKEN, come su GitHub Actions) cerca il file per nome;
# altrimenti usa l'indirizzo diretto.
fetch() { # $1 = modello del nome del file, $2 = destinazione
  local tmp; tmp=$(mktemp -d)
  if command -v gh >/dev/null && [ -n "${GH_TOKEN:-}" ]; then
    if ! gh release download "v${ORT_VERSION}" -R microsoft/onnxruntime -p "$1" -D "$tmp"; then
      echo "File disponibili nella release v${ORT_VERSION}:"; gh release view "v${ORT_VERSION}" -R microsoft/onnxruntime --json assets --jq '.assets[].name'
      return 1
    fi
    mv "$tmp"/* "$2"
  else
    curl -fsSL --retry 3 -o "$2" "https://github.com/microsoft/onnxruntime/releases/download/v${ORT_VERSION}/${1//\*/$ORT_VERSION}"
  fi
}

if [ ! -f third_party/onnxruntime/linux/libonnxruntime.so ]; then
  mkdir -p third_party/onnxruntime/linux /tmp/ort-linux
  fetch "onnxruntime-linux-x64-*.tgz" /tmp/ort-linux.tgz
  tar -xzf /tmp/ort-linux.tgz -C /tmp/ort-linux
  cp "$(find /tmp/ort-linux -name 'libonnxruntime.so.*' -type f | head -1)" third_party/onnxruntime/linux/libonnxruntime.so
fi
if [ ! -f third_party/onnxruntime/windows/onnxruntime.dll ]; then
  mkdir -p third_party/onnxruntime/windows /tmp/ort-win
  fetch "onnxruntime-win-x64-*.zip" /tmp/ort-win.zip
  unzip -q -o /tmp/ort-win.zip -d /tmp/ort-win
  cp "$(find /tmp/ort-win -name 'onnxruntime.dll' -type f | head -1)" third_party/onnxruntime/windows/onnxruntime.dll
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
echo "Piattaforme pronte."
