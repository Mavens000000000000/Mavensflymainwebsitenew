// Screen-width tabs: show the matching pair inside the same group.
document.querySelectorAll('.tab').forEach((b) => b.addEventListener('click', () => {
  const g = b.dataset.group;
  document.querySelectorAll(`.tab[data-group="${g}"]`).forEach((t) => t.setAttribute('aria-pressed', String(t === b)));
  document.querySelectorAll(`.pair[data-group="${g}"]`).forEach((p) => { p.hidden = p.dataset.view !== b.dataset.view; });
}));
// Decisions and answers: one line per item, remembered on this device, ready to copy into the chat.
const KEY = 'mf-round2-pack-v1';
const out = document.getElementById('decisions');
function read() { try { return JSON.parse(localStorage.getItem(KEY) || '{}'); } catch (e) { return {}; } }
function write(s) { try { localStorage.setItem(KEY, JSON.stringify(s)); } catch (e) { /* private window: keep in memory only */ } }
const state = read();
state.d = state.d || {}; state.q = state.q || {};
function render() {
  if (!out) return; // nothing left to decide
  const lines = IDS.map((id) => `${NAMES[id]}: ${state.d[id] || '(no answer yet)'}`);
  QUESTIONS.forEach(([qid, label]) => { const v = (state.q[qid] || '').trim(); if (v) lines.push(`${label}: ${v}`); });
  const note = (state.q.note || '').trim();
  if (note) lines.push(`Note: ${note}`);
  out.value = 'My decisions on MavensFLY design round 2\n' + lines.join('\n');
}
IDS.forEach((id) => {
  document.querySelectorAll(`input[name="d-${id}"]`).forEach((r) => {
    if (state.d[id] === r.value) r.checked = true;
    r.addEventListener('change', () => { state.d[id] = r.value; write(state); render(); });
  });
});
QUESTIONS.map((q) => q[0]).concat(['note']).forEach((qid) => {
  const el = document.getElementById(qid);
  if (!el) return;
  if (state.q[qid]) el.value = state.q[qid];
  el.addEventListener('input', () => { state.q[qid] = el.value; write(state); render(); });
});
render();
const copyBtn = document.getElementById('copy');
if (copyBtn) copyBtn.addEventListener('click', () => {
  const done = (msg) => { document.getElementById('copied').textContent = msg; };
  const fallback = () => { out.focus(); out.select(); done('Selected. Use Copy in your keyboard or menu.'); };
  if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(out.value).then(() => done('Copied. Paste it into the chat.'), fallback);
  else fallback();
});
