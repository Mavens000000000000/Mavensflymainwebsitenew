// Section switching: one section visible at a time, named in the address (#findings, #roadmap, #m-012 ...).
const VIEWS = ['summary', 'findings', 'roadmap', 'search', 'status', 'decisions', 'specialists'];
const IS_MID = /^m-\d{3}$/;
const $ = (id) => document.getElementById(id);
const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
// specialists write `code` in backticks; show it as code, everything else as plain text
const rich = (s) => esc(s).replace(/`([^`]+)`/g, '<code>$1</code>');

let DATA = null;
let pendingOpen = null;
const state = { sev: 'all', theme: 'all', st: 'all', q: '' };

function show(name) {
  VIEWS.forEach((v) => { const el = $('v-' + v); if (el) el.hidden = v !== name; });
  document.querySelectorAll('.view-tab').forEach((t) => {
    if (t.dataset.view === name) t.setAttribute('aria-current', 'page'); else t.removeAttribute('aria-current');
  });
}
function route(scroll) {
  const h = (location.hash || '#summary').slice(1).toLowerCase();
  if (IS_MID.test(h)) { show('findings'); openFinding(h); return; }
  show(VIEWS.includes(h) ? h : 'summary');
  if (scroll) window.scrollTo(0, 0);
}
window.addEventListener('hashchange', () => route(true));

// ---- findings ---------------------------------------------------------------
const SEV = ['Critical', 'High', 'Medium', 'Low', 'Enhancement'];
const KIND = { verified: 'Verified problem', recommendation: 'Recommendation', opportunity: 'Opportunity', 'needs-owner-data': 'Needs information from you' };
const EFFORT = { S: 'Small (under 2 hours)', M: 'Medium (half a day to a day)', L: 'Large (2 to 5 days)', XL: 'Very large (over a week)' };
const APPROVAL = {
  none: 'None to prepare it. Putting it on the live site still needs your say-so.',
  'owner-visual': 'Yes. It changes what visitors see, so you approve screenshots first.',
  'owner-content': 'Yes. It changes wording, prices, claims or adds pages.',
  'owner-account': 'Yes. It needs your Google, Cloudflare, Coolify, Firebase or other account.',
  'owner-decision': 'Yes. It is a business decision.',
};
function stateGroup(s) {
  const t = s.toLowerCase();
  if (t.startsWith('fixed') && t.includes('live since')) return 'live';
  if (t.startsWith('fixed')) return 'fixed';
  if (t.startsWith('partly')) return 'partly';
  if (t.startsWith('design proposal')) return 'proposal';
  return 'open';
}
const STATE_LABEL = { live: 'Fixed and live', fixed: 'Fixed, waiting for your go-ahead', partly: 'Partly fixed', proposal: 'Design proposal waiting for you', open: 'Not started' };
const STATE_PILL = { live: 'ok', fixed: 'ok', partly: 'info', proposal: 'info', open: '' };

function matches(m) {
  if (state.sev !== 'all' && m.severity !== state.sev) return false;
  if (state.theme !== 'all' && m.theme !== state.theme) return false;
  if (state.st !== 'all') {
    if (state.st === 'approval') { if (m.approval === 'none') return false; }
    else if (stateGroup(m.state) !== state.st) return false;
  }
  if (state.q) {
    const hay = (m.mid + ' ' + m.title + ' ' + m.affected + ' ' + m.theme + ' ' + m.current + ' ' + m.solution).toLowerCase();
    if (!state.q.toLowerCase().split(/\s+/).every((w) => hay.includes(w))) return false;
  }
  return true;
}
function bodyOf(m) {
  const d = document.createElement('div');
  d.className = 'fbody';
  const quotes = (m.quotes || []).map((q) => `<div class="quote"><small>${esc(q.where)}</small>${esc(q.text)}</div>`).join('');
  const rows = [
    ['Affected page or part', rich(m.affected)],
    ['Evidence', rich(m.evidence) + quotes],
    ['What happens today', rich(m.current)],
    ['Why it is a problem', rich(m.why)],
    ['Recommended fix', rich(m.solution)],
    ['Business benefit', rich(m.business)],
    ['Technical or search benefit', rich(m.technical)],
    ['Effort', esc(EFFORT[m.effort] || m.effort) + ' · where the fix lives: ' + esc(m.repo)],
    ['Your approval', esc(APPROVAL[m.approval] || m.approval)],
    ['State', esc(m.state)],
    ['Independent re-check', esc(m.recheck)],
  ];
  let h = '<dl>' + rows.map(([k, v]) => `<div><dt>${k}</dt><dd>${v}</dd></div>`).join('') + '</dl>';
  if (m.note) h += `<div class="ruling"><h4>Chief Auditor's ruling</h4><p>${rich(m.note)}</p></div>`;
  h += `<div><h4>Raised by</h4><ul class="merged">${m.members.map((x) => `<li><b>${esc(x.id)}</b> · ${esc(x.by)}: ${esc(x.title)}</li>`).join('')}</ul></div>`;
  d.innerHTML = h;
  return d;
}
function card(m) {
  const d = document.createElement('details');
  d.className = 'f';
  d.id = m.mid.toLowerCase();
  const g = stateGroup(m.state);
  d.innerHTML = `<summary><span class="f-top"><span class="pill ${m.severity.toLowerCase()}">${esc(m.severity)}</span><span class="fid">${esc(m.mid)}</span>` +
    (g !== 'open' ? `<span class="pill ${STATE_PILL[g]}">${esc(STATE_LABEL[g])}</span>` : '') +
    `<span class="f-open"><span class="more">Open</span><span class="less">Close</span></span></span>` +
    `<span class="ft">${esc(m.title)}</span>` +
    `<span class="fmeta">${esc(m.theme)} · ${esc(KIND[m.status] || m.status)} · <b>${m.approval === 'none' ? 'no approval needed to prepare' : 'needs your approval'}</b></span></summary>`;
  d.addEventListener('toggle', () => { if (d.open && !d.dataset.filled) { d.appendChild(bodyOf(m)); d.dataset.filled = '1'; } });
  return d;
}
function renderList() {
  const list = $('flist');
  list.textContent = '';
  const shown = DATA.masters.filter(matches);
  $('fcount').textContent = `Showing ${shown.length} of ${DATA.masters.length} findings`;
  if (!shown.length) {
    const e = document.createElement('div');
    e.className = 'empty';
    e.innerHTML = 'No finding matches those filters. <button type="button" class="btn" id="fclear2">Clear the filters</button>';
    list.appendChild(e);
    $('fclear2').addEventListener('click', clearFilters);
    return;
  }
  SEV.forEach((s) => {
    const group = shown.filter((m) => m.severity === s);
    if (!group.length) return;
    const h = document.createElement('h3');
    h.className = 'sev-head';
    h.textContent = `${s} priority (${group.length})`;
    list.appendChild(h);
    group.forEach((m) => list.appendChild(card(m)));
  });
  if (pendingOpen) { const p = pendingOpen; pendingOpen = null; openFinding(p); }
}
function clearFilters() {
  state.sev = 'all'; state.theme = 'all'; state.st = 'all'; state.q = '';
  $('f-theme').value = 'all'; $('f-state').value = 'all'; $('f-q').value = '';
  document.querySelectorAll('#f-sev .chip').forEach((c) => c.setAttribute('aria-pressed', String(c.dataset.sev === 'all')));
  renderList();
}
function openFinding(id) {
  if (!DATA) { pendingOpen = id; return; }
  let el = $(id);
  if (!el) { clearFilters(); el = $(id); }
  if (!el) return;
  el.open = true;
  el.scrollIntoView({ block: 'start' });
  window.scrollBy(0, -70);
}
function setupFilters() {
  const sev = $('f-sev');
  const mk = (key, label, n) => `<button type="button" class="chip" data-sev="${key}" aria-pressed="${key === 'all'}">${label} <span class="n">${n}</span></button>`;
  sev.innerHTML = mk('all', 'All', DATA.masters.length) + SEV.map((s) => mk(s, s, DATA.masters.filter((m) => m.severity === s).length)).join('');
  sev.addEventListener('click', (e) => {
    const b = e.target.closest('.chip'); if (!b) return;
    state.sev = b.dataset.sev;
    sev.querySelectorAll('.chip').forEach((c) => c.setAttribute('aria-pressed', String(c === b)));
    renderList();
  });
  const themes = [...new Set(DATA.masters.map((m) => m.theme))].sort();
  $('f-theme').innerHTML = '<option value="all">Every area</option>' + themes.map((t) => `<option value="${esc(t)}">${esc(t)} (${DATA.masters.filter((m) => m.theme === t).length})</option>`).join('');
  $('f-theme').addEventListener('change', (e) => { state.theme = e.target.value; renderList(); });
  const n = (g) => DATA.masters.filter((m) => stateGroup(m.state) === g).length;
  const opt = (g) => (n(g) ? `<option value="${g}">${STATE_LABEL[g]} (${n(g)})</option>` : '');
  $('f-state').innerHTML = `<option value="all">Any state</option><option value="open">Not started (${n('open')})</option>` + opt('live') + opt('fixed') + opt('partly') + opt('proposal') +
    `<option value="approval">Needs your approval (${DATA.masters.filter((m) => m.approval !== 'none').length})</option>`;
  $('f-state').addEventListener('change', (e) => { state.st = e.target.value; renderList(); });
  let t = null;
  $('f-q').addEventListener('input', (e) => { clearTimeout(t); t = setTimeout(() => { state.q = e.target.value.trim(); renderList(); }, 120); });
  $('f-clear').addEventListener('click', clearFilters);
}
function load() {
  $('flist').innerHTML = '<div class="empty" id="f-loading">Loading the findings…</div>';
  fetch('audit-data.json').then((r) => { if (!r.ok) throw new Error(String(r.status)); return r.json(); }).then((d) => {
    DATA = d;
    setupFilters();
    renderList();
  }).catch(() => {
    $('flist').innerHTML = '<div class="empty">The list of findings did not load. <button type="button" class="btn" id="f-retry">Try again</button></div>';
    $('f-retry').addEventListener('click', load);
  });
}
// links to a finding from anywhere on the page
document.addEventListener('click', (e) => {
  const a = e.target.closest('a[href^="#m-"]');
  if (!a) return;
  const id = a.getAttribute('href').slice(1).toLowerCase();
  if (location.hash.slice(1).toLowerCase() === id) { e.preventDefault(); show('findings'); openFinding(id); }
});
load();
route(false);
