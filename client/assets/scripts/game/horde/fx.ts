// 打击反馈和特效的状态（docs/04 第 4、5 节；照样机 part / ring / sparks / floater / hitFx / react / removeDead ……）。
// 规则层每步推出画面事件（HordeEvent），这里把事件变成粒子、扩散环、飘字、电光、地上的印子，以及震屏、顿帧、慢动作、镜头推、白闪。
// 特效跟着模拟步走（顿帧、暂停时一起停），按固定 1/60 秒更新。
import type { Ally, HordeConfig, HordeEvent, Mob, Run, Shot } from '../../core/horde/index';
import { SET, t } from './env';
import { clamp, hyp, TAU } from './kit';
import { sfx } from './audio';

export interface Part { x: number; y: number; vx: number; vy: number; life: number; max: number; size: number; col: string; ty: number; g: number; rot: number; vr: number }
export interface RingFx { x: number; y: number; r0: number; r1: number; life: number; max: number; col: string; w: number }
export interface Float { x: number; y: number; txt: string; col: string; size: number; life: number; max: number; num: boolean }
export interface ArcFx { pts: number[]; col: string; life: number; max: number }
export interface LoopFx { pts: number[][]; col: string; life: number; max: number }
export interface Decal { x: number; y: number; r: number; col: string; life: number }
export interface Ghost { x: number; y: number; f: number; life: number; key: string }
/** 每只怪的画面状态：压扁、精英血条残影、血条显示时间 */
export interface MV { sq: number; lag: number; hold: number; barT: number }
export interface ShotV { tr: number[] }

export interface ViewCfg { mobH: Record<string, number>; mobFeet: number; heroH: number; frozen: string; far: string; stains: Record<string, string>; shotCol: Record<string, string>; shotR: Record<string, number> }

const TXT_COL: Record<string, [string, number, number]> = {   // 文字事件的颜色、字号、停留（照样机）
  'text.react.steam': ['#ffffff', 1.25, 0.8], 'text.react.shatter': ['#bff1ff', 1.25, 0.8], 'text.react.blaze': ['#ffb070', 1.25, 0.8],
  'text.tier2': ['#4cd964', 1.0, 1.4], 'text.tier3': ['#3a8bff', 1.0, 1.4], 'text.loot': ['#ffd77a', 1.0, 1.6], 'text.ad.pair': ['#7dffb0', 0.9, 1.0],
};

export class Fx {
  parts: Part[] = []; rings: RingFx[] = []; floats: Float[] = []; arcs: ArcFx[] = []; loops: LoopFx[] = []; decals: Decal[] = []; ghosts: Ghost[] = [];
  mv = new Map<Mob, MV>(); shots = new Map<Shot, ShotV>();
  // 镜头和全屏效果
  cam = { x: 0, y: 0 }; trauma = 0; punch = 0; freeze = 0; slowT = 0; slowS = 1; hurtA = 0; whiteFlash = 0;
  banner: { txt: string; t0: number } | null = null;
  // 主角
  hero = { lag: 1, hold: 0, bob: 0, cast: 0, dust: 0 };
  // 连杀
  combo = 0; comboT = 0; comboPop = 0; rk: number[] = []; annCd = 0;
  fxB = 26; frame = 0; seed = 12345;
  constructor(private R: Run, private C: HordeConfig, private V: ViewCfg) {}

  rnd(): number { this.seed = (this.seed * 16807) % 2147483647; return this.seed / 2147483647; }   // 画面用的随机数，不碰规则层的种子流
  rr(a: number, b: number): number { return a + (b - a) * this.rnd(); }
  part(x: number, y: number, vx: number, vy: number, life: number, size: number, col: string, ty: number, g = 0): void { if (this.parts.length > 520) return; this.parts.push({ x, y, vx, vy, life, max: life, size, col, ty, g, rot: this.rr(0, 6), vr: this.rr(-9, 9) }); }
  ring(x: number, y: number, r0: number, r1: number, life: number, col: string, w = 0.3): void { this.rings.push({ x, y, r0, r1, life, max: life, col, w }); }
  sparks(x: number, y: number, n: number, col: string, sp: number, life: number): void { for (let i = 0; i < n; i++) { const a = this.rr(0, TAU), v = this.rr(0.4, 1) * sp; this.part(x, y, Math.cos(a) * v, Math.sin(a) * v, this.rr(0.6, 1) * life, this.rr(0.25, 0.5), col, 1); } }
  floater(x: number, y: number, txt: string, col: string, size: number, life = 0.6): void {
    if (this.floats.length > 60 && size < 1.2) return;
    this.floats.push({ x: x + this.rr(-0.4, 0.4), y, txt, col, size, life, max: life, num: /^[-+]?\d+$/.test(txt) });
  }
  setBanner(txt: string): void { this.banner = { txt, t0: this.R.t }; }
  shake(a: number): void { this.trauma = Math.min(1, this.trauma + (SET.reduce ? a * 0.4 : a)); }
  zoom(a: number): void { if (!SET.reduce) this.punch = clamp(this.punch + a, 0, 0.09); }
  stop(s: number): void { this.freeze = Math.max(this.freeze, SET.reduce ? s * 0.5 : s); }
  decal(x: number, y: number, r: number, el: string): void { const d = { x, y, r: r * this.rr(1.1, 1.5), col: this.V.stains[el] || this.V.stains.none, life: 4.5 }; if (this.decals.length >= 110) this.decals[(this.rnd() * this.decals.length) | 0] = d; else this.decals.push(d); }
  mobV(e: Mob): MV { let v = this.mv.get(e); if (!v) { v = { sq: 0, lag: 1, hold: 0, barT: 0 }; this.mv.set(e, v); } return v; }
  mobName(id: string): string { return t('mob.' + id); }
  roleName(r: string): string { return t('role.' + r); }
  args(a?: Record<string, string | number>): Record<string, string | number> | undefined {   // 事件参数里的 id 换成名字
    if (!a) return a; const o: Record<string, string | number> = {};
    for (const k in a) o[k] = k === 'mob' ? this.mobName(String(a[k])) : k === 'role' ? this.roleName(String(a[k])) : a[k];
    return o;
  }

  /** 每个模拟步：取走规则层的事件 */
  handle(evs: HordeEvent[]): void {
    const R = this.R, P = R.P;
    for (const e of evs) {
      switch (e.k) {
        case 'hit': { const v = this.mobV(e.mob); v.sq = Math.max(v.sq, e.heavy ? 0.6 : 0.35); v.hold = 0.3; v.barT = 2.4; this.hitFx(e.x, e.y, e.el, e.ux, e.uy, e.heavy); break; }
        case 'num': this.floater(e.x, e.y, String(e.v), e.crit ? '#ffe14d' : '#ffffff', e.crit ? 1.35 : e.big ? 1.0 : 0.8); break;
        case 'kill': { this.combo++; this.comboT = 1.2; this.comboPop = 1; this.rk.push(R.t); const v = this.mobV(e.mob); v.barT = 0; break; }
        case 'gone': this.gone(e.mob); break;
        case 'react': this.react(e.kind, e.x, e.y); break;
        case 'fx': this.fx(e); break;
        case 'arc': this.arcs.push({ pts: e.pts, col: e.col, life: e.life, max: e.life }); break;
        case 'loop': {
          this.loops.push({ pts: e.pts, col: e.col, life: 0.5, max: 0.5 });
          let cx = 0, cy = 0; for (const p of e.pts) { cx += p[0]; cy += p[1]; } cx /= e.pts.length; cy /= e.pts.length;
          let ar = 0; for (let i = 0, j = e.pts.length - 1; i < e.pts.length; j = i++) ar += (e.pts[j][0] + e.pts[i][0]) * (e.pts[j][1] - e.pts[i][1]);
          this.ring(cx, cy, 0.5, Math.sqrt(Math.abs(ar) / 2 / Math.PI) * 1.3, 0.35, '#fffbe6', 0.5);
          if (e.n) this.floater(cx, cy - 1.5, t('ui.loopN', { n: e.n }), e.n >= 8 * R.N ? '#ffd04a' : '#fffbe6', Math.min(2.2, 1.1 + 0.04 * e.n), 0.9);
          break;
        }
        case 'decal': this.decal(e.x, e.y, e.r, e.el); break;
        case 'shake': this.shake(e.a); break;
        case 'stop': this.stop(e.s); break;
        case 'zoom': this.zoom(e.a); break;
        case 'slow': this.slowS = e.s; this.slowT = Math.max(this.slowT, e.d); break;
        case 'flash': this.whiteFlash = Math.max(this.whiteFlash, e.a); break;
        case 'sfx': sfx(e.id, e.a, this.combo, this.frame); break;
        case 'vib': if (SET.vib) { try { (globalThis as any).navigator?.vibrate?.(e.ms); } catch { /* 没有振动 */ } } break;
        case 'banner': this.setBanner(t('banner.' + e.key, this.args(e.args))); break;
        case 'text': this.text(e.key, e.x, e.y, e.args, e.col, e.size); break;
        case 'hurt': {
          const H = this.hero; H.hold = 0.35; this.hurtA = Math.min(1, this.hurtA + 0.22 + Math.min(0.5, e.d / P.max * 5));
          if (e.big) { for (let i = 0; i < 8; i++) { const a = this.rr(0, TAU), v = this.rr(4, 9); this.part(P.x, P.y - 0.9, Math.cos(a) * v, Math.sin(a) * v, this.rr(0.2, 0.35), this.rr(0.25, 0.4), '#ff5a6a', 1); } this.floater(P.x, P.y - 3, '-' + e.acc, '#ff6a5a', 1.05, 0.7); }
          break;
        }
        case 'heal': this.floater(e.x, e.y, '+' + Math.round(e.v), '#7dffb0', e.y < P.y - 2.5 ? 1.0 : 0.85, 0.7); break;
        case 'shot': this.shots.set(e.shot, { tr: [] }); break;
        case 'levelUp': this.ring(P.x, P.y, 0.6, 7, 0.4, '#ffe9a0', 0.7); this.sparks(P.x, P.y - 1, 10, '#ffe9a0', 12, 0.5); break;
        case 'card': this.cardText(e.card); break;
        case 'recruit': { const a = e.ally, col = this.C.army.star.col[a.star - 1]; this.ring(a.x, a.y, 0.3, 2.6, 0.3, col, 0.4); this.floater(a.x, a.y - a.r * 2.2, t('text.recruit', { mob: this.mobName(a.def.id), role: this.roleName(a.role) }), this.C.army.roles[a.role].c, 0.95, 0.8); break; }
        case 'merge': {
          const a = e.ally, col = this.C.army.star.col[a.star - 1], top = a.star === 5, sc = this.C.army.star.sc[a.star - 1];
          this.ring(a.x, a.y, 0.4, (top ? 8 : 3.2) * sc, top ? 0.6 : 0.35, col, top ? 1.2 : 0.6); this.sparks(a.x, a.y - 0.5, top ? 30 : 10, col, top ? 18 : 9, 0.5);
          if (e.lucky) this.floater(a.x, a.y - 3.4, t('text.lucky'), '#ffd04a', 1.3, 1.0);
          if (e.chain >= 2) this.floater(a.x, a.y - 4.2, t('text.chain', { n: e.chain }), '#ffe14d', 1.4 + 0.15 * e.chain, 0.9);
          break;
        }
        case 'reveal': { const a = e.ally, col = this.C.army.star.col[a.star - 1], top = a.star === 5; this.floater(a.x, a.y - a.r * 2.3, '★'.repeat(a.star) + ' ' + this.mobName(a.def.id) + '（' + this.roleName(a.role) + '）', col, top ? 2.0 : 1.2 + 0.1 * a.star, top ? 1.5 : 1.0); break; }
        case 'allyDown': { const a = e.ally; this.sparks(a.x, a.y - 0.5, 6 + 4 * a.star, this.C.army.star.col[a.star - 1], 8, 0.4); this.floater(a.x, a.y - a.r * 2, t('text.allyDown', { mob: this.mobName(a.def.id), n: e.rv }), '#ff8a7a', 0.75 + 0.06 * a.star, 0.9); break; }
        case 'allyBack': { const a = e.ally; this.ring(a.x, a.y, 0.3, 2.6, 0.3, '#c9ffe0', 0.5); this.floater(a.x, a.y - a.r * 2.2, t('text.allyBack', { mob: this.mobName(a.def.id) }), '#c9ffe0', 0.85, 0.8); break; }
        case 'sell': { const a = e.ally; this.floater(a.x, a.y - a.r * 2, t('text.sell', { mob: this.mobName(a.def.id), n: e.gold }), '#ffd04a', 0.9, 0.9); this.sparks(a.x, a.y - 0.5, 6, '#ffd04a', 6, 0.3); break; }
        case 'teleBoom': { const z = e.tele; this.ring(e.x, e.y, 0.6, z.sh === 'c' ? z.r! * 1.2 : z.sh === 'o' ? z.r2! : z.len! * 0.5, 0.35, '#ff5a3a', 1.2); this.sparks(e.x, e.y, 14, '#ff8a4a', 14, 0.45); break; }
        case 'deny': this.floater(P.x, P.y - 3, t('deny.' + e.key), e.key === 'armyFull' ? '#fffbe6' : '#ff8a7a', 0.9, 0.7); break;
        default: break;
      }
    }
  }

  private text(key: string, x: number, y: number, args: Record<string, string | number> | undefined, col?: string, size?: number): void {
    let a = this.args(args);
    if (key === 'text.loot' && args) {   // 带出局：部位名 + 炼星石
      const slot = String(args.slot || ''); a = { slot: slot ? t('loot.slot.' + slot) : '', stones: args.stones };
      const s = t(key, a).replace(/ 炼星石 ×0$/, '').replace(/ Star Stone ×0$/, '');
      this.floater(x, y, s, '#ffd77a', 1.0, 1.6); return;
    }
    if (key.startsWith('bossSkill.')) { this.floater(x, y, t(key), col || '#ff6a5a', 1.3, 1.0); return; }
    const d = TXT_COL[key] || [col || '#ffe9a0', size || 1.0, 0.9];
    this.floater(x, y, t(key, a), col || d[0], size || d[1], d[2]);
  }

  private cardText(c: import('../../core/horde/index').Card): void {   // 选完卡：主角头上飘一行（照样机 pickCard）
    const R = this.R, P = R.P, rar = this.C.skills.rarity;
    let s = '';
    if (c.gold) s = t('card.gold', { v: this.C.economy.cardGold });
    else if (c.st) s = t('hstat.' + c.st) + ' ' + t('hstat.' + c.st + '.desc');
    else if (c.nw) s = t('card.new') + ' ' + t('skill.' + c.id);
    else s = t('skill.' + c.id) + ' ' + (c.gains || []).map(g => gainTxt(this.C, g)).join('  ');
    this.floater(P.x, P.y - 3.2, s, c.r ? rar[c.r].c : '#ffe9a0', 1.15, 1.4);
  }

  private hitFx(x: number, y: number, el: string, ux: number, uy: number, heavy: boolean): void {   // 命中粒子：每系一个形状，沿受击方向喷；每帧有限额
    if (this.fxB-- <= 0) return; const a0 = Math.atan2(uy, ux), n = heavy ? 5 : 3, rr = (a: number, b: number) => this.rr(a, b);
    if (el === 'fire') { for (let i = 0; i < n; i++) { const a = a0 + rr(-0.6, 0.6), v = rr(6, 13); this.part(x, y, Math.cos(a) * v, Math.sin(a) * v - 2, rr(0.18, 0.3), rr(0.28, 0.45), i % 2 ? '#ffb84d' : '#ff7a1a', 1); } this.part(x, y, rr(-1, 1), -3.5, 0.26, 0.55, '#ff9a3c', 1); }
    else if (el === 'frost') { for (let i = 0; i < n; i++) { const a = a0 + rr(-0.7, 0.7), v = rr(5, 11); this.part(x, y, Math.cos(a) * v, Math.sin(a) * v - 3, rr(0.25, 0.4), rr(0.2, 0.34), i % 2 ? '#d9f7ff' : '#8fdcff', 0, 20); } }
    else if (el === 'storm') { for (let i = 0; i < n + 1; i++) { const a = a0 + rr(-0.35, 0.35), v = rr(12, 20); this.part(x, y, Math.cos(a) * v, Math.sin(a) * v, rr(0.1, 0.18), rr(0.16, 0.26), i % 2 ? '#ffffff' : '#d9c2ff', 1); } }
    else for (let i = 0; i < n; i++) { const a = a0 + rr(-0.5, 0.5), v = rr(6, 12); this.part(x, y, Math.cos(a) * v, Math.sin(a) * v, rr(0.14, 0.24), rr(0.2, 0.32), '#ffffff', 1); }
  }

  private gone(e: Mob): void {   // 死透了：同色碎屑沿受击方向飞出 + 一圈白环
    const d = e.def, big = d.boss ? 40 : d.elite ? 14 : 4;
    for (let i = 0; i < big; i++) { const a = this.rr(0, TAU), v = this.rr(3, 9) * (d.boss ? 1.6 : 1); this.part(e.x, e.y - e.r * 0.4, Math.cos(a) * v + e.dx * 7, Math.sin(a) * v + e.dy * 7 - 4, this.rr(0.35, 0.6), e.r * this.rr(0.22, 0.34), i % 3 ? (d.body || '#888888') : (d.dark || '#333333'), 0, 26); }
    if (this.fxB-- > 0) this.ring(e.x, e.y - e.r * 0.3, e.r * 0.5, e.r * 2.2, 0.2, '#ffffff', 0.2);
    this.mv.delete(e);
  }

  private react(k: string, x: number, y: number): void {
    if (k === 'steam') { this.ring(x, y, 0.5, 3.2, 0.3, '#f4fbff', 0.5); for (let i = 0; i < 7; i++) { const a = this.rr(0, TAU), v = this.rr(2, 6); this.part(x, y, Math.cos(a) * v, Math.sin(a) * v - 1.5, this.rr(0.4, 0.65), this.rr(0.6, 1), '#eef6ff', 1); } }
    else if (k === 'shatter') { this.ring(x, y, 0.5, 3.4, 0.25, '#bff1ff', 0.35); for (let i = 0; i < 6; i++) { const a = i / 6 * TAU + this.rr(-0.2, 0.2), v = this.rr(10, 15); this.part(x, y, Math.cos(a) * v, Math.sin(a) * v, this.rr(0.25, 0.4), this.rr(0.3, 0.45), '#d9f7ff', 0); } }
    else { this.part(x, y, 0, 0, 0.18, 5.5, '#ffb84d', 2); this.ring(x, y, 0.5, 2.8, 0.25, '#ffd08a', 0.6); this.sparks(x, y, 6, '#ff8a3c', 12, 0.35); }
  }

  private fx(e: Extract<HordeEvent, { k: 'fx' }>): void {
    const R = this.R, P = R.P, x = e.x, y = e.y, r = e.r || 0;
    switch (e.kind) {
      case 'muzzle': this.part(x, y, 0, 0, 0.1, 2.2, e.el === 'bolt' ? '#ffb84d' : e.el === 'spark' ? '#e6d8ff' : '#bff1ff', 2); this.hero.cast = 1; break;
      case 'boltBoom': this.part(x, y, 0, 0, 0.14, r > 2 ? 5.5 : 3, '#ffb84d', 2); this.ring(x, y, 0.4, r, 0.22, '#ffd08a', 0.45); break;
      case 'rainDrop': this.part(x, y, 0, 0, 0.16, 6.5, '#ffb84d', 2); this.ring(x, y, 0.5, r * 1.5, 0.25, '#ffd08a', 0.5); this.sparks(x, y, 5, '#ff8a3c', 12, 0.35); break;
      case 'flame': case 'nova': {
        const fire = e.kind === 'flame'; this.ring(x, y, 0.8, r * 1.04, 0.36, fire ? '#ff7a1a' : '#3cc8ff', 1.5); this.ring(x, y, 0.4, r * 0.86, 0.45, fire ? '#ffd24d' : '#bff1ff', 0.6); this.hero.cast = 1;
        for (let i = 0; i < 22; i++) { const a = i / 22 * TAU + this.rr(-0.1, 0.1), v = this.rr(2, 2.8) * r; this.part(x, y - 0.3, Math.cos(a) * v, Math.sin(a) * v, this.rr(0.25, 0.4), this.rr(0.4, 0.7), fire ? '#ff7a1a' : '#6fd8ff', 1); }
        break;
      }
      case 'rain': this.hero.cast = 1; break;
      case 'thunderWarn': this.ring(x, y, r * 0.3, r, 0.25, '#e6d8ff', 0.15); this.hero.cast = 1; break;
      case 'thunder': this.arcs.push({ pts: [x + this.rr(-2, 2), y - 18, x + this.rr(-1, 1), y - 9, x, y - 0.3], life: 0.18, max: 0.18, col: '#d9c2ff' }); this.part(x, y - 0.3, 0, 0, 0.14, 4.5, '#e6d8ff', 2); this.ring(x, y, 0.4, r * 1.3, 0.22, '#ffffff', 0.4); break;
      case 'shield': this.ring(x, y, 0.5, 2.4, 0.3, '#7dffb0', 0.5); break;
      case 'shieldBreak': this.ring(x, y, 1, 3.4, 0.25, '#7dffb0', 0.6); break;
      case 'shock': this.ring(x, y, 0.6, 6, 0.3, '#c9ffe0', 1.0); break;
      case 'mend': this.part(x, y, 0, -3, 0.5, 0.5, '#7dffb0', 1); break;
      case 'dash': { this.ring(x, y, 0.4, 2.6, 0.22, '#ffffff', 0.25); const ddx = Math.cos(e.ang || 0), ddy = Math.sin(e.ang || 0); for (let i = 0; i < 6; i++) this.part(x + this.rr(-0.4, 0.4), y + this.rr(-0.4, 0.4), -ddx * this.rr(3, 8), -ddy * this.rr(3, 8) - 1, this.rr(0.2, 0.35), this.rr(0.35, 0.6), '#f4ffe6', 1); break; }
      case 'revive': this.ring(x, y, 1, 12, 0.4, '#ffe9a0', 0.8); this.hero.lag = 1; break;
      case 'burst': this.ring(x, y, 1, 36, 0.6, '#ffe9a0', 1.6); this.ring(x, y, 0.5, 30, 0.75, '#ffffff', 0.5); for (let i = 0; i < 26; i++) { const a = i / 26 * TAU; this.part(x, y - 1, Math.cos(a) * 30, Math.sin(a) * 30, 0.5, 0.7, '#ffe9a0', 1); } break;
      case 'bossRage': this.ring(x, y, 1, 12, 0.5, '#ff3b2a', 1.4); this.sparks(x, y - r, 24, '#ff5a3a', 18, 0.6); this.floater(x, y - r * 2.6, t('text.rage'), '#ff3b2a', 1.6, 1.2); break;
      case 'bossDown': this.ring(x, y, 1, 16, 0.5, '#ffd34d', 0.9); this.sparks(x, y, 30, '#ffd34d', 22, 0.7); break;
      case 'eliteDown': this.ring(x, y, 0.8, 7, 0.35, '#ffd34d', 0.5); this.sparks(x, y, 12, '#ffd34d', 14, 0.5); break;
      case 'chest': this.ring(x, y, 0.4, 3.5, 0.35, '#ffd34d', 0.6); this.sparks(x, y - 0.5, 12, '#ffd34d', 10, 0.5); break;
      case 'pickup': { const K = this.C.economy.rune.kinds.find(q => q.k === e.el); this.ring(x, y, 0.4, 4, 0.35, e.el === 'magnet' ? '#ffd34d' : K ? K.c : '#ffffff', 0.7); break; }
      case 'ult.grove': this.ring(x, y, 1, 12, 0.5, '#7dffb0', 0.6); break;
      case 'ult.stomp': this.ring(x, y, 0.6, 6.5, 0.35, '#c9d6ff', 1.0); break;
      case 'ult.glacier': this.ring(x, y, 0.6, 7, 0.4, '#bff1ff', 0.9); break;
      case 'ult.storm': this.arcs.push({ pts: [x + this.rr(-2, 2), y - 16, x, y - 0.3], life: 0.18, max: 0.18, col: '#d9c2ff' }); break;
      case 'ult.breath': { const p = e.pts || [x, y, x, y]; for (let j = 0; j < 6; j++) this.part(p[0] + (p[2] - p[0]) * j / 6, p[1] + (p[3] - p[1]) * j / 6, this.rr(-1, 1), this.rr(-1, 1), 0.3, 1.0, '#ff8a3c', 2); this.part(x, y, 0, 0, 0.2, 6, '#ffb84d', 2); this.ring(x, y, 0.5, 4.5, 0.3, '#ffb84d', 0.7); break; }
      default: break;
    }
    void P;
  }

  /** 每个模拟步：粒子、环、字、印子的寿命，压扁和血条残影，连杀，镜头 */
  step(dt: number): void {
    const R = this.R, P = R.P, H = this.hero; this.frame++; this.fxB = SET.reduce ? 10 : 26;
    for (let i = 0; i < this.parts.length; i++) { const p = this.parts[i]; p.life -= dt; if (p.life <= 0) { this.parts[i] = this.parts[this.parts.length - 1]; this.parts.pop(); i--; continue; } p.x += p.vx * dt; p.y += p.vy * dt; p.vy += p.g * dt; if (p.ty === 1) { p.vx *= 0.92; p.vy *= 0.92; } p.rot += p.vr * dt; }
    for (const arr of [this.rings, this.floats, this.arcs, this.loops] as { life: number }[][]) for (let i = 0; i < arr.length; i++) { arr[i].life -= dt; if (arr[i].life <= 0) { arr.splice(i, 1); i--; } }
    for (const arr of [this.decals, this.ghosts] as { life: number }[][]) for (let i = 0; i < arr.length; i++) { arr[i].life -= dt; if (arr[i].life <= 0) { arr[i] = arr[arr.length - 1]; arr.pop(); i--; } }
    for (const [e, v] of this.mv) {
      v.sq = Math.max(0, v.sq - dt * 5); v.barT -= dt;
      const h = clamp(e.hp / e.max, 0, 1); if (v.lag <= h) v.lag = h; else if (v.hold > 0) v.hold -= dt; else v.lag = Math.max(h, v.lag - dt * Math.max(0.5, (v.lag - h) * 4));
      if (R.ents.indexOf(e) < 0 && this.frame % 60 === 0) this.mv.delete(e);
    }
    // 弹道拖尾：每 2 步记一个点；规则层删掉的弹不再画
    if (this.frame % 2 === 0) for (const s of R.shots) { const v = this.shots.get(s); if (v) { v.tr.push(s.x, s.y); if (v.tr.length > (s.ty === 3 ? 6 : 10)) v.tr.splice(0, 2); } }
    if (this.frame % 30 === 0) { const live = new Set(R.shots); for (const s of this.shots.keys()) if (!live.has(s)) this.shots.delete(s); }
    // 主角：走路晃动、尘土、施法弹大、冲刺残影、血条残影
    if (P.dashT > 0) this.ghosts.push({ x: P.x, y: P.y, f: P.face, life: 0.22, key: 'hero_run_w' });
    else if (P.moving) { H.bob += dt * 11; H.dust -= dt; if (H.dust <= 0) { H.dust = 0.14; this.part(P.x - R.input.mx * 0.5 + this.rr(-0.25, 0.25), P.y + 1.1, -R.input.mx * 1.2, -1, 0.3, 0.42, '#f4ffe6', 1); } }
    H.cast *= Math.exp(-14 * dt);
    { const h = clamp(P.hp / P.max, 0, 1); if (H.lag <= h) H.lag = h; else if (H.hold > 0) H.hold -= dt; else H.lag = Math.max(h, H.lag - dt * Math.max(0.5, (H.lag - h) * 4)); }
    // 连杀和播报（0.7 秒内杀 8×N 只「群灭」，16×N 只「屠戮」）
    this.comboT -= dt; if (this.comboT <= 0) this.combo = 0; this.comboPop = Math.max(0, this.comboPop - dt * 6);
    while (this.rk.length && R.t - this.rk[0] > 0.7) this.rk.shift();
    if (R.t >= this.annCd) { const n = this.rk.length; if (n >= 16 * R.N) { this.annCd = R.t + 5; this.floater(P.x, P.y - 4.8, t('ui.ann2', { n }), '#ff5a3a', 2.1, 1.1); this.zoom(0.06); sfx('ann', 0.8, 0, 0); } else if (n >= 8 * R.N) { this.annCd = R.t + 3; this.floater(P.x, P.y - 4.6, t('ui.ann1', { n }), '#ffd04a', 1.7, 0.9); sfx('ann', 1.2, 0, 0); } }
    if (P.hp / P.max < 0.3 && this.frame % 51 === 0) sfx('hb', undefined, 0, 0);
    this.trauma = Math.max(0, this.trauma - dt * 1.6); this.hurtA = Math.max(0, this.hurtA - dt * 2.2); this.whiteFlash -= dt; this.punch *= Math.exp(-9 * dt);
    const ck = 1 - Math.exp(-9 * dt); this.cam.x += (P.x - this.cam.x) * ck; this.cam.y += (P.y - this.cam.y) * ck;
  }
}

/** 词条加了多少，拼卡面文字：「伤害 +18%」「多发 +1」「烈焰圈 开启」 */
export function gainTxt(C: HordeConfig, g: { a: string; v: number; opened?: boolean }): string {
  const f = C.skills.affixes[g.a], n = t('affix.' + g.a);
  if (g.opened) return n + ' ' + t('affix.on');
  if (f && f.k === 'cnt') return n + ' +' + g.v;
  return n + ' +' + Math.round(g.v * 100) + '%';
}
/** 词条的一行说明（{v} 换成个数） */
export function gainDesc(C: HordeConfig, g: { a: string; v: number }): string { const f = C.skills.affixes[g.a]; return t('affix.' + g.a + '.desc', { v: f && f.k === 'cnt' ? g.v : '' }); }
export type { Ally };
export { hyp };
