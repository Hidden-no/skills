import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';

const port = Number(process.env.PORT ?? 4310);
const memos = process.env.SEED === '1' ? ['牛乳を買う', '週報を書く'] : [];
const types = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css' };

createServer(async (req, res) => {
  const { pathname } = new URL(req.url, 'http://localhost');
  if (pathname === '/api/memos' && req.method === 'POST') {
    let body = '';
    for await (const chunk of req) body += chunk;
    memos.push(JSON.parse(body).text);
    res.writeHead(201).end();
    return;
  }
  if (pathname === '/api/memos') {
    res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify(memos));
    return;
  }
  const file = pathname === '/' ? '/index.html' : pathname;
  try {
    const data = await readFile(new URL(`./public${file}`, import.meta.url));
    res.writeHead(200, { 'content-type': `${types[file.slice(file.lastIndexOf('.'))]}; charset=utf-8` }).end(data);
  } catch {
    res.writeHead(404).end('not found');
  }
}).listen(port, () => console.log(`ready http://localhost:${port}`));
