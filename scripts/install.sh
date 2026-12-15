#!/data/data/com.termux/files/usr/bin/sh
set -e

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Preflight checks
ARCH="$(uname -m)"
if [ "$ARCH" != "aarch64" ]; then
  echo "Error: arm64 (aarch64) device required; detected '$ARCH'." >&2
  exit 1
fi

if [ -z "${PREFIX:-}" ] || [ ! -d "/data/data/com.termux/files/usr" ]; then
  echo "Error: run this script inside Termux on Android." >&2
  exit 1
fi

if ! su -mm -c 'id -u' >/dev/null 2>&1; then
  echo "Error: root access ('su -mm') is required. Grant root to Termux in Magisk / KernelSU." >&2
  exit 1
fi

echo "[1/6] Installing Dropbear & glibc-runner in Termux..."
pkg update -y
command -v dropbear >/dev/null 2>&1 || pkg install -y dropbear
command -v bash >/dev/null 2>&1 || pkg install -y bash
if [ ! -f "$PREFIX/glibc/lib/ld-linux-aarch64.so.1" ]; then
  pkg install -y glibc-repo && pkg install -y glibc-runner
fi

echo "[2/6] Copying Dropbear binary & shared libraries to /data/adb/agy_ssh..."
LDD_BIN="$(command -v ldd 2>/dev/null || echo /system/bin/ldd)"
LIBS="$("$LDD_BIN" "$PREFIX/bin/dropbear" 2>/dev/null | awk '{print $3}' | grep "^$PREFIX" || true)"
su -mm -c "
mkdir -p /data/adb/agy_ssh/lib /data/adb/agy_home/bin /data/adb/agy_home/.config
cp '$PREFIX/bin/dropbear' /data/adb/agy_ssh/dropbear
chmod 755 /data/adb/agy_ssh/dropbear
for lib in $LIBS; do
  [ -f \"\$lib\" ] && cp -L \"\$lib\" /data/adb/agy_ssh/lib/
done
chmod 755 /data/adb/agy_ssh/lib/*.so* 2>/dev/null || true
"

echo "[3/6] Generating SSH host key..."
if ! su -mm -c '[ -f /data/adb/agy_ssh/dropbear_ed25519_host_key ]'; then
  "$PREFIX/bin/dropbearkey" -t ed25519 -f "$TMPDIR/dropbear_ed25519_host_key" >/dev/null
  su -mm -c "mv '$TMPDIR/dropbear_ed25519_host_key' /data/adb/agy_ssh/dropbear_ed25519_host_key && chmod 600 /data/adb/agy_ssh/dropbear_ed25519_host_key"
fi

echo "[4/6] Installing on-demand scripts, SSH router, and Termux pkg wrappers..."
su -mm -c "
cp '$ROOT_DIR/scripts/agy_start.sh' /data/adb/agy_start.sh
cp '$ROOT_DIR/scripts/agy_watch.sh' /data/adb/agy_watch.sh
cp '$ROOT_DIR/scripts/ssh_router.sh' /data/adb/agy_home/bin/ssh_router.sh
cp '$ROOT_DIR/scripts/.termux_pkg_wrap' /data/adb/agy_home/bin/.termux_pkg_wrap
cp '$ROOT_DIR/scripts/sudo' /data/adb/agy_home/bin/sudo
chmod 755 /data/adb/agy_start.sh /data/adb/agy_watch.sh /data/adb/agy_home/bin/ssh_router.sh /data/adb/agy_home/bin/.termux_pkg_wrap /data/adb/agy_home/bin/sudo
for tool in pkg apt apt-get apt-cache dpkg; do
  ln -sf /data/adb/agy_home/bin/.termux_pkg_wrap \"/data/adb/agy_home/bin/\$tool\"
done
appops set com.google.android.apps.antigravity MANAGE_EXTERNAL_STORAGE allow 2>/dev/null || true
"

echo "[5/6] Building (if needed) & installing agyhook.apk..."
if [ ! -f "$ROOT_DIR/agyhook.apk" ]; then
  sh "$ROOT_DIR/scripts/build.sh"
fi
su -mm -c "
cp '$ROOT_DIR/agyhook.apk' /data/local/tmp/agyhook.apk
chmod 644 /data/local/tmp/agyhook.apk
if ! pm install -r /data/local/tmp/agyhook.apk 2>/dev/null; then
  pm uninstall com.local.agyhook >/dev/null 2>&1 || true
  pm install /data/local/tmp/agyhook.apk
fi
"

echo "[6/6] Done!"
echo "  1. Ensure Zygisk + Vector (or LSPosed) is loaded, then enable AgyHook for com.google.android.apps.antigravity."
echo "  2. Grant Superuser to Google Antigravity in KernelSU / Magisk."
echo "  3. Launch Google Antigravity from your home screen."
