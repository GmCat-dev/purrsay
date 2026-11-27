'use strict';
const $ = s => document.querySelector(s);
const $$ = s => [...document.querySelectorAll(s)];
const text = $('#text');
let settings = {};
let readMode = localStorage.getItem('ps.read') || 'last';
let last = null;          // {text, raw, start}  the most recent dictated part
let noteId = localStorage.getItem('ps.noteId') || null;

// ---------- small UI helpers ----------
function status(msg, kind = '') { const s = $('#status'); s.textContent = msg; s.className = 'status ' + kind; }
let toastTimer;
function toast(msg, btnLabel, onBtn) {
  $('#toastMsg').textContent = msg;
  const b = $('#toastBtn');
  b.hidden = !btnLabel; b.textContent = btnLabel || ''; b.onclick = () => { $('#toast').hidden = true; onBtn && onBtn(); };
  $('#toast').hidden = false;
  clearTimeout(toastTimer); toastTimer = setTimeout(() => $('#toast').hidden = true, btnLabel ? 7000 : 2500);
}
function ask(msg, yes = 'OK', no = 'Cancel') {
  return new Promise(resolve => {
    $('#dialogMsg').textContent = msg; $('#dialogYes').textContent = yes; $('#dialogNo').textContent = no;
    $('#dialog').hidden = false; $('#dialogYes').focus();
    const done = v => { $('#dialog').hidden = true; $('#dialogYes').onclick = $('#dialogNo').onclick = null; document.removeEventListener('keydown', key, true); resolve(v); };
    const key = e => { if (e.key === 'Escape') { e.stopPropagation(); done(false); } };
    document.addEventListener('keydown', key, true);
    $('#dialogYes').onclick = () => done(true); $('#dialogNo').onclick = () => done(false);
  });
}
async function api(p, opts = {}) {
  const r = await fetch(p, opts);
  if (!r.ok) { let m = r.status; try { m = (await r.json()).error; } catch {} throw new Error(m); }
  return (r.headers.get('content-type') || '').includes('json') ? r.json() : r.blob();
}
const postJSON = (p, v) => api(p, {method: 'POST', headers: {'content-type': 'application/json'}, body: JSON.stringify(v)});

function updateCount() {
  const t = text.value.trim();
  const w = t ? t.split(/\s+/).length : 0;
  $('#count').textContent = w ? `${w} word${w === 1 ? '' : 's'}` : '';
  localStorage.setItem('ps.text', text.value);
}
text.addEventListener('input', () => { updateCount(); if (last && !text.value.includes(last.text)) { last = null; $('#undoTidy').hidden = true; } });

// ---------- settings ----------
function applyTheme() {
  const t = settings.theme === 'auto' ? (matchMedia('(prefers-color-scheme: dark)').matches ? 'night' : 'day') : settings.theme;
  document.documentElement.dataset.theme = t;
  const vars = themeVars(settings.palette, t);
  for (const [k, v] of Object.entries(vars)) document.documentElement.style.setProperty(k, v);
  drawSwatches(t);
  drawIcons(); showIcon();
}
// ---------- app icon (mouth open while recording) ----------
const ICONS = {A: 'Smile', B: 'Normal face', C: 'Heart eyes', D: 'Calm hearts', E: 'Content', F: 'Star eyes', G: 'Singing'};
for (const k of Object.keys(ICONS)) for (const s of ['', '-talk']) { const im = new Image(); im.src = `icons/${k}${s}.png`; }  // preload: no flicker
function showIcon() {
  const id = ICONS[settings.icon] ? settings.icon : 'B';
  const src = `icons/${id}${rec ? '-talk' : ''}.png`;
  if (!$('#logo').src.endsWith(src)) $('#logo').src = src;
  $('#favicon').href = `icons/${id}.png`;
}
function drawIcons() {
  const box = $('#icons'); if (!box) return;
  box.textContent = '';
  for (const [k, name] of Object.entries(ICONS)) {
    const b = document.createElement('button');
    b.className = 'icon-opt' + (k === settings.icon ? ' on' : '');
    b.setAttribute('role', 'radio'); b.setAttribute('aria-checked', k === settings.icon); b.title = name;
    b.innerHTML = `<img src="icons/${k}.png" alt=""><span></span>`;
    b.querySelector('span').textContent = name;
    b.onclick = () => setSetting('icon', k);
    box.append(b);
  }
}
function drawSwatches(mode) {
  const box = $('#swatches'); if (!box) return;
  box.textContent = '';
  for (const [id, th] of Object.entries(THEMES)) {
    const c = th[mode], b = document.createElement('button');
    b.className = 'swatch' + (id === (settings.palette || 'gmcat') ? ' on' : '');
    b.setAttribute('role', 'radio'); b.setAttribute('aria-checked', id === settings.palette);
    b.style.setProperty('--sw-bg', c.bg); b.style.setProperty('--sw-card', c.card); b.style.setProperty('--sw-accent', c.accent); b.style.setProperty('--sw-ink', c.ink);
    b.innerHTML = '<span class="sw-dot"><i></i></span><span class="sw-name"></span>';
    b.querySelector('.sw-name').textContent = th.name;
    b.onclick = () => setSetting('palette', id);
    box.append(b);
  }
}
function showSettings() {
  $('#qLevel').value = $('#sLevel').value = settings.level;
  $('#sEngine').value = settings.engine;
  $$('[data-engine]').forEach(b => b.classList.toggle('on', b.dataset.engine === settings.engine));
  $('#sListen').value = settings.listen; $('#sVoice').value = settings.voice;
  $('#sSpeed').value = settings.speed; $('#speedVal').textContent = Number(settings.speed).toFixed(1) + '×';
  $('#sTheme').value = settings.theme; $('#sWords').value = settings.words;
  $('#qLive').checked = !!settings.live; $('#sLive').value = settings.live ? 'on' : 'off';
  $$('[data-read]').forEach(b => b.classList.toggle('on', b.dataset.read === readMode));
  applyTheme();
}
let saveTimer;
async function setSetting(k, v) {
  settings[k] = v; showSettings();
  clearTimeout(saveTimer);
  saveTimer = setTimeout(async () => { try { settings = await postJSON('/api/settings', settings); } catch (e) { status('Could not save settings: ' + e.message, 'bad'); } }, 300);
}
$('#qLevel').onchange = e => setSetting('level', e.target.value);
$('#sLevel').onchange = e => setSetting('level', e.target.value);
$('#sEngine').onchange = e => setSetting('engine', e.target.value);
$$('[data-engine]').forEach(b => b.onclick = () => setSetting('engine', b.dataset.engine));
$('#sListen').onchange = e => setSetting('listen', e.target.value);
$('#sVoice').onchange = e => setSetting('voice', e.target.value);
$('#sSpeed').oninput = e => setSetting('speed', Number(e.target.value));
$('#sTheme').onchange = e => setSetting('theme', e.target.value);
$('#qLive').onchange = e => { setSetting('live', e.target.checked); if (rec) toast('Live words change from your next recording.'); };
$('#sLive').onchange = e => setSetting('live', e.target.value === 'on');
$('#sWords').oninput = e => setSetting('words', e.target.value);
$$('[data-read]').forEach(b => b.onclick = () => { readMode = b.dataset.read; localStorage.setItem('ps.read', readMode); showSettings(); });
matchMedia('(prefers-color-scheme: dark)').addEventListener('change', applyTheme);

function openPanel(id) { $$('.panel').forEach(p => p.hidden = p.id !== id || !p.hidden); if (id === 'history' && !$('#history').hidden) loadHistory(); }
$('#settingsBtn').onclick = () => openPanel('settings');
$('#historyBtn').onclick = () => openPanel('history');
$$('[data-close]').forEach(b => b.onclick = () => b.closest('.panel').hidden = true);

// ---------- recording ----------
let rec = null;
const RATE = 16000;
let segs = [];                 // live mode: finished parts waiting for their tidied text, in order
let chain = Promise.resolve(); // one tidy-up at a time
async function startRec() {
  if (rec) return;
  stopPlay();
  let stream;
  try {
    stream = await navigator.mediaDevices.getUserMedia({audio: {channelCount: 1, echoCancellation: true, noiseSuppression: true, autoGainControl: true}});
  } catch (e) {
    status('The microphone is not available. Check that one is plugged in and that Purrsay may use it.', 'bad'); return;
  }
  const ctx = new AudioContext();
  await ctx.audioWorklet.addModule('rec-worklet.js');
  const src = ctx.createMediaStreamSource(stream);
  const node = new AudioWorkletNode(ctx, 'rec');
  const an = ctx.createAnalyser(); an.fftSize = 512;
  src.connect(an); src.connect(node);
  rec = {stream, ctx, node, an, chunks: [], t0: Date.now(), rate: ctx.sampleRate, live: !!settings.live,
    segStart: 0, segMs: 0, speech: false, silentMs: 0, floor: null, liveText: '', liveGen: 0, liveBusy: false};
  const me = rec;
  node.port.onmessage = e => { if (e.data instanceof Float32Array) onChunk(me, e.data); };
  if (rec.live) { rec.liveTimer = setInterval(() => liveTick(me), 900); postJSON('/api/warm', {}).catch(() => {}); }
  document.body.classList.add('recording'); showIcon();
  $('#mic').setAttribute('aria-label', 'Stop talking');
  $('#micLabel').textContent = rec.live ? 'Listening live… tap to finish' : 'Listening… tap to finish';
  status('');
  renderLive();
  tick();
}
function onChunk(r, data) {
  r.chunks.push(data);
  if (!r.live) return;
  // simple pause finder: loudness against a slowly learned background level
  let sum = 0; for (let i = 0; i < data.length; i++) sum += data[i] * data[i];
  const rms = Math.sqrt(sum / data.length), ms = data.length / r.rate * 1000;
  r.floor = r.floor == null ? rms : rms < r.floor ? r.floor * 0.7 + rms * 0.3 : r.floor * 0.995 + rms * 0.005;
  const loud = rms > Math.max(0.012, r.floor * 2.5);
  r.segMs += ms;
  if (loud) { r.speech = true; r.anySpeech = true; r.silentMs = 0; } else r.silentMs += ms;
  if (r.speech && r.silentMs >= 700 && r.segMs >= 1500) cut(r);
  else if (r.segMs >= 22000) cut(r);
  else if (!r.speech && r.segMs >= 3000) {      // only quiet so far: keep just the last bit as lead-in
    let keep = 0, i = r.chunks.length;
    while (i > r.segStart && keep < 400) { i--; keep += r.chunks[i].length / r.rate * 1000; }
    r.segStart = i; r.segMs = keep;
  }
}
function cut(r) {
  const end = r.chunks.length;
  if (r.speech) {
    const seg = {gen: r.liveGen, liveText: r.liveText, wav: toWav(r.chunks.slice(r.segStart, end), r.rate)};
    segs.push(seg);
    finalize(seg);
  }
  r.segStart = end; r.segMs = 0; r.speech = false; r.silentMs = 0; r.liveText = ''; r.liveGen++;
  renderLive();
}
async function liveTick(r) {
  if (rec !== r || r.liveBusy || !r.speech || r.segMs < 600) return;
  const gen = r.liveGen, wav = toWav(r.chunks.slice(r.segStart), r.rate);
  r.liveBusy = true;
  try {
    const {text: t} = await api('/api/live', {method: 'POST', body: wav});
    if (r.liveGen === gen) r.liveText = t;
    else { const s = segs.find(x => x.gen === gen); if (s && !s.final && t.length > s.liveText.length) s.liveText = t; }
  } catch (e) { /* a missed live update is fine: the tidied text still comes at the pause */ }
  finally { r.liveBusy = false; renderLive(); }
}
function finalize(seg) {
  setBusy(true);
  chain = chain.then(async () => {
    try { seg.final = await api('/api/transcribe?live=1', {method: 'POST', body: seg.wav}); }
    catch (e) { seg.failed = e.message; }
    flushSegs();
  });
}
function flushSegs() {
  while (segs.length && (segs[0].final || segs[0].failed)) {
    const s = segs.shift();
    if (s.final && s.final.text) {
      insert(s.final.text, s.final.raw, cursorNow());
      if (s.final.note) status(s.final.note, 'warn');
    } else if (s.failed) {
      if (s.liveText) insert(s.liveText, s.liveText, cursorNow());   // never lose words: keep the live guess
      status('One part could not be tidied (' + s.failed + '). The live words were kept.', 'warn');
    }
  }
  renderLive();
  if (!rec && !segs.length) { setBusy(false); if (!/warn|bad/.test($('#status').className)) status('Done · live words tidied ' + howTidy(), 'ok'); }
}
function cursorNow() { return {had: document.activeElement === text, start: text.selectionStart, end: text.selectionEnd}; }
function howTidy() { return settings.level === 'exact' ? '(exact words)' : appStatus.platform === 'android' ? 'on this phone' : settings.engine === 'claude' ? 'by Claude' : 'on this PC'; }
function setBusy(on) { document.body.classList.toggle('busy', on); }
function renderLive() {
  const box = $('#live'), out = $('#liveText');
  const showing = (rec && rec.live) || segs.length;
  box.hidden = !showing;
  if (!showing) return;
  out.textContent = '';
  for (const s of segs) { const sp = document.createElement('span'); sp.className = 'done'; sp.textContent = (s.liveText || '…') + ' '; out.append(sp); }
  const now = document.createElement('span');
  now.textContent = rec && rec.live ? (rec.liveText || (segs.length ? '' : 'listening…')) : '';
  out.append(now);
  box.scrollTop = box.scrollHeight;
}
function tick() {
  if (!rec) return;
  const s = Math.floor((Date.now() - rec.t0) / 1000);
  $('#timer').textContent = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const c = $('#meter'), g = c.getContext('2d');
  const d = new Uint8Array(rec.an.fftSize); rec.an.getByteTimeDomainData(d);
  let peak = 0; for (const v of d) peak = Math.max(peak, Math.abs(v - 128) / 128);
  rec.level = (rec.level || 0) * 0.7 + peak * 0.3;
  g.clearRect(0, 0, c.width, c.height);
  const bars = 24, on = Math.round(Math.min(1, rec.level * 2.2) * bars);
  for (let i = 0; i < bars; i++) { g.fillStyle = i < on ? getComputedStyle(document.body).getPropertyValue('--accent') : getComputedStyle(document.body).getPropertyValue('--line'); g.fillRect(i * 10, 4, 7, 20); }
  requestAnimationFrame(tick);
}
async function stopRec(cancel = false) {
  if (!rec) return;
  const r = rec;
  clearInterval(r.liveTimer);
  await new Promise(res => { const h = e => { if (e.data === 'done') { r.node.port.removeEventListener('message', h); res(); } }; r.node.port.addEventListener('message', h); r.node.port.postMessage('flush'); setTimeout(res, 400); });
  rec = null;
  r.stream.getTracks().forEach(t => t.stop()); r.ctx.close();
  document.body.classList.remove('recording'); showIcon();
  $('#mic').setAttribute('aria-label', 'Start talking');
  $('#micLabel').textContent = 'Tap to talk'; $('#timer').textContent = '';
  $('#meter').getContext('2d').clearRect(0, 0, 999, 99);
  if (r.live) {
    if (!cancel && r.speech && r.segMs >= 400) { rec = r; cut(r); rec = null; }   // the last part
    renderLive();
    if (cancel) status(segs.length ? 'Stopped. Finishing the parts already said…' : 'Cancelled.');
    else if (segs.length) status('Finishing the last part…', 'work');
    else if (!r.anySpeech) status("I didn't catch any words. Try again a little closer to the mic.", 'bad');
    if (!segs.length) setBusy(false);
    return;
  }
  if (cancel) { status('Cancelled.'); return; }
  const secs = (Date.now() - r.t0) / 1000;
  if (secs < 0.6) { status('That was too short to hear anything.'); return; }
  await send(toWav(r.chunks, r.rate));
}
function toWav(chunks, rate) {
  let n = 0; for (const c of chunks) n += c.length;
  const all = new Float32Array(n); let o = 0; for (const c of chunks) { all.set(c, o); o += c.length; }
  const ratio = rate / RATE, len = Math.floor(n / ratio);
  const pcm = new Int16Array(len);
  for (let i = 0; i < len; i++) {
    const a = Math.floor(i * ratio), b = Math.min(n, Math.floor((i + 1) * ratio));
    let s = 0; for (let j = a; j < b; j++) s += all[j];
    const v = Math.max(-1, Math.min(1, s / Math.max(1, b - a)));
    pcm[i] = v < 0 ? v * 0x8000 : v * 0x7fff;
  }
  const buf = new ArrayBuffer(44 + pcm.length * 2), dv = new DataView(buf);
  const w = (p, s) => { for (let i = 0; i < s.length; i++) dv.setUint8(p + i, s.charCodeAt(i)); };
  w(0, 'RIFF'); dv.setUint32(4, 36 + pcm.length * 2, true); w(8, 'WAVE'); w(12, 'fmt ');
  dv.setUint32(16, 16, true); dv.setUint16(20, 1, true); dv.setUint16(22, 1, true); dv.setUint32(24, RATE, true);
  dv.setUint32(28, RATE * 2, true); dv.setUint16(32, 2, true); dv.setUint16(34, 16, true); w(36, 'data'); dv.setUint32(40, pcm.length * 2, true);
  new Int16Array(buf, 44).set(pcm);
  return new Blob([buf], {type: 'audio/wav'});
}
let busy = 0;
async function send(wav) {
  busy++; setBusy(true);
  const where = settings.level === 'exact' ? '' : settings.engine === 'claude' ? ' and tidying with Claude' : ' and tidying';
  status(`Writing it down${where}…`, 'work');
  const cursor = cursorNow();
  try {
    const r = await api('/api/transcribe', {method: 'POST', body: wav});
    if (!r.text) { status("I didn't catch any words. Try again a little closer to the mic.", 'bad'); return; }
    insert(r.text, r.raw, cursor);
    const secs = ((r.ms.listen + r.ms.tidy) / 1000).toFixed(1);
    const how = {exact: 'exact words', local: 'tidied on this PC', claude: 'tidied by Claude', basic: 'basic clean-up', phone: 'tidied on this phone'}[r.used];
    status(r.note ? r.note : `Done in ${secs} s · ${how}`, r.note ? 'warn' : 'ok');
  } catch (e) {
    status('Something went wrong: ' + e.message, 'bad');
  } finally { busy--; if (!busy) setBusy(false); }
}
function insert(chunk, raw, cur) {
  const v = text.value;
  let s = cur.had ? cur.start : v.length, e = cur.had ? cur.end : v.length;
  const before = v.slice(0, s), after = v.slice(e);
  const pre = before && !/\s$/.test(before) ? ' ' : '';
  const post = after && !/^\s/.test(after) ? ' ' : '';
  text.value = before + pre + chunk + post + after;
  const start = (before + pre).length;
  last = {text: chunk, raw, start};
  $('#undoTidy').hidden = !(raw && raw !== chunk);
  text.focus(); text.setSelectionRange(start + chunk.length, start + chunk.length);
  text.scrollTop = text.scrollHeight * (start / Math.max(1, text.value.length));
  updateCount();
}
$('#undoTidy').onclick = () => {
  if (!last) return;
  const i = text.value.indexOf(last.text);
  if (i < 0) { $('#undoTidy').hidden = true; return; }
  const tidied = last.text;
  text.value = text.value.slice(0, i) + last.raw + text.value.slice(i + tidied.length);
  last = {text: last.raw, raw: tidied, start: i};
  $('#undoTidy').textContent = $('#undoTidy').textContent.includes('Exact') ? '↷ Tidied version' : '↶ Exact words';
  updateCount();
};
$('#mic').onclick = () => rec ? stopRec() : startRec();
$('#mic').addEventListener('mousedown', e => e.preventDefault());   // keep the cursor where it is in the text

// ---------- reading back ----------
let audio = null;
function stopPlay() { if (audio) { audio.pause(); URL.revokeObjectURL(audio.src); audio = null; } $('#play').textContent = '🔊 Play'; document.body.classList.remove('playing'); }
async function play() {
  if (audio) { stopPlay(); return; }
  const sel = text.value.slice(text.selectionStart, text.selectionEnd).trim();
  let say = sel || (readMode === 'last' && last && text.value.includes(last.text) ? last.text : text.value.trim());
  if (!say) { status('Nothing to read yet.'); return; }
  $('#play').textContent = '⏳ Getting voice…';
  try {
    const blob = await postJSON('/api/speak', {text: say});
    audio = new Audio(URL.createObjectURL(blob));
    audio.onended = stopPlay;
    await audio.play();
    $('#play').textContent = '⏹ Stop'; document.body.classList.add('playing');
    status(sel ? 'Reading the part you selected.' : readMode === 'last' && last ? 'Reading the last part.' : 'Reading everything.');
  } catch (e) { stopPlay(); status('Could not read it out: ' + e.message, 'bad'); }
}
$('#play').onclick = play;

// ---------- copy, tidy, save, clear ----------
async function copyAll() {
  if (!text.value.trim()) { toast('Nothing to copy yet.'); return; }
  try { await navigator.clipboard.writeText(text.value); }
  catch { text.select(); document.execCommand('copy'); }
  toast('Copied. Paste it anywhere with Ctrl+V.');
}
$('#copy').onclick = copyAll;
$('#tidyAll').onclick = async () => {
  const t = text.value.trim(); if (!t) return;
  const before = text.value;
  status(settings.engine === 'claude' ? 'Tidying everything with Claude…' : 'Tidying everything…', 'work');
  try {
    const r = await postJSON('/api/tidy', {text: t, level: settings.level === 'exact' ? 'clean' : settings.level});
    text.value = r.text; last = null; $('#undoTidy').hidden = true; updateCount();
    status(r.note || 'All tidied.', r.note ? 'warn' : 'ok');
    toast('Text tidied.', 'Undo', () => { text.value = before; updateCount(); });
  } catch (e) { status('Could not tidy: ' + e.message, 'bad'); }
};
async function saveNote(quiet) {
  if (!text.value.trim()) { if (!quiet) toast('Nothing to save yet.'); return; }
  const h = await postJSON('/api/history', {action: 'save', id: noteId, text: text.value});
  if (!noteId) { noteId = h[0].id; localStorage.setItem('ps.noteId', noteId); }
  if (!quiet) toast('Saved to Notes.');
}
$('#save').onclick = () => saveNote(false).catch(e => status('Could not save: ' + e.message, 'bad'));
$('#clear').onclick = async () => {
  if (!text.value.trim()) return;
  if (!(await ask('Clear the text? It is saved to Notes first, so you can get it back.', 'Clear', 'Keep it'))) return;
  const before = text.value, beforeId = noteId;
  try { await saveNote(true); } catch {}
  text.value = ''; last = null; noteId = null; localStorage.removeItem('ps.noteId'); $('#undoTidy').hidden = true; updateCount();
  toast('Cleared.', 'Undo', () => { text.value = before; noteId = beforeId; if (noteId) localStorage.setItem('ps.noteId', noteId); updateCount(); });
};
async function loadHistory() {
  const list = $('#historyList'); list.textContent = 'Loading…';
  const h = await api('/api/history');
  list.textContent = '';
  if (!h.length) { list.innerHTML = '<p class="muted">No saved notes yet. Use 💾 Save, or Clear (it saves first).</p>'; return; }
  for (const n of h) {
    const el = document.createElement('div'); el.className = 'hitem';
    const d = new Date(n.updated || n.created);
    const head = document.createElement('div'); head.className = 'hmeta'; head.textContent = d.toLocaleString([], {dateStyle: 'medium', timeStyle: 'short'});
    const p = document.createElement('div'); p.className = 'hprev'; p.textContent = n.text.slice(0, 220) + (n.text.length > 220 ? '…' : '');
    const btns = document.createElement('div'); btns.className = 'hbtns';
    const mk = (label, fn, cls = 'ghost') => { const b = document.createElement('button'); b.className = cls; b.textContent = label; b.onclick = fn; btns.append(b); };
    mk('Open', async () => {
      if (text.value.trim() && text.value !== n.text) { try { await saveNote(true); } catch {} }
      text.value = n.text; noteId = n.id; localStorage.setItem('ps.noteId', noteId); last = null; $('#undoTidy').hidden = true; updateCount(); $('#history').hidden = true;
    });
    mk('Copy', async () => { await navigator.clipboard.writeText(n.text); toast('Copied.'); });
    mk('Delete', async () => {
      if (!(await ask('Delete this saved note for good?', 'Delete', 'Keep'))) return;
      await postJSON('/api/history', {action: 'delete', id: n.id});
      if (noteId === n.id) { noteId = null; localStorage.removeItem('ps.noteId'); }
      loadHistory();
    }, 'ghost danger');
    el.append(head, p, btns); list.append(el);
  }
}

// ---------- first-run downloads + what is installed ----------
let appStatus = {};
const gb = n => n >= 1e9 ? (n / 1e9).toFixed(1) + ' GB' : n < 1e6 ? 'under 1 MB' : Math.round(n / 1e6) + ' MB';
async function checkStatus(first) {
  try { appStatus = await api('/api/status'); } catch { return; }
  const s = appStatus;
  $('#claudeBtn').disabled = !s.claude; $('#claudeOpt').disabled = !s.claude;
  $('#claudeBtn').title = s.claude ? 'Best results, uses your Claude plan' : 'Needs Claude Code installed and signed in on this computer';
  const phone = s.platform === 'android';
  document.body.classList.toggle('android', phone);
  const miss = [];
  if (!s.whisper) miss.push('listening'); if (!s.piper && !phone) miss.push('read-back voices');
  if (!s.local && !phone) miss.push('tidy-up on this computer');
  if (phone && !s.accurate) miss.push('accurate listening (optional)');
  $('#filesInfo').textContent = miss.length ? 'Not downloaded yet: ' + miss.join(', ') + '.' : 'Everything is downloaded. Purrsay works offline.';
  $('#filesBtn').hidden = !miss.length;
  $('#engines').textContent = s.claude || phone ? '' : 'Claude tidy-up needs Claude Code installed and signed in on this computer (claude.com/claude-code).';
  $('#about').textContent = `Purrsay ${s.version || ''} by GmCat · free and open source · purrsay.gmcat.io`;
  if (first && (!s.whisper || !s.piper)) openSetup();
}
async function openSetup() {
  const st = await api('/api/setup');
  for (const [p, v] of Object.entries(st.parts)) { const em = document.querySelector(`[data-size="${p}"]`); if (em) em.textContent = v.missing ? `(${gb(v.missing)})` : '(done ✓)'; }
  for (const c of $$('[data-part]')) c.closest('label').hidden = !st.parts[c.dataset.part];   // Mac: no voice download (built-in voices)
  $('#setup').hidden = false;
  if (st.dl.running) watchSetup();
}
$('#filesBtn').onclick = openSetup;
$('#setupLater').onclick = () => { $('#setup').hidden = true; };
$('#setupGo').onclick = async () => {
  const parts = $$('[data-part]').filter(c => c.checked && !c.closest('label').hidden).map(c => c.dataset.part);
  $('#setupErr').hidden = true;
  await postJSON('/api/setup', {parts});
  watchSetup();
};
async function watchSetup() {
  $('.setup-progress').hidden = false; $('#setupGo').disabled = true;
  const names = {listen: 'listening files', voice: 'voices', tidy: 'tidy-up model'};
  for (;;) {
    const st = await api('/api/setup');
    const d = st.dl, pct = d.total ? Math.floor(d.done / d.total * 100) : 100;
    $('#setupBar').style.width = pct + '%';
    $('#setupNow').textContent = d.running ? `Downloading ${names[d.part] || ''}… ${gb(d.done)} of ${gb(d.total)} (${pct}%)` : '';
    if (!d.running) {
      $('#setupGo').disabled = false;
      if (d.error) { $('#setupErr').textContent = 'Something went wrong: ' + d.error + ' You can try again.'; $('#setupErr').hidden = false; return; }
      $('#setup').hidden = true; $('.setup-progress').hidden = true;
      await checkStatus(false); status('All set. Tap the mic and talk.', 'ok'); return;
    }
    await new Promise(r => setTimeout(r, 700));
  }
}

// ---------- keys ----------
document.addEventListener('keydown', e => {
  if (!$('#dialog').hidden || !$('#setup').hidden) return;
  if (e.ctrlKey && e.code === 'Space') { e.preventDefault(); rec ? stopRec() : startRec(); }
  else if (e.key === 'Escape') { if (rec) stopRec(true); else if (audio) stopPlay(); else $$('.panel').forEach(p => p.hidden = true); }
  else if (e.ctrlKey && e.shiftKey && e.code === 'KeyC') { e.preventDefault(); copyAll(); }
  else if (e.ctrlKey && e.shiftKey && e.code === 'KeyP') { e.preventDefault(); play(); }
});

// ---------- start ----------
(async () => {
  text.value = localStorage.getItem('ps.text') || ''; updateCount();
  try { settings = await api('/api/settings'); } catch { settings = {icon: 'B', palette: 'gmcat', live: false, level: 'clean', engine: 'local', listen: 'accurate', voice: 'female', speed: 1, theme: 'auto', words: ''}; }
  showSettings();
  await checkStatus(true);
  setInterval(() => fetch('/api/ping').catch(() => {}), 60000);
  text.focus(); text.setSelectionRange(text.value.length, text.value.length);
})();
