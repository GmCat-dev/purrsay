package io.gmcat.purrsay;

import android.content.Context;
import android.os.Bundle;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;
import java.io.File;
import java.nio.file.Files;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/** Read-back with the phone's own text-to-speech voices (offline voices preferred). */
final class Speech {
    private TextToSpeech tts;   // set in the constructor; used by the ready callback
    private volatile boolean ready;
    private final File dir;

    Speech(Context ctx) {
        dir = new File(ctx.getCacheDir(), "speech");
        dir.mkdirs();
        tts = new TextToSpeech(ctx.getApplicationContext(), status -> {
            if (status == TextToSpeech.SUCCESS) { tts.setLanguage(Locale.US); ready = true; }
        });
    }
    boolean ready() { return ready; }

    private Voice pick(boolean male) {
        Voice best = null;
        try {
            for (Voice v : tts.getVoices()) {
                if (!v.getLocale().getLanguage().equals("en") || v.isNetworkConnectionRequired()) continue;
                String n = v.getName().toLowerCase(Locale.ROOT);
                boolean isMale = n.contains("male") && !n.contains("female") || n.matches(".*-x-(iol|iom|tpd|ism)-.*");
                if (isMale == male && v.getLocale().getCountry().equals("US")) return v;
                if (isMale == male && best == null) best = v;
            }
        } catch (Exception ignored) {}
        return best;
    }

    byte[] say(String text, String voice, double speed) throws Exception {
        if (!ready) throw new Exception("the phone's voice isn't ready yet");
        File out = new File(dir, UUID.randomUUID() + ".wav");
        String id = UUID.randomUUID().toString();
        CountDownLatch done = new CountDownLatch(1);
        final String[] err = {null};
        synchronized (this) {
            Voice v = pick("male".equals(voice));
            if (v != null) tts.setVoice(v); else tts.setLanguage(Locale.US);
            tts.setSpeechRate((float) Math.max(0.5, Math.min(2.0, speed)));
            tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                @Override public void onStart(String u) {}
                @Override public void onDone(String u) { if (id.equals(u)) done.countDown(); }
                @Override public void onError(String u) { if (id.equals(u)) { err[0] = "the phone's voice could not read it"; done.countDown(); } }
            });
            if (tts.synthesizeToFile(text, new Bundle(), out, id) != TextToSpeech.SUCCESS) throw new Exception("the phone's voice could not read it");
            if (!done.await(90, TimeUnit.SECONDS)) throw new Exception("the phone's voice took too long");
        }
        if (err[0] != null) throw new Exception(err[0]);
        try { return Files.readAllBytes(out.toPath()); } finally { out.delete(); }
    }
}
