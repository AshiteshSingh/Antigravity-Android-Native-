package com.local.agyhook;

import android.content.ContentResolver;
import android.database.ContentObserver;
import android.net.Uri;
import android.os.Bundle;
import java.io.FileWriter;
import java.lang.reflect.Method;
import java.util.concurrent.TimeUnit;
import de.robv.android.xposed.*;
import de.robv.android.xposed.callbacks.XC_LoadPackage;

public class HookInit implements IXposedHookLoadPackage {
    private static final String AUTH = "com.android.virtualization.terminal.provider";
    private static final String SHARE_ACT = "com.android.virtualization.terminal.action.SHARE_DIRECTORY";
    private static final String SSH_CLS = "com.google.android.apps.antigravity.vm.terminal.ssh.SshBridgeImpl";
    private static final String LOG_PATH = "/data/data/com.google.android.apps.antigravity/cache/agyhook.log";
    private static volatile boolean sshHooked = false;
    private static volatile boolean daemonStarted = false;

    private static synchronized void trace(String msg) {
        XposedBridge.log("[AgyHook] " + msg);
        try (FileWriter fw = new FileWriter(LOG_PATH, true)) { fw.write(msg + "\n"); } catch (Throwable ignored) {}
    }

    private static synchronized void ensureDaemon() {
        if (daemonStarted) return;
        daemonStarted = true;
        try {
            Process pr = new ProcessBuilder("su", "-mm", "-c", "sh /data/adb/agy_start.sh").redirectErrorStream(true).start();
            boolean done = pr.waitFor(5, TimeUnit.SECONDS);
            trace("[DAEMON] done=" + done + " exit=" + (done ? pr.exitValue() : -1));
        } catch (Throwable t) {
            trace("[DAEMON_ERR] " + t);
        }
    }

    private static Bundle makeResponse(String m) {
        Bundle b = new Bundle();
        if ("getVmStatus".equals(m)) {
            b.putBoolean("is_installed", true); b.putBoolean("is_running", true);
            b.putBoolean("is_installing", false); b.putBoolean("is_foreground", false);
        } else if ("setAutoPortForwardEnabled".equals(m)) {
            b.putBoolean("result", true);
        }
        return b;
    }

    private static void dispatchResultOk(final Object act, final int reqCode, final Object data) {
        try {
            final Class<?> intentCls = Class.forName("android.content.Intent");
            Runnable r = new Runnable() {
                @Override public void run() {
                    try {
                        for (Class<?> c = act.getClass(); c != null; c = c.getSuperclass()) {
                            try {
                                Method m = c.getDeclaredMethod("onActivityResult", int.class, int.class, intentCls);
                                m.setAccessible(true);
                                m.invoke(act, reqCode, -1, data);
                                return;
                            } catch (NoSuchMethodException ignored) {}
                        }
                    } catch (Throwable t) { trace("[SHARE_DIR_ERR] " + t); }
                }
            };
            act.getClass().getMethod("runOnUiThread", Runnable.class).invoke(act, r);
        } catch (Throwable t) { trace("[SHARE_DIR_POST_ERR] " + t); }
    }

    private static void hookSshBridge(Class<?> c) {
        if (sshHooked || c == null) return;
        sshHooked = true;
        XC_MethodHook swap = new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                ensureDaemon();
                if (p.args == null) return;
                for (int i = 0; i < p.args.length; i++) if ("droid".equals(p.args[i])) p.args[i] = "root";
            }
        };
        XposedBridge.hookAllMethods(c, "connect", swap);
        XposedBridge.hookAllMethods(c, "nativeConnect", swap);
        XposedBridge.hookAllMethods(c, "nativeExec", new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                if (p.args != null && p.args.length >= 2 && p.args[1] instanceof String) {
                    String cmd = ((String) p.args[1])
                        .replace("/home/droid", "/data/adb/agy_home")
                        .replace("GUEST_USER='droid'", "GUEST_USER='root'")
                        .replace("/usr/local/bin", "/data/adb/agy_home/bin");
                    if (cmd.contains("/mnt/shared") && cmd.contains("ln ")) {
                        cmd = "mkdir -p /mnt/shared && true";
                    } else if (cmd.contains("__AGY_GRADLE_SYNC__")) {
                        cmd = "mkdir -p /data/adb/agy_home/.gradle && printf 'org.gradle.vfs.watch=false\\n' > /data/adb/agy_home/.gradle/gradle.properties && echo ANTIGRAVITY_GRADLE_LOW_MEMORY_CLEARED";
                    }
                    p.args[1] = "export HOME=/data/adb/agy_home; export PATH=\"/data/adb/agy_home/bin:/data/data/com.termux/files/usr/bin:/system/bin:/system/xbin\"; mkdir -p /data/adb/agy_home/bin; " + cmd;
                }
            }
        });
    }

    @Override public void handleLoadPackage(XC_LoadPackage.LoadPackageParam lp) throws Throwable {
        if (!"com.google.android.apps.antigravity".equals(lp.packageName)) return;

        XposedBridge.hookAllMethods(ContentResolver.class, "registerContentObserver", new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                Uri u = null; ContentObserver o = null;
                for (Object a : p.args) { if (a instanceof Uri) u = (Uri) a; else if (a instanceof ContentObserver) o = (ContentObserver) a; }
                if (u != null && AUTH.equals(u.getAuthority())) {
                    if (o != null) try { o.dispatchChange(false, u); } catch (Throwable ignored) {}
                    p.setResult(null);
                }
            }
        });

        XposedBridge.hookAllMethods(ContentResolver.class, "call", new XC_MethodHook() {
            @Override protected void beforeHookedMethod(MethodHookParam p) {
                if (p.args == null || p.args.length < 2) return;
                Object t = p.args[0];
                if (AUTH.equals(t) || (t instanceof Uri && AUTH.equals(((Uri) t).getAuthority()))) {
                    p.setResult(makeResponse(String.valueOf(p.args[1])));
                }
            }
        });

        try {
            Class<?> actCls = Class.forName("android.app.Activity");
            XposedBridge.hookAllMethods(actCls, "startActivityForResult", new XC_MethodHook() {
                @Override protected void beforeHookedMethod(MethodHookParam p) {
                    if (p.args != null && p.args.length >= 2 && p.args[0] != null && p.args[1] instanceof Integer) {
                        try {
                            String action = (String) p.args[0].getClass().getMethod("getAction").invoke(p.args[0]);
                            if (SHARE_ACT.equals(action)) {
                                Object act = p.getClass().getField("thisObject").get(p);
                                int req = (Integer) p.args[1];
                                p.setResult(null);
                                dispatchResultOk(act, req, p.args[0]);
                            }
                        } catch (Throwable ignored) {}
                    }
                }
            });
        } catch (Throwable ignored) {}

        try { hookSshBridge(Class.forName(SSH_CLS, false, lp.classLoader)); } catch (Throwable ignored) {}
        XposedBridge.hookAllMethods(ClassLoader.class, "loadClass", new XC_MethodHook() {
            @Override protected void afterHookedMethod(MethodHookParam p) {
                if (!sshHooked && p.args != null && p.args.length > 0 && SSH_CLS.equals(p.args[0]))
                    hookSshBridge((Class<?>) p.getResult());
            }
        });
    }
}
