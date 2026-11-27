package io.gmcat.purrsay;

import java.util.ArrayList;
import java.util.List;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** The same text clean-up as the computer version's helper (app/server.mjs): Whisper's output, word fixes, ums and repeats. */
final class Tidy {
    private Tidy() {}
    private static final int CI = Pattern.CASE_INSENSITIVE;
    private static final Pattern FILLERS = Pattern.compile("(^|[\\s,.;!?])(?:u+m+|u+h+m*|e+r+m+|e+r+|a+h+|h+m+|mm+)(?=[\\s,.;!?]|$),?", CI);
    private static final Pattern PHRASE_REPEAT = Pattern.compile("\\b((?:[\\w']+\\s+){1,3}[\\w']+)[,.]?\\s+\\1\\b", CI);
    private static final Pattern WORD_REPEAT = Pattern.compile("\\b([\\w']+)(?:,?\\s+\\1\\b)+", CI);
    private static final Pattern KEEP_DOUBLE = Pattern.compile("had|that|is|do", CI);
    private static final Pattern SENTENCE_START = Pattern.compile("(^|[.!?]\\s+)([a-z])");
    private static final Pattern NOISE = Pattern.compile("^\\[(BLANK_AUDIO|MUSIC|NOISE|SILENCE|inaudible)[^\\]]*\\]$|^\\((music|silence|inaudible)\\)$", CI);

    /** Whisper's lines -> one clean line, then the person's word fixes. */
    static String fromWhisper(String out, List<String[]> fixes) {
        if (out == null) return "";
        StringBuilder sb = new StringBuilder();
        for (String line : out.split("\n")) {
            String l = line.trim();
            if (l.isEmpty() || NOISE.matcher(l).matches()) continue;
            if (sb.length() > 0) sb.append(' ');
            sb.append(l);
        }
        String t = sb.toString().replaceAll("\\s+", " ").replaceAll("[\"“”]", "").trim();
        return applyFixes(t, fixes);
    }

    static String rules(String text) {
        String t = " " + text + " ";
        for (int i = 0; i < 2; i++) t = FILLERS.matcher(t).replaceAll("$1");
        t = PHRASE_REPEAT.matcher(t).replaceAll("$1");
        Matcher m = WORD_REPEAT.matcher(t);
        StringBuffer sb = new StringBuffer();
        while (m.find()) m.appendReplacement(sb, Matcher.quoteReplacement(KEEP_DOUBLE.matcher(m.group(1)).matches() ? m.group() : m.group(1)));
        m.appendTail(sb);
        t = sb.toString().replaceAll("\\s+([,.;!?])", "$1").replaceAll("([,.;!?])\\1+", "$1").replaceAll("^[\\s,]+", "")
                .replaceAll("\\s+", " ").trim();
        Matcher c = SENTENCE_START.matcher(t);
        sb = new StringBuffer();
        while (c.find()) c.appendReplacement(sb, Matcher.quoteReplacement(c.group(1) + c.group(2).toUpperCase()));
        c.appendTail(sb);
        return sb.toString().replaceAll("\\bi\\b", "I");
    }

    /** "My words" setting: plain words are hints for listening; "wrong -> right" lines are fixes. */
    static List<String> vocab(String words) {
        List<String> v = new ArrayList<>();
        for (String raw : String.valueOf(words).split("\n")) {
            String line = raw.trim();
            if (line.isEmpty()) continue;
            String[] p = line.split("\\s*->\\s*");
            String w = p.length == 2 && !p[0].isEmpty() && !p[1].isEmpty() ? p[1] : line;
            if (!v.contains(w)) v.add(w);
        }
        return v;
    }
    static List<String[]> fixes(String words) {
        List<String[]> f = new ArrayList<>();
        for (String raw : String.valueOf(words).split("\n")) {
            String[] p = raw.trim().split("\\s*->\\s*");
            if (p.length == 2 && !p[0].isEmpty() && !p[1].isEmpty()) f.add(p);
        }
        return f;
    }
    static String applyFixes(String text, List<String[]> fixes) {
        for (String[] fx : fixes)
            text = Pattern.compile("(?<![\\w$])" + Pattern.quote(fx[0]) + "(?![\\w])", CI).matcher(text).replaceAll(Matcher.quoteReplacement(fx[1]));
        return text;
    }
    static String prompt(String words) {
        List<String> v = vocab(words);
        return v.isEmpty() ? null : "Words that may come up: " + String.join(", ", v) + ".";
    }
}
