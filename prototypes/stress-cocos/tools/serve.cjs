// 用法：node serve.cjs <网页包目录> [端口，默认 8935]  只监听 127.0.0.1；真机用 adb reverse tcp:8935 tcp:8935 后在手机 Chrome 打开 http://127.0.0.1:8935/
const http = require('http'), fs = require('fs'), path = require('path');
const root = path.resolve(process.argv[2] || 'web-mobile'), port = +(process.argv[3] || 8935);
const types = { '.html': 'text/html', '.js': 'application/javascript', '.css': 'text/css', '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.wasm': 'application/wasm', '.bin': 'application/octet-stream', '.cconb': 'application/octet-stream' };
http.createServer((req, res) => {
  const u = decodeURIComponent(req.url.split('?')[0]);
  const f = path.join(root, u === '/' ? 'index.html' : u);
  if (!f.startsWith(root)) { res.writeHead(403); res.end(); return; }
  fs.readFile(f, (err, data) => {
    if (err) { res.writeHead(404); res.end('not found'); return; }
    res.writeHead(200, { 'Content-Type': types[path.extname(f)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
    res.end(data);
  });
}).listen(port, '127.0.0.1', () => console.log(`SERVE http://127.0.0.1:${port}/  ${root}`));
