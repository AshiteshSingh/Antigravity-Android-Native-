#!/data/data/com.termux/files/usr/bin/sh
set -e

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MODULE_DIR="$ROOT_DIR/module"
BUILD_DIR="$ROOT_DIR/build"
KEYSTORE="$BUILD_DIR/debug.keystore"
OUT_APK="$ROOT_DIR/agyhook.apk"

# Ensure Termux build dependencies are installed when running in Termux
if [ -n "${PREFIX:-}" ] && command -v pkg >/dev/null 2>&1; then
  NEED_PKGS=""
  command -v javac >/dev/null 2>&1 || NEED_PKGS="$NEED_PKGS openjdk-21"
  command -v d8 >/dev/null 2>&1 || NEED_PKGS="$NEED_PKGS d8"
  command -v aapt2 >/dev/null 2>&1 || NEED_PKGS="$NEED_PKGS aapt2"
  command -v apksigner >/dev/null 2>&1 || NEED_PKGS="$NEED_PKGS apksigner"
  command -v python3 >/dev/null 2>&1 || NEED_PKGS="$NEED_PKGS python"
  if [ -n "$NEED_PKGS" ]; then
    echo "[build] Installing missing build tools:$NEED_PKGS"
    pkg update -y
    # shellcheck disable=SC2086
    pkg install -y $NEED_PKGS
  fi
fi

for tool in javac d8 aapt2 apksigner keytool python3; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "Error: required tool '$tool' not found in PATH." >&2
    exit 1
  }
done

FRAMEWORK_RES="${ANDROID_JAR:-}"
if [ -z "$FRAMEWORK_RES" ] && [ -f "/system/framework/framework-res.apk" ]; then
  FRAMEWORK_RES="/system/framework/framework-res.apk"
elif [ -z "$FRAMEWORK_RES" ] && [ -n "${ANDROID_HOME:-}" ]; then
  FRAMEWORK_RES="$(find "$ANDROID_HOME/platforms" -name android.jar 2>/dev/null | sort -V | tail -n 1)"
fi
if [ -z "$FRAMEWORK_RES" ] || [ ! -f "$FRAMEWORK_RES" ]; then
  echo "Error: neither /system/framework/framework-res.apk nor ANDROID_JAR found." >&2
  exit 1
fi

rm -rf "$BUILD_DIR/classes" "$BUILD_DIR/dex" "$BUILD_DIR/unsigned.apk"
mkdir -p "$BUILD_DIR/classes" "$BUILD_DIR/dex"

echo "[1/4] Compiling module Java sources..."
# shellcheck disable=SC2046
javac -source 8 -target 8 -Xlint:-options -d "$BUILD_DIR/classes" \
  $(find "$MODULE_DIR/stubs" "$MODULE_DIR/src" -name '*.java' | sort)

echo "[2/4] Converting module classes to DEX..."
# Exclude compile-time stubs from classes.dex
# shellcheck disable=SC2046
d8 --min-api 26 --output "$BUILD_DIR/dex" \
  $(find "$BUILD_DIR/classes/com/local/agyhook" -name '*.class' | sort)

echo "[3/4] Packaging APK resources and classes.dex..."
aapt2 link \
  -I "$FRAMEWORK_RES" \
  --manifest "$MODULE_DIR/AndroidManifest.xml" \
  -A "$MODULE_DIR/assets" \
  -o "$BUILD_DIR/unsigned.apk"

python3 - "$BUILD_DIR/unsigned.apk" "$BUILD_DIR/dex/classes.dex" << 'PYEOF'
import sys, zipfile
apk_path, dex_path = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(apk_path, "a", compression=zipfile.ZIP_DEFLATED) as zf:
    zf.write(dex_path, "classes.dex")
PYEOF

echo "[4/4] Signing agyhook.apk..."
if [ ! -f "$KEYSTORE" ]; then
  keytool -genkeypair -v \
    -keystore "$KEYSTORE" \
    -storepass android \
    -keypass android \
    -alias androiddebugkey \
    -keyalg RSA \
    -keysize 2048 \
    -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi

apksigner sign \
  --ks "$KEYSTORE" \
  --ks-pass pass:android \
  --key-pass pass:android \
  --ks-key-alias androiddebugkey \
  --out "$OUT_APK" \
  "$BUILD_DIR/unsigned.apk"

apksigner verify "$OUT_APK"
echo "[build] Built and verified: $OUT_APK"
