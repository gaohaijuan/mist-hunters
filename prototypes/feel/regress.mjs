// 样机输入回归（issue #18）。用法：node prototypes/feel/regress.mjs
// 需要本机 google-chrome；无窗口启动、跑完关掉。检查：双指不抢摇杆、按住数字键只选一张卡、冲刺距离 4.5。
import { spawn } from 'child_process';
import { mkdtempSync, rmSync } from 'fs';
import { tmpdir } from 'os';
import { join, dirname, resolve } from 'path';
import { fileURLToPath } from 'url';
const page = 'file://' + resolve(dirname(fileURLToPath(import.meta.url)), 'index.html');
const port = 9400 + Math.floor(Math.random() * 400), prof = mkdtempSync(join(tmpdir(), 'hb-regress-'));
const chrome = spawn('google-chrome', ['--headless=new', '--no-sandbox', '--disable-gpu', `--remote-debugging-port=${port}`, `--user-data-dir=${prof}`, '--window-size=1280,720', 'about:blank'], { stdio: 'ignore' });
const sleep = ms => new Promise(r => setTimeout(r, ms));
let ws, id = 0; const pend = {};
const send = (method, params = {}) => new Promise(r => { const i = ++id; pend[i] = r; ws.send(JSON.stringify({ id: i, method, params })); });
const ev = async expr => { const r = (await send('Runtime.evaluate', { expression: expr, returnByValue: true })).result; if (r.exceptionDetails) throw new Error(expr + ' -> ' + JSON.stringify(r.exceptionDetails.exception && r.exceptionDetails.exception.description)); return r.result.value; };
const results = []; const check = (name, ok, got) => { results.push(ok); console.log((ok ? 'PASS ' : 'FAIL ') + name + '  ' + JSON.stringify(got)); };
try {
  let tabs; for (let i = 0; i < 50; i++) { try { tabs = await (await fetch(`http://127.0.0.1:${port}/json`)).json(); break; } catch { await sleep(200); } }
  ws = new WebSocket(tabs.find(t => t.type === 'page').webSocketDebuggerUrl);
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id && pend[m.id]) { pend[m.id](m); delete pend[m.id]; } };
  await new Promise(r => ws.onopen = r);
  await send('Page.navigate', { url: page });
  for (let i = 0; i < 50 && !(await ev("typeof makeCards === 'function' && typeof P === 'object'")); i++) await sleep(200);   // 等页面脚本跑起来
  await ev('cards = null; pend = 0; P.inv = 99; 0');
  // 1. 双指
  const touch = (type, pts) => send('Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y, i]) => ({ x, y, id: i })) });
  await touch('touchStart', [[200, 500, 0]]); await touch('touchMove', [[300, 500, 0]]);
  const a = await ev('[P.mx, joy && joy.id]');
  await touch('touchStart', [[300, 500, 0], [900, 300, 1]]); await touch('touchMove', [[300, 500, 0], [800, 200, 1]]);
  const b = await ev('[P.mx, P.my]');
  await touch('touchEnd', [[800, 200, 1]]); await touch('touchMove', [[310, 500, 0]]);   // touchEnd 里列的是松开的那根手指
  const c = await ev('[P.mx, !!joy]');
  await touch('touchEnd', []); const d = await ev('[P.mx, !!joy]');
  check('第二指不抢摇杆', a[0] > 0.9 && b[0] > 0.9 && Math.abs(b[1]) < 0.01 && c[0] > 0.9 && c[1] && d[0] === 0 && !d[1], { a, b, c, d });
  // 2. 按住数字键
  const key = (type, auto) => send('Input.dispatchKeyEvent', { type, key: '1', code: 'Digit1', windowsVirtualKeyCode: 49, autoRepeat: !!auto });
  await ev('pend = 2; cards = makeCards(); 0');
  await key('keyDown'); await key('keyDown', true); await key('keyDown', true);
  const k1 = await ev('[pend, !!cards]'); await key('keyUp'); await key('keyDown'); await key('keyUp');
  const k2 = await ev('[pend, !!cards]');
  check('按住只选一张，松开再按选下一张', k1[0] === 1 && k1[1] && k2[0] === 0 && !k2[1], { k1, k2 });
  // 3. 冲刺距离
  const dist = await ev('cards = null; P.x = 0; P.y = 0; P.mx = P.my = 0; P.face = 1; P.dashT = 0; P.dashCd = 0; dash(); for (let i = 0; i < 30; i++) step(1 / 60); Math.hypot(P.x, P.y)');
  check('冲刺距离 4.5', Math.abs(dist - 4.5) < 1e-6, dist);
} finally { try { ws && ws.close(); } catch {} chrome.kill(); await sleep(300); rmSync(prof, { recursive: true, force: true }); }
const ok = results.length === 3 && results.every(Boolean); console.log(ok ? 'ALL PASS' : 'FAILED'); process.exit(ok ? 0 : 1);
