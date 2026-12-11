import http from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../build/web');
const PORT = Number(process.env.GAMEVAULT_WEB_PORT || 8092);
const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.wasm': 'application/wasm',
  '.ttf': 'font/ttf',
};

http.createServer(async (req, res) => {
  let target;
  try {
    target = path.resolve(ROOT, `.${decodeURIComponent(new URL(req.url, 'http://localhost').pathname)}`);
    if (!target.startsWith(`${ROOT}${path.sep}`) && target !== path.join(ROOT, 'index.html')) {
      res.writeHead(403).end('Forbidden');
      return;
    }
    try {
      if (!(await stat(target)).isFile()) target = path.join(ROOT, 'index.html');
    } catch {
      target = path.join(ROOT, 'index.html');
    }
    const content = await readFile(target);
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(target)] || 'application/octet-stream' });
    res.end(content);
  } catch {
    res.writeHead(404).end('Not found');
  }
}).listen(PORT, '127.0.0.1', () => {
  console.log(`GameVault web escuchando en http://localhost:${PORT}`);
});
