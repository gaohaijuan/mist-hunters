// 输入（docs/01 第 2 节；照样机「输入」一节）：
// 手机：按住拖动 = 摇杆（按下的位置就是摇杆中心，跟手）；快速一划再松手 = 朝划的方向冲刺（0.22 秒内划出 1.2 u）；
//   已有手指在摇杆上时，别的手指只能按按钮，不抢摇杆（#18）；触控被系统取消（pointercancel）只清摇杆和兽栏按压，不冲刺、不招兵（#44）。
//   兽栏的卡：短按招募，长按（0.45 秒）剔除；电脑上右键剔除。
// 电脑：WASD / 方向键走位，空格 / Shift 冲刺，E 灯爆，1/2/3 选卡或招募，R 刷新，T 招几星，B 装备箱，G 凑对，X 剔除 / 屏蔽，U 用存着的升级，Esc / P 暂停。
// 切到后台自动暂停。用网页的 pointer / key 事件（网页包；以后出原生包时换成引擎的触摸事件）。
import { game, view } from 'cc';
import type { HordeGame } from './game';
import { PPU, hyp } from './kit';
import { audioOn } from './audio';
import { overBtns, pauseRows } from './popups';

const FLICK = { ms: 220, d: 1.2 };

export class Input {
  joy: { id: number; x: number; y: number; t0: number } | null = null;
  mx = 0; my = 0;
  private keys: Record<string, number> = {};
  flicks = 0;
  constructor(private G: HordeGame) {
    const cv = game.canvas as unknown as HTMLElement | null, W = globalThis as any;
    if (!cv || !W.addEventListener) return;
    cv.addEventListener('pointerdown', (e: PointerEvent) => this.down(e));
    cv.addEventListener('pointermove', (e: PointerEvent) => this.move(e));
    cv.addEventListener('pointerup', (e: PointerEvent) => this.up(e));
    cv.addEventListener('pointercancel', (e: PointerEvent) => this.cancel(e));
    cv.addEventListener('contextmenu', (e: Event) => e.preventDefault());
    W.addEventListener('keydown', (e: KeyboardEvent) => this.key(e, true));
    W.addEventListener('keyup', (e: KeyboardEvent) => this.key(e, false));
    W.document?.addEventListener('visibilitychange', () => { if (W.document.hidden && !G.run.over && !G.auto) { G.pause = true; this.clear(); } });
  }
  clear(): void { this.joy = null; this.mx = this.my = 0; }
  /** 屏幕像素 → 界面坐标（u，左上角原点）。SHOW_ALL：画面等比放进画布，可能左右或上下留边 */
  private toU(ev: { clientX: number; clientY: number }): { x: number; y: number } {
    const cv = game.canvas as unknown as HTMLElement, r = cv.getBoundingClientRect(), ds = view.getDesignResolutionSize();
    const s = Math.min(r.width / ds.width, r.height / ds.height), ox = (r.width - ds.width * s) / 2, oy = (r.height - ds.height * s) / 2;
    return { x: (ev.clientX - r.left - ox) / s / PPU, y: (ev.clientY - r.top - oy) / s / PPU };
  }
  private inB(k: string, p: { x: number; y: number }): boolean { const b = this.G.btn[k]; return !!b && p.x >= b[0] && p.x <= b[0] + b[2] && p.y >= b[1] && p.y <= b[1] + b[3]; }

  private down(ev: PointerEvent): void {
    audioOn(); const G = this.G, R = G.run, p = this.toU(ev), inB = (k: string) => this.inB(k, p);
    if (G.pause) { const rows = pauseRows(G).filter(r => !r.h); for (let i = 0; i < rows.length; i++) if (inB('p' + i)) { rows[i].fn!(); break; } return; }
    if (R.over) { const B = overBtns(G); for (let i = 0; i < B.length; i++) if (inB('o' + i)) { B[i].fn(); break; } return; }
    if (!R.evo && !R.cards && inB('pz')) { G.pause = true; this.clear(); return; }
    if (!R.evo && !R.cards && inB('lvb')) { R.openSaved(); return; }
    if (R.evo) {
      if (R.evo.kind === 'gear') { if (inB('er')) { G.gRefresh(); return; } if (inB('eb')) { G.toggleBan('g'); return; } }
      for (let i = 0; i < 3; i++) if (inB('e' + i)) { G.popPick(i); break; }
      return;
    }
    if (R.cards) {
      if (inB('cr')) { G.skRefresh(); return; } if (inB('cb')) { G.toggleBan('sk'); return; }
      for (let i = 0; i < 3; i++) if (inB('c' + i)) { G.choose(i); break; }
      return;
    }
    for (let i = 0; i < 3; i++) if (inB('s' + i)) { if (ev.button === 2) R.ban(i); else G.press = { i, id: ev.pointerId, t0: Date.now() }; return; }
    if (inB('sr')) { R.reroll(); return; } if (inB('adp')) { G.adPair(); return; } if (inB('gb')) { R.buyChest(); return; }
    if (inB('st')) { R.setTier(R.tier + 1 > R.tierMax() ? 0 : R.tier + 1); return; }
    if (inB('burst')) { R.burst(); return; } if (inB('dash')) { R.dash(); return; }
    if (this.joy) return;                                              // 已有手指在摇杆上：不抢
    this.joy = { id: ev.pointerId, x: p.x, y: p.y, t0: Date.now() };
    try { (game.canvas as unknown as HTMLElement).setPointerCapture(ev.pointerId); } catch { /* 有的浏览器不支持 */ }
  }
  private move(ev: PointerEvent): void {
    const J = this.joy; if (!J || ev.pointerId !== J.id) return; const p = this.toU(ev);
    let dx = (p.x - J.x) / 2.2, dy = (p.y - J.y) / 2.2; const l = hyp(dx, dy); if (l > 1) { dx /= l; dy /= l; } this.mx = dx; this.my = dy;
  }
  private up(ev: PointerEvent): void {
    const G = this.G, R = G.run;
    if (G.press && ev.pointerId === G.press.id) { const long = Date.now() - G.press.t0 >= 450, i = G.press.i; G.press = null; if (long) R.ban(i); else R.buy(i); }
    const J = this.joy;
    if (J && ev.pointerId === J.id) {
      const p = this.toU(ev), dx = p.x - J.x, dy = p.y - J.y, d = hyp(dx, dy);
      if (Date.now() - J.t0 < FLICK.ms && d > FLICK.d) { R.input.mx = dx / d; R.input.my = dy / d; R.dash(); this.flicks++; }   // 快速一划 = 朝那个方向冲刺
      this.clear();
    }
  }
  /** 触控被系统取消（#44）：只清摇杆和兽栏按压，不冲刺、不招兵、不剔除 */
  private cancel(ev: PointerEvent): void { const G = this.G; if (G.press && ev.pointerId === G.press.id) G.press = null; if (this.joy && ev.pointerId === this.joy.id) this.clear(); }

  private kb(): void { const k = this.keys; if (this.joy || this.G.auto) return; this.mx = (k.d || k.arrowright ? 1 : 0) - (k.a || k.arrowleft ? 1 : 0); this.my = (k.s || k.arrowdown ? 1 : 0) - (k.w || k.arrowup ? 1 : 0); }
  private key(e: KeyboardEvent, dn: boolean): void {
    const k = (e.key || '').toLowerCase(), G = this.G, R = G.run;
    if (!dn) { this.keys[k] = 0; this.kb(); return; }
    const first = !this.keys[k] && !e.repeat; this.keys[k] = 1; if (k === ' ') e.preventDefault(); if (!first) return;   // 按住时浏览器会重复发按键：只认第一下（#18）
    audioOn();
    if (k === 'escape' || k === 'p') { if (!R.over && !R.evo && !R.cards) { G.pause = !G.pause; this.clear(); } return; }
    if (G.pause) { const rows = pauseRows(G).filter(r => !r.h), i = k === 'enter' ? 0 : +k - 1; if (rows[i]) rows[i].fn!(); return; }
    if (k === 'u' && R.pend > 0 && !R.cards && !R.evo && !R.over) { R.openSaved(); return; }
    if (R.over) { const B = overBtns(G), i = k === 'enter' ? (R.lootPage ? B.length - 1 : 0) : +k - 1; if (B[i]) B[i].fn(); return; }
    if (R.evo) { if (R.evo.kind === 'gear' && k === 'r') G.gRefresh(); else if (R.evo.kind === 'gear' && k === 'x') G.toggleBan('g'); else if (k === '1' || k === '2' || (k === '3' && R.evo.opts.length > 2)) G.popPick(+k - 1); return; }
    if (R.cards) { if (k === 'r') G.skRefresh(); else if (k === 'x') G.toggleBan('sk'); else if (k === '1' || k === '2' || k === '3') G.choose(+k - 1); return; }
    if (k === '1' || k === '2' || k === '3') { if (G.banArm) { G.banArm = false; R.ban(+k - 1); } else R.buy(+k - 1); return; }
    if (k === 'r') { R.reroll(); return; } if (k === 'g') { G.adPair(); return; } if (k === 'b') { R.buyChest(); return; }
    if (k === 't') { R.setTier(R.tier + 1 > R.tierMax() ? 0 : R.tier + 1); return; } if (k === 'x') { G.banArm = !G.banArm; return; }
    if (k === ' ' || k === 'shift') { this.kb(); R.input.mx = this.mx; R.input.my = this.my; R.dash(); }
    else if (k === 'e' || k === 'q' || k === 'enter') R.burst();
    this.kb();
  }
}
