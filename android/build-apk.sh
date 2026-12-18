#!/usr/bin/env bash
set -euo pipefail
# Set these environment paths to the official Android SDK build-tools/platform and ECJ Java compiler.
: "${ANDROID_BUILD_TOOLS:?Set path to Android SDK build tools 35.0.0}"
: "${ANDROID_JAR:?Set path to Android platform android-35/android.jar}"
: "${ECJ_JAR:?Set path to ECJ Java compiler JAR}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${OUT:-$ROOT/android-build}"
mkdir -p "$OUT/classes" "$OUT/dex" "$OUT/assets"
WEB_DIR="${WEB_DIR:-$ROOT/dist}"
if [ ! -d "$WEB_DIR" ]; then WEB_DIR="$ROOT/docs"; fi
cp -r "$WEB_DIR/." "$OUT/assets/"
"$ANDROID_BUILD_TOOLS/aapt2" compile --dir "$ROOT/android/res" -o "$OUT/res.zip"
"$ANDROID_BUILD_TOOLS/aapt2" link -o "$OUT/resources.apk" -I "$ANDROID_JAR" --manifest "$ROOT/android/AndroidManifest.xml" -A "$OUT/assets" "$OUT/res.zip"
java -jar "$ECJ_JAR" -source 1.8 -target 1.8 -proc:none -classpath "$ANDROID_JAR" -d "$OUT/classes" $(find "$ROOT/android/src" -name '*.java')
jarfile="$OUT/classes.jar"
(cd "$OUT/classes" && zip -qr "$jarfile" .)
"$ANDROID_BUILD_TOOLS/d8" --lib "$ANDROID_JAR" --min-api 24 --output "$OUT/dex" "$jarfile"
cp "$OUT/resources.apk" "$OUT/unsigned.apk"
(cd "$OUT/dex" && zip -q "$OUT/unsigned.apk" classes.dex)
"$ANDROID_BUILD_TOOLS/zipalign" -f 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"
: "${APK_KEYSTORE:?Set path to a signing keystore}"
: "${APK_KEY_ALIAS:?Set key alias}"
: "${APK_KEY_PASS:?Set keystore password}"
"$ANDROID_BUILD_TOOLS/apksigner" sign --ks "$APK_KEYSTORE" --ks-key-alias "$APK_KEY_ALIAS" --ks-pass env:APK_KEY_PASS --key-pass env:APK_KEY_PASS --out "$OUT/GeoCapture-PPHPZ.apk" "$OUT/aligned.apk"
"$ANDROID_BUILD_TOOLS/apksigner" verify --verbose "$OUT/GeoCapture-PPHPZ.apk"
