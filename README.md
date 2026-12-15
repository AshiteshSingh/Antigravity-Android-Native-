# Antigravity Android Native (`agyhook`)

Run the official **Google Antigravity** Android app (`com.google.android.apps.antigravity`) natively on **rooted `arm64` Android devices** (ColorOS, OxygenOS, OneUI, HyperOS, Pixel/AOSP, LineageOS, etc.) without needing the Android Virtualization Framework (AVF) Linux Terminal VM.

> *"With the help of Antigravity, I was able to bypass the Antigravity VM error for the official Antigravity APK."* — Ashitesh

---

## Why This Exists

Google Antigravity on Android checks `com.android.virtualization.terminal` for an installed and running AVF Linux Terminal VM, prompts to share directories, and connects over SSH to `127.0.0.1:2222`. On most OEM Android ROMs (such as ColorOS, OxygenOS, OneUI, and HyperOS), the AVF Terminal VM is unavailable or fails with a VM error.

This project replaces the AVF VM layer with your device's local **Termux** + **Dropbear SSH** + **glibc-runner** environment via a **Vector (LSPosed)** Xposed module and lightweight root scripts.

---

## Architecture

1. **`module/` (`com.local.agyhook` — Vector / LSPosed Module)**
   - **VM Status Spoof:** Hooks `ContentResolver.call` and `registerContentObserver` for `com.android.virtualization.terminal.provider` (`getVmStatus` / `setAutoPortForwardEnabled`) so Antigravity sees the VM as installed and running.
   - **Directory Share Bypass:** Hooks `Activity.startActivityForResult` for `com.android.virtualization.terminal.action.SHARE_DIRECTORY` and dispatches `RESULT_OK` directly back to the activity.
   - **SSH Bridge Redirect:** Hooks `com.google.android.apps.antigravity.vm.terminal.ssh.SshBridgeImpl` (`connect`, `nativeConnect`, `nativeExec`) to start Dropbear on demand (`su -mm -c "sh /data/adb/agy_start.sh"`), swap `"droid"` → `"root"`, and redirect `/home/droid` and `/usr/local/bin` to `/data/adb/agy_home`.

2. **`scripts/`**
   - `install.sh` — Performs preflight checks (`aarch64`, Termux, `su -mm`), installs `dropbear` and `glibc-runner`, configures `/data/adb/agy_ssh` and `/data/adb/agy_home`, automatically builds `agyhook.apk` via `build.sh` (or installs a prebuilt `agyhook.apk` in the repo root), and installs it.
   - `build.sh` — Compiles `module/` on-device in Termux (`javac`, `d8`, `aapt2` against `/system/framework/framework-res.apk`, `keytool`, and `apksigner`) into a signed, verified `agyhook.apk`.
   - `agy_start.sh` — Authorizes Antigravity's `vm_ssh_id_rsa.pub`, bind-mounts `/data/media/0` to `/mnt/shared`, wraps `.language_server_shim` with Termux `glibc`, and starts Dropbear on `127.0.0.1:2222`.
   - `ssh_router.sh` & `.termux_pkg_wrap` — Routes SSH commands into Termux `bash` and lets `pkg`/`apt`/`dpkg` run cleanly under Termux's UID.
   - `agy_watch.sh` — Automatically stops the Dropbear daemon when Antigravity exits.

---

## Requirements

- **Rooted Android device (`arm64-v8a` / `aarch64`)** with **KernelSU** or **Magisk** (`su -mm` support)
- **Zygisk** enabled:
  - On **KernelSU / APatch:** install **[Zygisk Next](https://github.com/Dr-TSNG/ZygiskNext)** (tested with `v1.5.3`)
  - On **Magisk:** enable built-in Zygisk (or Zygisk Next)
- **Xposed Framework — [Vector](https://github.com/JingMatrix/Vector)** (recommended for Android 8.1 – 17 / ColorOS 17, tested with `v2.2`; or a compatible LSPosed fork)
- **Termux** (F-Droid or GitHub Releases build, granted root access)
- **Google Antigravity** (`com.google.android.apps.antigravity`) installed *(not distributed in this repository)*

---

## Quick Install

### 1. Load Zygisk + Vector in KernelSU / Magisk
If you haven't already loaded the Xposed framework:
1. Download and flash **Zygisk Next** (if using KernelSU) and **Vector** (`zygisk_vector`) in your root manager's **Modules** tab.
2. **Reboot** your device.

### 2. Run the Installer in Termux
Grant root to Termux when prompted, then run:
```sh
pkg update -y && pkg install -y git
git clone https://github.com/AshiteshSingh/Antigravity-Android-Native-.git
cd Antigravity-Android-Native-
sh scripts/install.sh
```
`install.sh` handles everything automatically: installing `dropbear` and `glibc-runner`, setting up `/data/adb/agy_ssh` and `/data/adb/agy_home`, building `agyhook.apk` with `scripts/build.sh` (or using a prebuilt APK from GitHub Releases if placed in the repo root), and installing it.

### 3. Enable the Module & Root Permissions
1. Open **Vector** (or **LSPosed Manager**) → **Modules** → enable **Antigravity VM Bypass** (`com.local.agyhook`) and check **Google Antigravity** (`com.google.android.apps.antigravity`) in scope.
2. Open **KernelSU / Magisk** → **Superuser** → grant root access to **Google Antigravity**.
3. Force-stop **Google Antigravity** once, then launch it from your home screen.

---

## Building `agyhook.apk` Manually

```sh
sh scripts/build.sh
```
This produces a verified, debug-signed `./agyhook.apk` (with keystore stored locally in `./build/debug.keystore`).

---

## FAQ & Troubleshooting

### Can this run on non-rooted Android?
**No.** This architecture strictly requires root + Vector/LSPosed because:
- Antigravity reads/writes its private SSH key at `/data/data/com.google.android.apps.antigravity/files/vm_ssh_id_rsa.pub`.
- The daemon stores runtime binaries under `/data/adb/`, bind-mounts `/data/media/0` to `/mnt/shared`, and invokes `su -mm`.
- Without root, hooking the app requires re-signing the official Google APK (via LSPatch), which breaks Google's signing certificate and typically breaks Google Sign-In / Play checks.

### Logs & Diagnostics
- **Xposed Hook Log:** `/data/data/com.google.android.apps.antigravity/cache/agyhook.log`
- **Daemon Startup Log:** `/data/local/tmp/agy_start.log`
- **Verify Dropbear is listening on `127.0.0.1:2222`:**
  ```sh
  su -c "grep ':08AE ' /proc/net/tcp"
  ```

---

## Credits & License

- Built with **Google Antigravity**.
- Licensed under the **Apache License 2.0** — see [LICENSE](LICENSE).
- **Disclaimer:** This repository contains only the open-source Xposed hook module and Termux/root helper scripts. No proprietary Google APKs or binaries are included. Use at your own risk.
