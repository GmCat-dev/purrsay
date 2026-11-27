package io.gmcat.purrsay;

import android.content.Context;
import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.URLDecoder;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Purrsay's helper on the phone: serves the Purrsay page and answers the same /api/ requests as the computer helper
 * (app/server.mjs). Only on 127.0.0.1, and every request must carry the secret cookie that only the app's own window has
 * (so other apps on the phone, or web pages, can't use it).
 */
final class LocalServer extends Thread {
    static final String VERSION = "0.4.0";
    private final Context ctx;
    private final ServerSocket socket;
    final int port;
    final String token;
    private final Store store;
    private final Speech speech;
    private final ExecutorService pool = Executors.newFixedThreadPool(6);
    private final Map<String, Long> contexts = new HashMap<>();   // model file -> whisper context
    private final Object whisperLock = new Object();             // one transcription at a time (phones have few fast cores)
    private final int threads = Math.max(2, Math.min(4, Runtime.getRuntime().availableProcessors()));

    LocalServer(Context ctx) throws Exception {
        super("purrsay-server");
        this.ctx = ctx.getApplicationContext();
        socket = new ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"));
        port = socket.getLocalPort();
        byte[] r = new byte[24]; new SecureRandom().nextBytes(r);
        StringBuilder t = new StringBuilder(); for (byte b : r) t.append(String.format("%02x", b));
        token = t.toString();
        store = new Store(this.ctx);
        speech = new Speech(this.ctx);
        setDaemon(true);
    }

    @Override public void run() {
        while (!socket.isClosed()) {
            try { Socket s = socket.accept(); pool.execute(() -> handle(s)); } catch (IOException ignored) {}
        }
    }

    // ---------- tiny HTTP ----------
    private static String line(InputStream in) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream(); int c;
        while ((c = in.read()) != -1) { if (c == '\n') break; if (c != '\r') b.write(c); if (b.size() > 16384) throw new IOException("too long"); }
        return c == -1 && b.size() == 0 ? null : b.toString("UTF-8");
    }
    private static void reply(Socket s, int code, String type, byte[] body) throws IOException {
        OutputStream o = s.getOutputStream();
        String head = "HTTP/1.1 " + code + (code == 200 ? " OK" : " Error") + "\r\nContent-Type: " + type + "\r\nContent-Length: " + body.length
                + "\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n";
        o.write(head.getBytes(StandardCharsets.US_ASCII)); o.write(body); o.flush();
    }
    private static void json(Socket s, int code, Object v) throws IOException { reply(s, code, "application/json", v.toString().getBytes(StandardCharsets.UTF_8)); }
    private static JSONObject err(String m) { try { return new JSONObject().put("error", m); } catch (Exception e) { return new JSONObject(); } }

    private void handle(Socket s) {
        try (Socket sock = s) {
            sock.setSoTimeout(120000);
            InputStream in = new BufferedInputStream(sock.getInputStream());
            String req = line(in);
            if (req == null) return;
            String[] parts = req.split(" ");
            if (parts.length < 2) return;
            String method = parts[0], target = parts[1];
            Map<String, String> h = new HashMap<>();
            for (String l; (l = line(in)) != null && !l.isEmpty(); ) {
                int i = l.indexOf(':'); if (i > 0) h.put(l.substring(0, i).trim().toLowerCase(Locale.ROOT), l.substring(i + 1).trim());
            }
            int len = 0; try { len = Integer.parseInt(h.getOrDefault("content-length", "0")); } catch (NumberFormatException ignored) {}
            if (len > 100 * 1024 * 1024) { json(sock, 413, err("too big")); return; }
            byte[] body = new byte[len]; int got = 0;
            while (got < len) { int n = in.read(body, got, len - got); if (n < 0) break; got += n; }

            String origin = "http://127.0.0.1:" + port;
            if (!("127.0.0.1:" + port).equals(h.get("host"))) { json(sock, 421, err("wrong address")); return; }
            if (!String.valueOf(h.get("cookie")).contains("pk=" + token)) { json(sock, 403, err("not allowed")); return; }
            if (!method.equals("GET") && !origin.equals(h.get("origin"))) { json(sock, 403, err("not allowed")); return; }

            String path = target, query = "";
            int q = target.indexOf('?'); if (q >= 0) { path = target.substring(0, q); query = target.substring(q + 1); }
            Map<String, String> qs = new HashMap<>();
            for (String kv : query.split("&")) { int e = kv.indexOf('='); if (e > 0) qs.put(kv.substring(0, e), URLDecoder.decode(kv.substring(e + 1), "UTF-8")); }
            if (path.startsWith("/api/")) api(sock, method, path, qs, body);
            else asset(sock, path);
        } catch (Exception ignored) {}
    }

    private void asset(Socket s, String path) throws IOException {
        if (path.equals("/")) path = "/index.html";
        if (path.contains("..")) { json(s, 403, err("no")); return; }
        String type = path.endsWith(".html") ? "text/html; charset=utf-8" : path.endsWith(".js") ? "text/javascript" : path.endsWith(".css") ? "text/css"
                : path.endsWith(".png") ? "image/png" : path.endsWith(".json") ? "application/json" : "application/octet-stream";
        try (InputStream in = ctx.getAssets().open("public" + path)) {
            ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] buf = new byte[65536]; int n;
            while ((n = in.read(buf)) > 0) b.write(buf, 0, n);
            reply(s, 200, type, b.toByteArray());
        } catch (IOException e) { reply(s, 404, "text/plain", "Not found".getBytes(StandardCharsets.UTF_8)); }
    }

    // ---------- listening ----------
    private synchronized long context(String file) throws Exception {
        Long h = contexts.get(file);
        if (h != null) return h;
        long n = Whisper.load(store.model(file).getPath());
        if (n == 0) throw new Exception("the listening file could not be loaded");
        contexts.put(file, n);
        return n;
    }
    private static float[] pcm(byte[] wav) throws Exception {
        int i = 12, start = -1, size = 0;
        while (i + 8 <= wav.length) {
            int sz = ByteBuffer.wrap(wav, i + 4, 4).order(ByteOrder.LITTLE_ENDIAN).getInt();
            if (wav[i] == 'd' && wav[i + 1] == 'a' && wav[i + 2] == 't' && wav[i + 3] == 'a') { start = i + 8; size = Math.min(sz, wav.length - start); break; }
            i += 8 + sz;
        }
        if (start < 0) throw new Exception("not a recording");
        float[] out = new float[size / 2];
        ByteBuffer bb = ByteBuffer.wrap(wav, start, size).order(ByteOrder.LITTLE_ENDIAN);
        for (int k = 0; k < out.length; k++) out[k] = bb.getShort() / 32768f;
        return out;
    }
    private static int audioCtx(float[] samples) { return (int) Math.min(1500, Math.ceil(samples.length / 16000.0 * 50 * 1.15) + 128); }
    private String listen(String file, float[] samples, String words) throws Exception {
        long ctxh = context(file);
        String raw;
        synchronized (whisperLock) {
            raw = Whisper.transcribe(ctxh, samples, threads, Tidy.prompt(words), audioCtx(samples));
        }
        if (raw == null) throw new Exception("listening failed");
        return Tidy.fromWhisper(raw, Tidy.fixes(words));
    }
    private String listenModel(JSONObject st) {
        return "accurate".equals(st.optString("listen")) && store.haveFile("ggml-small.en.bin") ? "ggml-small.en.bin" : "ggml-base.en.bin";
    }

    // ---------- API (same as app/server.mjs, phone edition) ----------
    private void api(Socket s, String method, String path, Map<String, String> qs, byte[] body) throws Exception {
        JSONObject st = store.settings();
        boolean post = method.equals("POST");
        try {
            switch (path) {
                case "/api/settings":
                    json(s, 200, post ? store.saveSettings(new JSONObject(new String(body, StandardCharsets.UTF_8))) : st); return;
                case "/api/status":
                    json(s, 200, new JSONObject().put("version", VERSION).put("platform", "android")
                            .put("whisper", store.haveFile("ggml-base.en.bin")).put("fast", store.haveFile("ggml-base.en.bin"))
                            .put("accurate", store.haveFile("ggml-small.en.bin")).put("local", false).put("claude", false)
                            .put("piper", speech.ready()).put("localRunning", false)); return;
                case "/api/setup":
                    if (post) {
                        store.download(new JSONObject(new String(body, StandardCharsets.UTF_8)).optJSONArray("parts") == null ? new JSONArray()
                                : new JSONObject(new String(body, StandardCharsets.UTF_8)).getJSONArray("parts"));
                        json(s, 200, new JSONObject().put("ok", true));
                    } else json(s, 200, new JSONObject().put("parts", store.parts()).put("dl", store.dlState()));
                    return;
                case "/api/transcribe": {
                    if (!post) break;
                    if (!store.haveFile("ggml-base.en.bin")) { json(s, 400, err("the listening file isn't downloaded yet")); return; }
                    long t0 = System.currentTimeMillis();
                    String raw = listen(listenModel(st), pcm(body), st.optString("words"));
                    long t1 = System.currentTimeMillis();
                    String level = qs.getOrDefault("level", st.optString("level"));
                    boolean exact = "exact".equals(level) || raw.isEmpty();
                    String text = exact ? raw : Tidy.applyFixes(Tidy.rules(raw), Tidy.fixes(st.optString("words")));
                    json(s, 200, new JSONObject().put("raw", raw).put("text", text).put("used", exact ? "exact" : "phone")
                            .put("ms", new JSONObject().put("listen", t1 - t0).put("tidy", System.currentTimeMillis() - t1)));
                    return;
                }
                case "/api/live": {
                    if (!post) break;
                    if (!store.haveFile("ggml-base.en.bin")) { json(s, 400, err("the listening file isn't downloaded yet")); return; }
                    json(s, 200, new JSONObject().put("text", listen("ggml-base.en.bin", pcm(body), st.optString("words")))); return;
                }
                case "/api/tidy": {
                    if (!post) break;
                    String text = new JSONObject(new String(body, StandardCharsets.UTF_8)).optString("text");
                    json(s, 200, new JSONObject().put("text", Tidy.applyFixes(Tidy.rules(text), Tidy.fixes(st.optString("words")))).put("used", "phone"));
                    return;
                }
                case "/api/speak": {
                    if (!post) break;
                    String text = new JSONObject(new String(body, StandardCharsets.UTF_8)).optString("text").trim();
                    if (text.isEmpty()) { json(s, 400, err("nothing to read")); return; }
                    reply(s, 200, "audio/wav", speech.say(text, st.optString("voice"), st.optDouble("speed", 1.0)));
                    return;
                }
                case "/api/history":
                    json(s, 200, post ? store.historyAction(new JSONObject(new String(body, StandardCharsets.UTF_8))) : store.history()); return;
                case "/api/warm":
                    if (store.haveFile("ggml-base.en.bin")) pool.execute(() -> { try { context("ggml-base.en.bin"); } catch (Exception ignored) {} });
                    json(s, 200, new JSONObject().put("ok", true)); return;
                case "/api/ping": case "/api/quit": case "/api/live/stop":
                    json(s, 200, new JSONObject().put("ok", true)); return;
                default: break;
            }
            json(s, 404, err("not found"));
        } catch (Exception e) {
            json(s, 500, err(e.getMessage() == null ? "something went wrong" : e.getMessage()));
        }
    }
}
