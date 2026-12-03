// Screen-width tabs: show the matching pair inside the same group.
document.querySelectorAll('.tab').forEach((b) => b.addEventListener('click', () => {
  const g = b.dataset.group;
  document.querySelectorAll(`.tab[data-group="${g}"]`).forEach((t) => t.setAttribute('aria-pressed', String(t === b)));
  document.querySelectorAll(`.pair[data-group="${g}"]`).forEach((p) => { p.hidden = p.dataset.view !== b.dataset.view; });
}));
// Decisions: one line per item, remembered on this device, ready to copy into the chat.
const KEY = 'mf-approval-pack-v1';
const out = document.getElementById('decisions');
const NAMES = { batch1: 'Invisible fixes', repairs: 'Two button repairs', repairs2: 'Three more small repairs', hajj: 'Hajj page note', email: 'Email repair on the visa forms', golive: 'Go live' };
const label = (id) => NAMES[id] || id.toUpperCase();
function read() { try { return JSON.parse(localStorage.getItem(KEY) || '{}'); } catch (e) { return {}; } }
function write(s) { try { localStorage.setItem(KEY, JSON.stringify(s)); } catch (e) { /* private window: keep in memory only */ } }
const state = read();
function render() {
  if (!out) return; // nothing left to decide
  const lines = IDS.map((id) => `${label(id)}: ${state[id] || '(no answer yet)'}`);
  out.value = 'My decisions on the MavensFLY approval pack\n' + lines.join('\n');
}
IDS.forEach((id) => {
  document.querySelectorAll(`input[name="d-${id}"]`).forEach((r) => {
    if (state[id] === r.value) r.checked = true;
    r.addEventListener('change', () => { state[id] = r.value; write(state); render(); });
  });
});
render();
const copyBtn = document.getElementById('copy');
if (copyBtn) copyBtn.addEventListener('click', () => {
  const done = (msg) => { document.getElementById('copied').textContent = msg; };
  const fallback = () => { out.focus(); out.select(); done('Selected. Use Copy in your keyboard or menu.'); };
  if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(out.value).then(() => done('Copied. Paste it into the chat.'), fallback);
  else fallback();
});
