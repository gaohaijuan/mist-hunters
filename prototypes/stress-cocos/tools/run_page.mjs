// 用法：node run_page.mjs <页面绝对路径>  无窗口 Chrome 打开页面，等标题变成 OK / ERR，打印 #o 的文字（ERR 时退出码 1）
import { spawn } from 'child_process'; import { mkdtempSync, rmSync } from 'fs'; import { tmpdir } from 'os'; import { join } from 'path';
const file = process.argv[2]; const port = 9650 + Math.floor(Math.random() * 100), prof = mkdtempSync(join(tmpdir(), 'hb-page-'));
const chrome = spawn('google-chrome', ['--headless=new', '--no-sandbox', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, 'about:blank'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms)); let ws, id = 0; const pend = {};
const send = (method, params = {}) => new Promise(r => { const i = ++id; pend[i] = r; ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async e => (await send('Runtime.evaluate', { expression: e, returnByValue: true })).result.result?.value;
let code = 0;
try {
  let tabs; for (let i = 0; i < 50; i++) { try { tabs = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); break; } catch { await sleep(200); } }
  ws = new WebSocket(tabs.find(t => t.type === 'page').webSocketDebuggerUrl);
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend[m.id]) { pend[m.id](m); delete pend[m.id]; } };
  await new Promise(r => ws.onopen = r);
  await send('Page.navigate', { url: 'file://' + file });
  let t = ''; for (let i = 0; i < 600 && !/^(OK|ERR)/.test(t = (await ev('document.title')) || ''); i++) await sleep(100);
  if (!t.startsWith('OK')) { console.error(t || '页面没跑完'); code = 1; } else process.stdout.write(await ev("document.getElementById('o').textContent"));
} finally { try { ws && ws.close(); } catch {} chrome.kill(); await sleep(300); rmSync(prof, { recursive: true, force: true }); }
process.exit(code);
