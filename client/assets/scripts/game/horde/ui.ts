// 界面层的画法（照样机的 txt / txtF / pill / adPill / roundBtn / rrect）：一个「面」= 底板精灵 + 文字 + 前景图标，三层各合一次绘制。
// 坐标用 u，左上角是原点；按钮登记在 btn 表里，输入层按表点中。
import { Node } from 'cc';
import { Align, LabelLayer, SpriteLayer, VW, colA, hex, textW } from './kit';
import { t } from './env';

export type Btn = [number, number, number, number];

export class Plane {
  readonly bg: SpriteLayer; readonly tx: LabelLayer; readonly tc: LabelLayer; readonly fg: SpriteLayer;
  constructor(parent: Node, name: string, char: boolean, readonly btn: Record<string, Btn>, readonly touch: () => boolean) {
    this.bg = new SpriteLayer(parent, name + '_bg', true); this.tx = new LabelLayer(parent, name + '_tx', true, char);
    this.tc = char ? this.tx : new LabelLayer(parent, name + '_tc', true, true);   // 弹窗里成片的小字（结算表）走 CHAR，合成一次绘制
    this.fg = new SpriteLayer(parent, name + '_fg', true);
  }
  begin(): void { this.bg.begin(); this.tx.begin(); if (this.tc !== this.tx) this.tc.begin(); this.fg.begin(); }
  end(): void { this.bg.end(); this.tx.end(); if (this.tc !== this.tx) this.tc.end(); this.fg.end(); }
  /** 带深色描边的字 */
  txt(s: string, x: number, y: number, size: number, col: string, align: Align = 'center', alpha = 1, base = 0): void { this.tx.text(s, x, y, size, col, align, true, alpha, true, base); }
  /** 成片的小字（不加粗，同层合批） */
  txtC(s: string, x: number, y: number, size: number, col: string, align: Align = 'center', alpha = 1): void { this.tc.text(s, x, y, size, col, align, true, alpha); }
  /** 不描边的字：亮底按钮上的深色字用这个，描边会糊 */
  txtF(s: string, x: number, y: number, size: number, col: string, align: Align = 'center', alpha = 1): void { this.tx.text(s, x, y, size, col, align, false, alpha); }
  rect(x: number, y: number, w: number, h: number, col: string, a = 1, fg = false): void { (fg ? this.fg : this.bg).rect(x, y, w, h, colA(col, a)); }
  /** 圆角矩形：按圆角大小挑一张九宫格 */
  rr(x: number, y: number, w: number, h: number, r: number, col: string, a = 1, fg = false): void {
    const p = Math.min(r, Math.min(w, h) / 2) * 30, key = p >= 30 ? 'rr32' : p >= 17 ? 'rr18' : p >= 11 ? 'rr12' : 'rr6';
    (fg ? this.fg : this.bg).slice(key, x, y, w, h, colA(col, a));
  }
  /** 圆角描边 */
  rrl(x: number, y: number, w: number, h: number, col: string, a = 1, thick = false, fg = false): void { (fg ? this.fg : this.bg).slice(thick ? 'rl16' : 'rl12', x, y, w, h, colA(col, a)); }
  disc(cx: number, cy: number, r: number, col: string, a = 1, fg = false): void { (fg ? this.fg : this.bg).img('disc', cx, cy, r * 2.09, r * 2.09, colA(col, a)); }
  icon(key: string, cx: number, cy: number, s: number, col = '#ffffff', a = 1, ang = 0): void { this.fg.img(key, cx, cy, s, s, colA(col, a), ang); }
  /** 普通键：深色半透明胶囊 */
  pill(key: string, s: string, x: number, y: number, w: number, h = 1.5): void { this.rr(x, y, w, h, h / 2, 'rgba(20,24,44,0.62)'); this.txt(s, x + w / 2, y + h / 2 + 0.03, Math.min(0.78, (w - 0.4) / Math.max(1, textW(s, 1))), '#fff'); this.btn[key] = [x, y, w, h]; }
  /** 激励视频键：绿底，用完变灰 */
  adPill(key: string, s: string, x: number, y: number, w: number, h: number, on: boolean, sz = 0.74): void {
    this.rr(x, y, w, h, h / 2, on ? 'rgba(46,160,96,0.92)' : 'rgba(40,46,70,0.6)');
    this.txt(s, x + w / 2, y + h / 2 + 0.03, Math.min(sz, (w - 0.4) / Math.max(1, textW(s, 1))), on ? '#ffffff' : '#8a8fa8'); this.btn[key] = [x, y, w, h];
  }
  /** 键盘提示：手机上不显示（Dots #28） */
  kh(s: string): string { return this.touch() ? '' : s; }
  /** 角标 */
  badge(s: string, cx: number, y: number, size: number, col: string, txtCol = '#1a1408'): number { const w = textW(s, size) + 1.2; this.rr(cx - w / 2, y, w, size + 0.33, 0.2, col); this.txtF(s, cx, y + (size + 0.33) / 2, size, txtCol); return w; }
}

/** 说明太长时在中间的逗号处折成两行（照样机 subLines） */
export function subLines(str: string, maxW: number, size: number): string[] {
  if (textW(str, size) <= maxW) return [str];
  let best = -1; for (let i = 0; i < str.length; i++) if ('，、；·,;'.indexOf(str[i]) >= 0 && (best < 0 || Math.abs(i - str.length / 2) < Math.abs(best - str.length / 2))) best = i;
  const k = best >= 0 ? best + 1 : Math.ceil(str.length / 2); return [str.slice(0, k).trim(), str.slice(k).trim()];
}
/** 按宽度折行（中文按字，英文按词） */
export function wrapW(str: string, maxW: number, size: number): string[] {
  const out: string[] = []; let cur = '';
  const words = /[⺀-￿]/.test(str) ? Array.from(str) : str.split(/(\s+)/);
  for (const w of words) { if (textW(cur + w, size) > maxW && cur.trim()) { out.push(cur.trim()); cur = w.trimStart(); } else cur += w; }
  if (cur.trim()) out.push(cur.trim()); return out;
}
export function fmtTime(s: number): string { const m = Math.floor(s / 60), x = Math.floor(s % 60); return (m < 10 ? '0' : '') + m + ':' + (x < 10 ? '0' : '') + x; }
export function fmtMS(s: number): string { return Math.floor(s / 60) + ':' + ('0' + Math.floor(s % 60)).slice(-2); }
/** 大数：中文用「万 / 亿」，英文用 K / M（文案 ui.num.style） */
export function fmtN(v: number): string {
  if (t('ui.num.style') === 'k') return v >= 1e6 ? (v / 1e6).toFixed(1) + 'M' : v >= 1e4 ? (v / 1e3).toFixed(1) + 'K' : String(Math.round(v));
  return v >= 1e8 ? t('ui.num.yi', { v: (v / 1e8).toFixed(1) }) : v >= 1e4 ? t('ui.num.wan', { v: (v / 1e4).toFixed(1) }) : String(Math.round(v));
}
export { VW, hex };
