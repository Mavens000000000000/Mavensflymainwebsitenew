/**
 * A Google Drive for the backup rigs: it keeps what it is sent, answers
 * what it holds, and can be told to fail. `fetch` stands in for the
 * server's own. A file in a shared folder is shared, as in the real one;
 * `deaf` is a Drive that takes a part and says it has nothing.
 */
import crypto from 'node:crypto';

export function fakeDrive() {
  const f = { files: new Map(), folders: new Map(), sessions: new Map(), n: 0, account: 'company@example.test', limit: 1000000000, usage: 10,
    full: false, deaf: false, dropAfter: Infinity, spoil: false, deleted: 0 };
  const json = (status, body, headers = {}) => new Response(body == null ? null : JSON.stringify(body), { status, headers });
  f.fetch = async (url, init = {}) => {
    const u = String(url);
    if ((init.method || 'GET') === 'DELETE') f.deleted++;
    if (u.includes('/token')) return json(200, { access_token: 'at', expires_in: 3600, refresh_token: 'rt' });
    if (u.includes('/about')) return json(200, { user: { emailAddress: f.account }, storageQuota: { limit: String(f.limit), usage: String(f.usage) } });
    if (u.includes('uploadType=resumable')) {
      if (f.full) return json(403, { error: { errors: [{ reason: 'storageQuotaExceeded' }] } });
      const id = `s${++f.n}`;
      f.sessions.set(id, { meta: JSON.parse(init.body), total: Number(init.headers['X-Upload-Content-Length']), buf: Buffer.alloc(0) });
      return new Response(null, { status: 200, headers: { location: `https://upload.test/${id}` } });
    }
    if (u.startsWith('https://upload.test/')) {
      const s = f.sessions.get(u.split('/').pop());
      const m = /bytes (\d+)-(\d+)\/(\d+)/.exec(init.headers['Content-Range']);
      if (f.deaf) return new Response(null, { status: 308 });
      if (m) {
        if (f.dropAfter-- <= 0) { f.dropAfter = Infinity; throw new Error('the line went dead'); }
        if (Number(m[1]) !== s.buf.length) return json(400, { error: { errors: [{ reason: 'badRange' }] } });
        s.buf = Buffer.concat([s.buf, Buffer.from(init.body)]);
      }
      if (s.buf.length === s.total) {
        // Asked again, it names the file it has.
        if (!s.id) { s.id = `file${++f.n}`; f.files.set(s.id, { ...s.meta, bytes: s.buf }); }
        return json(200, { id: s.id });
      }
      return new Response(null, { status: 308, headers: s.buf.length ? { range: `bytes=0-${s.buf.length - 1}` } : {} });
    }
    if (u.endsWith('/files?fields=id')) {
      const id = `folder${++f.n}`;
      f.folders.set(id, { ...JSON.parse(init.body), shared: false, trashed: false });
      return json(200, { id });
    }
    const id = decodeURIComponent((u.split('/files/')[1] || '').split('?')[0]);
    if (f.folders.has(id)) return json(200, { id, shared: f.folders.get(id).shared, trashed: f.folders.get(id).trashed });
    if (f.files.has(id)) {
      const { bytes: b, parents } = f.files.get(id);
      const { shared } = f.folders.get(parents[0]);
      return json(200, { id, size: String(b.length), shared, trashed: false, md5Checksum: f.spoil ? 'something-else' : crypto.createHash('md5').update(b).digest('hex') });
    }
    return json(404, { error: { errors: [{ reason: 'notFound' }] } });
  };
  return f;
}
