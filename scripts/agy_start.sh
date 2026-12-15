#!/system/bin/sh
exec 2>/data/local/tmp/agy_start.log

# 1. Prepare workspace home and SSH auth directory with command router
mkdir -p /data/adb/agy_home/bin /dev/.agy_ssh
chmod 755 /data/adb/agy_home /data/adb/agy_home/bin
chown 0:0 /dev/.agy_ssh && chmod 700 /dev/.agy_ssh

PUBKEY="/data/data/com.google.android.apps.antigravity/files/vm_ssh_id_rsa.pub"
if [ -f "$PUBKEY" ]; then
  printf "command=\"/data/adb/agy_home/bin/ssh_router.sh\" %s\n" "$(cat "$PUBKEY")" > /dev/.agy_ssh/authorized_keys
  chown 0:0 /dev/.agy_ssh/authorized_keys
  chmod 600 /dev/.agy_ssh/authorized_keys
fi

# 2. Bind-mount internal storage to /mnt/shared if not mounted
if ! mountpoint -q /mnt/shared 2>/dev/null; then
  mkdir -p /mnt/shared
  mount --bind /data/media/0 /mnt/shared
fi

# 3. Ensure /bin/sh and bash exist
TERMUX_BIN="/data/data/com.termux/files/usr/bin"
TERMUX_LIB="/data/data/com.termux/files/usr/lib"
if [ ! -e /bin/sh ]; then
  mount -o rw,remount / 2>/dev/null
  mkdir -p /bin 2>/dev/null
  ln -sf /system/bin/sh /bin/sh 2>/dev/null
fi
[ -x "$TERMUX_BIN/bash" ] && ln -sf "$TERMUX_BIN/bash" /data/adb/agy_home/bin/bash 2>/dev/null

# 4. Keep language_server_shim wrapped with glibc (off noexec /storage/emulated/0)
BIN_DIR="/data/adb/agy_home/bin"
GLIBC_LIB="/data/data/com.termux/files/usr/glibc/lib"
LOADER="$GLIBC_LIB/ld-linux-aarch64.so.1"
SRC_SHIM="/storage/emulated/0/Documents/.gemini/.language_server_shim"
if [ -L "$BIN_DIR/language_server_shim" ] && [ -f "$SRC_SHIM" ]; then
  rm -f "$BIN_DIR/language_server_shim" "$BIN_DIR/agentapi"
  cp "$SRC_SHIM" "$BIN_DIR/language_server_shim.bin"
  chmod 755 "$BIN_DIR/language_server_shim.bin"
  printf "#!/system/bin/sh\nunset LD_PRELOAD\nunset LD_LIBRARY_PATH\nexec %s --argv0 \"\$0\" --library-path %s %s \"\$@\"\n" \
    "$LOADER" "$GLIBC_LIB" "$BIN_DIR/language_server_shim.bin" > "$BIN_DIR/language_server_shim"
  chmod 755 "$BIN_DIR/language_server_shim"
  ln -sf "$BIN_DIR/language_server_shim" "$BIN_DIR/agentapi"
fi

# 5. Start Dropbear if port 2222 (hex 08AE) is not listening
if ! grep -q ":08AE " /proc/net/tcp 2>/dev/null; then
  rm -f /data/local/tmp/dropbear.pid
  /system/bin/nohup /system/bin/env \
    PATH="/data/adb/agy_home/bin:$TERMUX_BIN:/system/bin:/system/xbin" \
    LD_LIBRARY_PATH="/data/adb/agy_ssh/lib:$TERMUX_LIB" \
    /data/adb/agy_ssh/dropbear \
      -F -s -D /dev/.agy_ssh \
      -r /data/adb/agy_ssh/dropbear_ed25519_host_key \
      -P /data/local/tmp/dropbear.pid \
      -p 127.0.0.1:2222 </dev/null >/dev/null 2>&1 &
  for i in 1 2 3; do
    grep -q ":08AE " /proc/net/tcp 2>/dev/null && break
    sleep 1
  done
fi

# 6. Restart the auto-stop watcher
[ -f /data/local/tmp/agy_watch.pid ] && kill $(cat /data/local/tmp/agy_watch.pid) 2>/dev/null
/system/bin/nohup /system/bin/sh /data/adb/agy_watch.sh </dev/null >/dev/null 2>&1 &
