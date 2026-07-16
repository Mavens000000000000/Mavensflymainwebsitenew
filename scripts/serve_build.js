// Tiny static server for build/web — instant preview of the release
// bundle without recompiling (flutter run takes ~10 min on this PC).
const http = require('http');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..', 'build', 'web');
const types = {
  '.html': 'text/html', '.js': 'application/javascript',
  '.css': 'text/css', '.png': 'image/png', '.jpg': 'image/jpeg',
  '.json': 'application/json', '.wasm': 'application/wasm',
  '.otf': 'font/otf', '.ttf': 'font/ttf', '.svg': 'image/svg+xml',
};

// Diagnostic: when scripts/probe.txt contains query flags (e.g. "s=0"),
// bare "/" requests are redirected to "/?<flags>" so the app boots with
// those layer switches — lets us bisect rendering bugs without touching
// the browser. Empty/missing file = no redirect.
const probeFile = path.join(__dirname, 'probe.txt');

http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]);
  if (p === '/' && !req.url.includes('?') && fs.existsSync(probeFile)) {
    const flags = fs.readFileSync(probeFile, 'utf8').trim();
    if (flags) {
      res.writeHead(302, {Location: '/?' + flags, 'Cache-Control': 'no-cache'});
      res.end();
      return;
    }
  }
  let file = path.join(root, p);
  if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
    file = path.join(root, 'index.html'); // SPA fallback
  }
  const ext = path.extname(file).toLowerCase();
  res.writeHead(200, {
    'Content-Type': types[ext] || 'application/octet-stream',
    'Cache-Control': 'no-cache',
  });
  fs.createReadStream(file).pipe(res);
}).listen(8321, () => console.log('serving build/web on 8321'));
