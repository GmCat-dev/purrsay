// Sets up Purrsay's own browser-window profile before it opens (never your main browser profile):
// microphone allowed for Purrsay's local page only, browser usage reports and first-run notices off,
// and a clean-exit mark so no "restore pages" bubble appears. Usage: node prep-window.mjs <profile dir> <url>
import fs from 'node:fs';
import path from 'node:path';

const [dir, url] = process.argv.slice(2);
const origin = new URL(url).origin + ',*';
const load = f => { try { return JSON.parse(fs.readFileSync(f, 'utf8')); } catch { return {}; } };
const save = (f, v) => { fs.mkdirSync(path.dirname(f), {recursive: true}); fs.writeFileSync(f + '.tmp', JSON.stringify(v)); fs.renameSync(f + '.tmp', f); };

const lsF = path.join(dir, 'Local State'), ls = load(lsF);
ls.brave ??= {};                                   // Brave: no usage reports, notice marked as seen
ls.brave.p3a = {...(ls.brave.p3a || {}), enabled: false, notice_acknowledged: true};
ls.brave.stats = {...(ls.brave.stats || {}), reporting_enabled: false};
ls.user_experience_metrics = {...(ls.user_experience_metrics || {}), reporting_enabled: false};
ls.fre = {...(ls.fre || {}), has_user_seen_fre: true, has_first_visible_browser_session_completed: true};   // Edge: no welcome tour
save(lsF, ls);

const pF = path.join(dir, 'Default', 'Preferences'), p = load(pF);
p.profile ??= {}; p.profile.content_settings ??= {}; p.profile.content_settings.exceptions ??= {};
const ex = p.profile.content_settings.exceptions;
ex.media_stream_mic = {...(ex.media_stream_mic || {}), [origin]: {setting: 1}};
p.profile.exit_type = 'Normal'; p.profile.exited_cleanly = true;
p.translate = {...(p.translate || {}), enabled: false};
p.browser = {...(p.browser || {}), has_seen_welcome_page: true, check_default_browser: false};
save(pF, p);
