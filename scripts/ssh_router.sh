#!/system/bin/sh
export HOME=/data/adb/agy_home
export PREFIX=/data/data/com.termux/files/usr
export TMPDIR=/data/data/com.termux/files/usr/tmp
export PATH="/data/adb/agy_home/bin:/data/data/com.termux/files/usr/bin:/system/bin:/system/xbin"
export LD_LIBRARY_PATH="/data/data/com.termux/files/usr/lib"

# Auto-repair language_server_shim if Antigravity overwrote it with a noexec symlink
BIN_DIR="/data/adb/agy_home/bin"
SRC_SHIM="/storage/emulated/0/Documents/.gemini/.language_server_shim"
if [ -L "$BIN_DIR/language_server_shim" ] && [ -f "$SRC_SHIM" ]; then
  GLIBC_LIB="/data/data/com.termux/files/usr/glibc/lib"
  LOADER="$GLIBC_LIB/ld-linux-aarch64.so.1"
  rm -f "$BIN_DIR/language_server_shim" "$BIN_DIR/agentapi"
  cp "$SRC_SHIM" "$BIN_DIR/language_server_shim.bin"
  chmod 755 "$BIN_DIR/language_server_shim.bin"
  printf "#!/system/bin/sh\nunset LD_PRELOAD\nunset LD_LIBRARY_PATH\nexec %s --argv0 \"\$0\" --library-path %s %s \"\$@\"\n" \
    "$LOADER" "$GLIBC_LIB" "$BIN_DIR/language_server_shim.bin" > "$BIN_DIR/language_server_shim"
  chmod 755 "$BIN_DIR/language_server_shim"
  ln -sf "$BIN_DIR/language_server_shim" "$BIN_DIR/agentapi"
fi

if [ -z "$SSH_ORIGINAL_COMMAND" ]; then
  cd /storage/emulated/0/Documents 2>/dev/null || cd "$HOME"
  exec /data/data/com.termux/files/usr/bin/bash -i
else
  CMD=$(printf "%s" "$SSH_ORIGINAL_COMMAND" | /system/bin/sed \
    -e "s|/usr/local/bin|/data/adb/agy_home/bin|g" \
    -e "s|/home/droid|/data/adb/agy_home|g")
  exec /data/data/com.termux/files/usr/bin/bash -c "$CMD"
fi
