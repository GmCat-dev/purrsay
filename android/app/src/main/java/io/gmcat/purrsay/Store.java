package io.gmcat.purrsay;

import android.content.Context;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Iterator;
import java.util.UUID;
import org.json.JSONArray;
import org.json.JSONObject;

/** Settings, saved notes and the listening files (downloaded once, pinned + SHA-256 checked), all in the app's own storage. */
final class Store {
    final File data, models;
    private final JSONArray manifest;   // Android uses Whisper base.en (needed) and small.en (optional "accurate")
    // download state, read by /api/setup
    volatile boolean running; volatile String part, file, error; volatile long done, total;

    Store(Context ctx) throws Exception {
        data = new File(ctx.getFilesDir(), "data");
        models = new File(ctx.getFilesDir(), "models");
        data.mkdirs(); models.mkdirs();
        JSONArray all = new JSONObject(readAll(ctx.getAssets().open("models.json"))).getJSONArray("files");
        manifest = new JSONArray();
        for (int i = 0; i < all.length(); i++) {
            JSONObject f = all.getJSONObject(i);
            String name = f.getString("file");
            if (name.equals("ggml-base.en.bin")) manifest.put(new JSONObject(f.toString()).put("part", "listen"));
            if (name.equals("ggml-small.en.bin")) manifest.put(new JSONObject(f.toString()).put("part", "accurate"));
        }
    }

    static String readAll(InputStream in) throws Exception {
        try (InputStream i = in) {
            java.io.ByteArrayOutputStream b = new java.io.ByteArrayOutputStream();
            byte[] buf = new byte[65536]; int n;
            while ((n = i.read(buf)) > 0) b.write(buf, 0, n);
            return b.toString("UTF-8");
        }
    }
    private static void writeAtomic(File f, String s) throws Exception {
        File t = new File(f.getPath() + ".tmp");
        try (OutputStream o = new FileOutputStream(t)) { o.write(s.getBytes(StandardCharsets.UTF_8)); }
        if (!t.renameTo(f)) throw new Exception("could not save " + f.getName());
    }

    // ---------- settings ----------
    static final String[] KEYS = {"level", "live", "engine", "listen", "voice", "speed", "theme", "palette", "icon", "words"};
    private static JSONObject defaults() throws Exception {
        return new JSONObject().put("level", "clean").put("live", false).put("engine", "local").put("listen", "fast")
                .put("voice", "female").put("speed", 1.0).put("theme", "auto").put("palette", "gmcat").put("icon", "B")
                .put("words", "GmCat\nPurrsay");
    }
    synchronized JSONObject settings() throws Exception {
        JSONObject s = defaults();
        File f = new File(data, "settings.json");
        if (f.exists()) {
            JSONObject saved = new JSONObject(readAll(new FileInputStream(f)));
            for (String k : KEYS) if (saved.has(k)) s.put(k, saved.get(k));
        }
        return s;
    }
    synchronized JSONObject saveSettings(JSONObject inc) throws Exception {
        JSONObject s = settings();
        for (String k : KEYS) if (inc.has(k)) s.put(k, inc.get(k));
        if (!s.optString("icon").matches("[A-G]")) s.put("icon", "B");
        writeAtomic(new File(data, "settings.json"), s.toString());
        return s;
    }

    // ---------- saved notes ----------
    synchronized JSONArray history() throws Exception {
        File f = new File(data, "history.json");
        return f.exists() ? new JSONArray(readAll(new FileInputStream(f))) : new JSONArray();
    }
    synchronized JSONArray historyAction(JSONObject b) throws Exception {
        JSONArray h = history(), out = new JSONArray();
        String action = b.optString("action"), id = b.optString("id", ""), text = b.optString("text", "");
        long now = System.currentTimeMillis();
        if (action.equals("save") && !text.trim().isEmpty()) {
            boolean found = false;
            for (int i = 0; i < h.length(); i++) {
                JSONObject n = h.getJSONObject(i);
                if (!id.isEmpty() && n.optString("id").equals(id)) { n.put("text", text).put("updated", now); found = true; }
            }
            if (!found) out.put(new JSONObject().put("id", UUID.randomUUID().toString()).put("text", text).put("created", now).put("updated", now));
            for (int i = 0; i < h.length() && out.length() < 500; i++) out.put(h.get(i));
        } else if (action.equals("delete")) {
            for (int i = 0; i < h.length(); i++) if (!h.getJSONObject(i).optString("id").equals(id)) out.put(h.get(i));
        } else out = h;
        writeAtomic(new File(data, "history.json"), out.toString());
        return out;
    }

    // ---------- listening files ----------
    File model(String name) { return new File(models, name); }
    boolean have(JSONObject f) { File m = model(f.optString("file")); return m.exists() && m.length() == f.optLong("size"); }
    boolean haveFile(String name) {
        for (int i = 0; i < manifest.length(); i++) { JSONObject f = manifest.optJSONObject(i); if (f.optString("file").equals(name)) return have(f); }
        return false;
    }
    synchronized JSONObject parts() throws Exception {
        JSONObject out = new JSONObject();
        for (int i = 0; i < manifest.length(); i++) {
            JSONObject f = manifest.getJSONObject(i);
            JSONObject p = out.optJSONObject(f.getString("part"));
            if (p == null) { p = new JSONObject().put("size", 0L).put("missing", 0L); out.put(f.getString("part"), p); }
            p.put("size", p.getLong("size") + f.getLong("size"));
            if (!have(f)) p.put("missing", p.getLong("missing") + f.getLong("size"));
        }
        return out;
    }
    JSONObject dlState() throws Exception {
        return new JSONObject().put("running", running).put("part", part == null ? JSONObject.NULL : part)
                .put("file", file == null ? JSONObject.NULL : file).put("done", done).put("total", total)
                .put("error", error == null ? JSONObject.NULL : error);
    }
    synchronized void download(JSONArray wanted) {
        if (running) return;
        running = true; error = null; done = 0; total = 0;
        new Thread(() -> {
            try {
                java.util.List<JSONObject> todo = new java.util.ArrayList<>();
                for (int i = 0; i < manifest.length(); i++) {
                    JSONObject f = manifest.getJSONObject(i);
                    boolean want = false;
                    for (int j = 0; j < wanted.length(); j++) if (wanted.getString(j).equals(f.getString("part"))) want = true;
                    if (want && !have(f)) { todo.add(f); total += f.getLong("size"); }
                }
                for (JSONObject f : todo) {
                    part = f.getString("part"); file = f.getString("file");
                    File tmp = model(file + ".part");
                    HttpURLConnection c = (HttpURLConnection) new URL(f.getString("url")).openConnection();
                    c.setInstanceFollowRedirects(true); c.setConnectTimeout(20000); c.setReadTimeout(60000);
                    if (c.getResponseCode() != 200) throw new Exception("download failed (" + c.getResponseCode() + ") for " + file);
                    MessageDigest sha = MessageDigest.getInstance("SHA-256");
                    try (InputStream in = c.getInputStream(); OutputStream out = new FileOutputStream(tmp)) {
                        byte[] buf = new byte[1 << 16]; int n;
                        while ((n = in.read(buf)) > 0) { out.write(buf, 0, n); sha.update(buf, 0, n); done += n; }
                    }
                    StringBuilder hex = new StringBuilder();
                    for (byte b : sha.digest()) hex.append(String.format("%02x", b));
                    if (!hex.toString().equals(f.getString("sha256"))) { tmp.delete(); throw new Exception(file + " did not match its fingerprint, so it was not used"); }
                    if (!tmp.renameTo(model(file))) throw new Exception("could not save " + file);
                }
            } catch (Exception e) { error = e.getMessage(); }
            finally { running = false; part = file = null; }
        }, "purrsay-download").start();
    }
}
