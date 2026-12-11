import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { extname } from 'node:path';
import { handleApi } from './worker.mjs';

const port = Number(process.env.PORT || 8774);
const origin = `http://127.0.0.1:${port}`;
const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'application/javascript',
  '.json': 'application/json', '.wasm': 'application/wasm', '.css': 'text/css',
  '.png': 'image/png', '.webp': 'image/webp', '.ttf': 'font/ttf',
  '.otf': 'font/otf', '.woff2': 'font/woff2',
};

async function serve(request) {
  const { pathname } = new URL(request.url);
  if (pathname.startsWith('/api/')) return handleApi(request, process.env);
  if (request.method !== 'GET' && request.method !== 'HEAD') return new Response(null, { status: 405 });
  const segments = pathname.split('/').filter(Boolean).map(decodeURIComponent);
  if (segments.some((part) => part === '.' || part === '..' || /[/\\:\0]/.test(part))) {
    return new Response(null, { status: 400 });
  }
  const ext = extname(segments.at(-1) || '');
  const relative = ext ? segments.map(encodeURIComponent).join('/') : 'index.html';
  try {
    const file = await readFile(new URL(`../build/web/${relative}`, import.meta.url));
    return new Response(request.method === 'HEAD' ? null : file, {
      headers: { 'Content-Type': types[ext || '.html'] || 'application/octet-stream', 'Cache-Control': 'no-cache' },
    });
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    return new Response(null, { status: 404 });
  }
}

createServer(async (incoming, outgoing) => {
  try {
    const url = new URL(incoming.url, origin);
    if (url.origin !== origin) { outgoing.writeHead(400).end(); return; }
    const method = incoming.method;
    const request = new Request(url, {
      method, headers: incoming.headers,
      ...(method === 'GET' || method === 'HEAD' ? {} : { body: incoming, duplex: 'half' }),
    });
    const response = await serve(request);
    response.headers.forEach((value, name) => {
      if (name !== 'set-cookie') outgoing.setHeader(name, value);
    });
    if (response.headers.has('set-cookie')) outgoing.setHeader('Set-Cookie', response.headers.getSetCookie());
    outgoing.writeHead(response.status).end(Buffer.from(await response.arrayBuffer()));
  } catch {
    outgoing.writeHead(500).end();
  }
}).listen(port, '127.0.0.1', () => console.log(`Where’s My Money is running at ${origin}`));
