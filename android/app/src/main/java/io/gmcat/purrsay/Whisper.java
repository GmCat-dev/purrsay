package io.gmcat.purrsay;

import android.os.Build;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;

/** whisper.cpp on the phone (libpurrsay.so). Phones with half-precision + dot-product instructions get the faster build. */
final class Whisper {
    static final boolean FAST;
    static {
        boolean fast = false;
        if ("arm64-v8a".equals(Build.SUPPORTED_ABIS[0])) {
            try {
                String info = new String(Files.readAllBytes(Paths.get("/proc/cpuinfo")), StandardCharsets.UTF_8);
                if (info.contains(" fphp") && info.contains(" asimddp")) { System.loadLibrary("purrsay_fast"); fast = true; }
            } catch (Throwable ignored) { fast = false; }
        }
        if (!fast) System.loadLibrary("purrsay");
        FAST = fast;
    }
    private Whisper() {}

    static native long load(String modelPath);
    static native void free(long handle);
    static native String transcribe(long handle, float[] samples16k, int threads, String prompt, int audioCtx);
}
