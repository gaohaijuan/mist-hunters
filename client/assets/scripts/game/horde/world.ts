// 世界层（照样机 draw()）：地面、巢穴、印子、首领预警区、火雨落区、光痕、经验宝石、怪、兵、主角、弹道、扩散环、粒子、伤害数字、飘字。
// 图层顺序（从下到上）：lg 地面精灵 → g1 地上的矢量 → le 实体精灵 → g2 电光和扩散环 → lf 粒子和数字 → tw 飘字。
// 怪按 y 排遮挡：每帧排好序后，第 i 次调用画第 i 只（节点顺序不动，只换图）。
import type { Ally, Mob } from '../../core/horde/index';
import type { HordeGame } from './game';
import { F, FI, clamp, colA, hex, hyp, outBack, PPU, TAU, VW, L } from './kit';

const WHITE = '#ffffff';

/** 怪的图名：m_<id>；兵和巢穴首领按体型倍数缩放 */
function mobKey(id: string): string { return 'm_' + id; }

export function drawWorld(G: HordeGame): void {
  const R = G.run, P = R.P, fx = G.fx, V = G.view, cam = fx.cam, t = R.t, frame = fx.frame;
  const lg = G.lg, le = G.le, lf = G.lf, g1 = G.g1, g2 = G.g2, tw = G.tw, VH = L.VH, AURA = G.cfg.mobs.aura;
  // 镜头：震屏（创伤值²）、旋转、往里推
  const tr = fx.trauma * fx.trauma, ox = (Math.sin(t * 91) + Math.sin(t * 57.3)) * 0.5 * tr * 0.45, oy = (Math.cos(t * 83) + Math.sin(t * 61.7)) * 0.5 * tr * 0.45;
  G.worldRoot.setPosition(ox * PPU, -oy * PPU); G.worldRoot.angle = -Math.sin(t * 71) * tr * 0.022 * 180 / Math.PI; const zs = 1 + fx.punch; G.worldRoot.setScale(zs, zs, 1);
  G.worldCam.setPosition(-cam.x * PPU, cam.y * PPU);
  lg.begin(); le.begin(); lf.begin(); tw.begin(); g1.clear(); g2.clear();
  const inView = (x: number, y: number, m: number) => Math.abs(x - cam.x) < VW / 2 + m && Math.abs(y - cam.y) < VH / 2 + m;

  // ---- 地面：14 u 一块的草地，铺满视野
  const T = 14, x0 = Math.floor((cam.x - VW / 2 - 2) / T), x1 = Math.floor((cam.x + VW / 2 + 2) / T), y0 = Math.floor((cam.y - VH / 2 - 2) / T), y1 = Math.floor((cam.y + VH / 2 + 2) / T);
  for (let i = x0; i <= x1; i++) for (let j = y0; j <= y1; j++) lg.img('tile', i * T + T / 2, j * T + T / 2, T + 0.04, T + 0.04, hex(WHITE));
  // 巢穴：地上一圈虚线，外圈是拴绳范围
  for (const Lr of R.lairs) { if (!inView(Lr.x, Lr.y, 14)) continue; const a = Lr.e ? 0.5 : 0.22; lg.img('dashring', Lr.x, Lr.y, 6.4, 6.4, colA('#ff9a3a', a)); const ls = G.cfg.bosses.lair.leash * 2; lg.img('dashring', Lr.x, Lr.y, ls, ls, colA('#ff9a3a', a * 0.4)); }
  // 符文、磁铁：地上发光的影子
  for (const q of R.pickups) { if (!inView(q.x, q.y, 3)) continue; lg.img('disc', q.x, q.y + 0.6, 2.0, 0.8, colA(pickCol(G, q.rune, q.mag), 0.35)); }
  // 怪死后的印子：留 3 秒，再用 1.5 秒淡掉
  for (const d of fx.decals) { if (!inView(d.x, d.y, 3)) continue; const w = d.r * 2.4; lg.img('stain', d.x, d.y, w, w * 0.62, colA(d.col, Math.min(1, d.life / 1.5) * 0.42)); }
  lg.end();

  // ---- g1：首领预警区（由里往外填满）、冲角兽蓄力带、火雨落区、光痕、圈爆
  for (const z of R.tele) {
    const k = clamp((t - z.t0) / z.w, 0, 1);
    teleFill(G, z, 1, '#ff3b2a', 0.16);
    teleShape(G, z, 1); g1.stroke('#ff6a4a', 0.8 + 0.2 * Math.sin(t * 20), 0.12);
    teleFill(G, z, k, '#ff3b2a', 0.22 + 0.25 * k);
  }
  for (const e of R.ents) {
    if (e.lw <= 0 || e.dead) continue; const k = 1 - e.lw / 0.5, Lg = 15 * 0.55, ux = e.lax, uy = e.lay, w = e.r * 0.9;
    quad(G, e.x, e.y, ux, uy, Lg, w); g1.fill('#ff4a3a', 0.16); quad(G, e.x, e.y, ux, uy, Lg * k, w); g1.fill('#ff4a3a', 0.3);
  }
  for (const z of R.zones) {
    for (const q of z.pools) { if (t >= q.end) continue; const k = clamp((q.end - t) / 0.4, 0, 1); g1.ellipse(q.x, q.y, q.r * 1.1, q.r * 0.62); g1.fill('#ff7a1a', 0.32 * k); g1.ellipse(q.x, q.y, q.r * 0.6, q.r * 0.34); g1.fill('#ffb84d', 0.3 * k); }
    if (z.br > 0) {
      const a = clamp((Math.min(z.end, t + 1.2) - t) / 1.2, 0, 1) * (z.falls.length ? 1 : 0.4);
      g1.circle(z.x, z.y, z.r); g1.fill('#5a2a12', 0.2 * a); g1.dashCircle(z.x, z.y, z.r, 0.7, 0.5); g1.stroke('#ff8a3c', 0.5 * a, 0.12);
      for (const f of z.falls) { if (t < f.at) continue; const k = clamp((t - f.at) / f.dur, 0, 1); g1.ellipse(f.x, f.y, 1.3 * k, 0.6 * k); g1.fill('#2a1408', 0.35 * k); }
    }
  }
  if (R.trail.length && P.skills.loop) {                               // 光痕：越旧越淡
    const Tl = G.cfg.skills.loop.t * (0.5 + 0.5 * P.skills.loop.du), pts = R.trail.concat([{ x: P.x, y: P.y, t }]);
    for (let pass = 0; pass < 2; pass++) for (let i = 1; i < pts.length; i++) { const a = pts[i - 1], b = pts[i], k = clamp(1 - (t - b.t) / Tl, 0, 1); g1.moveTo(a.x, a.y + 0.5); g1.lineTo(b.x, b.y + 0.5); g1.stroke(pass ? '#fffbe6' : '#ffc94d', (pass ? 0.9 : 0.42) * k, pass ? 0.16 : 0.6); }
  }
  for (const f of fx.loops) { const k = f.life / f.max; f.pts.forEach((p, i) => i ? g1.lineTo(p[0], p[1] + 0.5) : g1.moveTo(p[0], p[1] + 0.5)); g1.close(); g1.fill(f.col, 0.38 * k); f.pts.forEach((p, i) => i ? g1.lineTo(p[0], p[1] + 0.5) : g1.moveTo(p[0], p[1] + 0.5)); g1.close(); g1.stroke(WHITE, k, 0.3 + 0.3 * k); }

  // ---- le：实体
  le.img('glow', P.x, P.y, AURA * 2.2, AURA * 2.2, colA('#ffc860', 0.1));   // 提灯光圈里一层很淡的暖光
  for (const o of R.orbs) { if (!inView(o.x, o.y, 1)) continue; const s = 0.55 + Math.min(0.5, o.v * 0.05); le.img('gem', o.x, o.y, s * 0.8, s, hex(WHITE)); }
  // 怪：先画所有影子，再按 y 从上到下画
  const ents = G.sortE; ents.length = 0; for (const e of R.ents) if (inView(e.x, e.y, e.r * 3 + 2)) ents.push(e);
  ents.sort((a, b) => a.y - b.y);
  for (const e of ents) le.img('shadow', e.x, e.y + e.r * 0.8, e.r * 2.5, e.r * 1.0, hex(WHITE));
  for (const e of ents) drawMob(G, e, frame);
  for (const e of ents) {                                              // 精英、巢穴首领的血条：挨打才出现，2 秒没挨打淡出
    if (!e.def.elite || e.dead) continue; const v = fx.mv.get(e); if (!v || v.barT <= 0) continue;
    const w = e.r * 2.2, bx = e.x - w / 2, by = e.y - mobTop(G, e) - 0.5, al = Math.min(1, v.barT / 0.4);
    le.rect(bx - 0.07, by - 0.07, w + 0.14, 0.44, colA('#12101e', al)); le.rect(bx, by, w * v.lag, 0.3, colA('#ffe9c2', al)); le.rect(bx, by, w * clamp(e.hp / e.max, 0, 1), 0.3, colA('#ff4646', al));
  }
  for (const c of R.chests) { const b = Math.abs(Math.sin((t - c.t0) * 4)) * 0.3; le.img('shadow', c.x, c.y + 0.3, 2.2, 0.8, hex(WHITE)); le.img('chest', c.x, c.y - 0.45 - b, 1.9, 1.66, hex(WHITE)); }
  const allies = G.sortA; allies.length = 0; for (const a of R.allies) allies.push(a); allies.sort((a, b) => a.y - b.y);
  for (const a of allies) drawAlly(G, a);
  for (const e of ents) { if (e.burn > 0 && !e.dead) { const s = e.r * (1.0 + 0.15 * Math.sin(t * 14 + e.id)); le.img('glow', e.x, e.y - e.r * 0.6, s * 2, s * 2, colA('#ff8a3c', 0.3)); } }
  drawHero(G);
  le.img('mist', P.x, P.y, 64, 64, hex(WHITE));                        // 光圈外的蓝雾（不压黑）
  { const lx = P.x - P.face * 0.95, ly = P.y + 0.1; le.img('glow', lx, ly, 1.6, 1.6, colA('#ffc94d', 0.9)); }   // 提灯
  for (const q of R.pickups) {                                         // 符文、磁铁：发光的圆牌
    if (!inView(q.x, q.y, 2)) continue; const col = pickCol(G, q.rune, q.mag), bob = Math.sin((t - q.t0) * 4) * 0.25, y = q.y - 0.6 + bob;
    le.img('disc', q.x, y, 1.9, 1.9, hex(col)); le.img('disc', q.x, y, 1.62, 1.62, hex('#0b0d1c')); le.img(q.mag ? 'magnet' : runeIcon(q.rune), q.x, y, 1.3, 1.3, hex(WHITE));
  }
  for (const z of R.zones) for (const f of z.falls) { if (t < f.at) continue; const k = clamp((t - f.at) / f.dur, 0, 1), mx = f.x + (1 - k) * 5, my = f.y - (1 - k) * 15; le.img('glow', mx, my, 2.6, 2.6, colA('#ff8a3c', 1)); le.img('fireball', mx, my, 1.4, 1.4, hex(WHITE)); }
  for (const s of R.shots) {                                           // 弹道：拖尾 + 弹体
    if (!inView(s.x, s.y, 2)) continue; const col = V.shotCol[String(s.ty)] || '#ffffff', rs = (V.shotR[String(s.ty)] || 0.8) * (s.child ? 0.6 : 1), v = fx.shots.get(s);
    if (v) for (let j = 0; j < v.tr.length; j += 2) { const k = (j + 2) / (v.tr.length + 2), q = rs * k * 0.8; le.img('glow', v.tr[j], v.tr[j + 1], q * 2, q * 2, colA(col, k * 0.6)); }
    if (s.ty === 4) { le.img('glow', s.x, s.y, rs * 2, rs * 2, colA(col, 0.7)); le.img('iceshard', s.x, s.y, rs * 2.4, rs * 1.05, hex(WHITE), Math.atan2(s.vy, s.vx) * 180 / Math.PI); }
    else le.img(s.ty === 0 ? 'fireball' : s.ty === 3 ? 'sparkbolt' : s.ty === 2 ? 'ebullet' : 'abullet', s.x, s.y, rs * 2, rs * 2, hex(WHITE));
  }
  le.end();

  // ---- g2：光圈边的呼吸金线、电光、预警区虚线边（首领站在圈上也看得见）、狂暴红圈、扩散环、火雨的尾迹
  g2.circle(P.x, P.y, AURA); g2.stroke('#ffe9a0', 0.22 + 0.06 * Math.sin(t * 3), 0.16);
  for (const z of R.tele) { teleShape(G, z, 1, g2); g2.stroke('#ff6a4a', 0.55, 0.1); }
  if (R.boss && R.boss.rage && !R.boss.dead) { const b = R.boss; g2.circle(b.x, b.y - b.r * 0.6, b.r * 1.35); g2.stroke('#ff3b2a', 0.45 + 0.3 * Math.sin(t * 12), 0.28); }
  for (const z of R.zones) for (const f of z.falls) { if (t < f.at) continue; const k = clamp((t - f.at) / f.dur, 0, 1), mx = f.x + (1 - k) * 5, my = f.y - (1 - k) * 15; g2.moveTo(mx + 1.3, my - 3.9); g2.lineTo(mx, my); g2.stroke('#ffb84d', 0.55, 0.45); }
  let ds = frame * 7919 + 13; const dr = () => { ds = (ds * 1103515245 + 12345) & 0x7fffffff; return ds / 0x7fffffff - 0.5; };
  for (const a of fx.arcs) {
    const k = a.life / a.max;
    for (let pass = 0; pass < 2; pass++) {
      g2.moveTo(a.pts[0], a.pts[1]);
      for (let j = 2; j < a.pts.length; j += 2) { const xa = a.pts[j - 2], ya = a.pts[j - 1], xb = a.pts[j], yb = a.pts[j + 1]; for (let s = 1; s <= 4; s++) { const u = s / 4, jx = s < 4 ? dr() * 1.3 : 0, jy = s < 4 ? dr() * 1.3 : 0; g2.lineTo(xa + (xb - xa) * u + jx, ya + (yb - ya) * u + jy); } }
      g2.stroke(pass ? WHITE : a.col, (pass ? 1 : 0.6) * k, pass ? 0.12 : 0.42);
    }
  }
  for (const r of fx.rings) {
    const k = 1 - r.life / r.max, e = 1 - Math.pow(1 - k, 3), rad = r.r0 + (r.r1 - r.r0) * e, lw = r.w * (1 - k * 0.6);
    g2.circle(r.x, r.y, rad); g2.stroke(r.col, (1 - k) * 0.85, lw);
    if (r.w > 0.4) { g2.circle(r.x, r.y, rad + lw * 0.3); g2.stroke(WHITE, (1 - k) * 0.9, lw * 0.28); }
  }

  // ---- lf：光团粒子、碎屑、伤害数字
  for (const p of fx.parts) { if (p.ty === 0) continue; const k = p.life / p.max, s = p.ty === 2 ? p.size * (0.5 + 0.5 * (1 - k)) : p.size * k; lf.img('glow', p.x, p.y, s * 2, s * 2, colA(p.col, p.ty === 2 ? k : Math.min(1, k * 1.5))); }
  for (const p of fx.parts) { if (p.ty !== 0) continue; const k = p.life / p.max, s = p.size * (0.4 + 0.6 * k); lf.img('square', p.x, p.y, s, s, hex(p.col), p.rot * 180 / Math.PI); }
  for (const f of fx.floats) {
    const k = 1 - f.life / f.max, sc = f.size * (k < 0.18 ? outBack(k / 0.18, 3) : 1), al = k > 0.7 ? (1 - k) / 0.3 : 1, y = f.y - k * 1.6;
    if (f.num) numSprites(lf, f.txt, f.x, y, sc, f.col, al);
    else tw.text(f.txt, f.x, y, sc, f.col, 'center', true, al);
  }
  lf.end(); tw.end();
}

/** 用数字图拼一个数（伤害、受伤、回血） */
function numSprites(lf: HordeGame['lf'], s: string, x: number, y: number, size: number, col: string, al: number): void {
  const h = size * 40 / 34, w = h * 0.75, step = w * 0.78, x0 = x - step * (s.length - 1) / 2, c = colA(col, al);
  for (let i = 0; i < s.length; i++) { const ch = s[i]; lf.img(ch === '-' ? 'dminus' : ch === '+' ? 'dplus' : 'd' + ch, x0 + i * step, y, w, h, c); }
}

export function pickCol(G: HordeGame, rune: string | null, mag: boolean): string { if (mag) return '#ffd34d'; const K = G.cfg.economy.rune.kinds.find(q => q.k === rune); return K ? K.c : '#ffffff'; }
export function runeIcon(rune: string | null): string { return rune === 'spd' ? 'ic_haste' : rune === 'rage' ? 'ic_fire' : 'ic_heal'; }

/** 预警区形状：c 圆、o 环、l 长条（冲锋）、v 扇形（喷吐）；f = 填到几成 */
function teleShape(G: HordeGame, z: import('../../core/horde/index').Tele, f: number, g = G.g1): void {
  if (z.sh === 'c') g.circle(z.x, z.y, z.r! * f);
  else if (z.sh === 'o') { const ro = z.r1! + (z.r2! - z.r1!) * f; g.circle(z.x, z.y, ro); g.circle(z.x, z.y, z.r1!); }
  else if (z.sh === 'l') quad(G, z.x, z.y, z.ux!, z.uy!, z.len! * f, z.wid! / 2, g);
  else { g.moveTo(z.x, z.y); g.arc(z.x, z.y, z.len! * f, z.ang! - z.half!, z.ang! + z.half!); g.close(); }
}
/** 填预警区：环形用粗线画（Graphics 的填充不认洞） */
function teleFill(G: HordeGame, z: import('../../core/horde/index').Tele, f: number, col: string, a: number): void {
  if (z.sh === 'o') { const ro = z.r1! + (z.r2! - z.r1!) * f; if (ro - z.r1! < 0.05) return; G.g1.circle(z.x, z.y, (ro + z.r1!) / 2); G.g1.stroke(col, a, ro - z.r1!); return; }
  teleShape(G, z, f); G.g1.fill(col, a);
}
/** 从 (x, y) 沿 (ux, uy) 长 len、半宽 w 的长条 */
function quad(G: HordeGame, x: number, y: number, ux: number, uy: number, len: number, w: number, g = G.g1): void {
  const nx = -uy * w, ny = ux * w; g.moveTo(x + nx, y + ny); g.lineTo(x + ux * len + nx, y + uy * len + ny); g.lineTo(x + ux * len - nx, y + uy * len - ny); g.lineTo(x - nx, y - ny); g.close();
}

/** 怪本体显示多高（u） */
export function mobH(G: HordeGame, id: string, r: number, r0: number): number { return (G.view.mobH[id] || r0 * 2) * r / r0; }
function mobTop(G: HordeGame, e: Mob): number { return mobH(G, e.def.id, e.r, e.def.r) - G.view.mobFeet * e.r; }

function drawMob(G: HordeGame, e: Mob, frame: number): void {
  const R = G.run, P = R.P, V = G.view, fx = G.fx, le = G.le, t = R.t, v = fx.mv.get(e), sq = v ? v.sq : 0;
  const key = mobKey(e.def.id), wind = e.lw > 0, white = e.dead > 0 || e.flash > 0 || (wind && (frame >> 2) % 2 === 1);
  const fi = FI[key]; if (!fi) return;
  const hop = Math.abs(Math.sin(e.ph)), q = 0.09 * Math.sin(e.ph * 2), k = e.dead > 0 ? 1 - e.dead / 0.1 : 0;
  const sx = (1 + q) * (1 + 0.35 * k + 0.32 * sq), sy = (1 - 0.22 * k - 0.26 * sq - (wind ? 0.12 : 0)) / (1 + q);
  const H = mobH(G, e.def.id, e.r, e.def.r), sc = H / (fi.ch! / PPU), w = fi.w / PPU * sc * sx, h = fi.h / PPU * sc * sy, face = P.x > e.x ? -1 : 1;
  const x = e.x + (wind ? Math.sin(t * 70) * 0.07 : 0), y = e.y + V.mobFeet * e.r - hop * 0.22, ay = fi.pb! / fi.h;
  const col = white ? '#ffffff' : e.frz > 0 ? V.frozen : e.aura || e.def.boss ? '#ffffff' : V.far;
  le.img(white ? key + '_w' : key, x, y, w * face, h, hex(col), 0, 0.5, ay);
}

function drawAlly(G: HordeGame, a: Ally): void {
  const R = G.run, C = G.cfg, fx = G.fx, le = G.le, t = R.t, k = a.star - 1, col = C.army.star.col[k], rv = a.reveal > 0;
  let di = a.di;
  if (rv) { const m = t / 60, L0: number[] = []; for (let i = 0; i < C.mobs.nk; i++) if (C.mobs.defs[i].t0 <= m && R.banned.indexOf(i) < 0) L0.push(i); if (L0.length) di = L0[Math.floor(a.reveal / 0.08) % L0.length]; }
  const d = C.mobs.defs[di], key = mobKey(d.id), fi = FI[key]; if (!fi) return;
  const pop = a.pop > 0 ? Math.sin(a.pop / 0.35 * Math.PI) : 0, hop = Math.abs(Math.sin(a.ph)) + Math.max(0, pop) * 2.5;
  const ps = (rv ? Math.min(d.r, 1.2) * C.army.star.sc[k] / d.r : a.sc) * (1 + (a.pop > 0 ? 0.35 * a.pop / 0.35 : 0));
  const H = (G.view.mobH[d.id] || d.r * 2) * ps, sc = H / (fi.ch! / PPU), w = fi.w / PPU * sc, h = fi.h / PPU * sc, ay = fi.pb! / fi.h;
  const lx = a.tgt && a.lunge > 0 ? (a.tgt.x - a.x) * 0.15 * a.lunge / 0.14 : 0, ly = a.tgt && a.lunge > 0 ? (a.tgt.y - a.y) * 0.15 * a.lunge / 0.14 : 0;
  const x = a.x + lx, feet = a.y + G.view.mobFeet * a.r - hop * 0.22 + ly, face = a.face < 0 ? 1 : -1;
  le.img('shadow', a.x, a.y + a.r * 0.8, a.r * 2.5, a.r * 1.0, hex('#ffffff'));
  { const qg = a.r * (rv ? 2.4 : 1.8); le.img('glow', a.x, a.y - a.r * 0.4, qg * 2, qg * 2, colA(col, (0.4 + 0.06 * k) * (rv ? 1.6 : 1) * 0.6)); }   // 同色光托底
  le.img('ring', a.x, a.y + a.r * 0.75, a.r * 2.3, a.r * 0.95, colA(col, 0.9));   // 脚下的环（星级颜色）
  if (!rv) le.img(key + '_o', x, feet, w * face, h, hex(col), 0, 0.5, ay);   // 描边：星级颜色（敌人是深色描边）
  le.img(rv || a.flash > 0 ? key + '_w' : key, x, feet, w * face, h, colA('#ffffff', rv ? 0.75 : 1), 0, 0.5, ay);
  const top = feet - H - 0.05;
  if (!rv) {                                                           // 头顶：职责图标 + 星
    const s = 0.36 + 0.03 * a.star, n = a.star, sw = s * 1.15, x0 = a.x - (sw * (n + 1)) / 2 + sw / 2;
    le.img('role_' + a.role, x0, top - 0.55, s * 1.6, s * 1.6, hex('#ffffff'));
    for (let i = 0; i < n; i++) le.img('star', x0 + sw * (i + 1), top - 0.55, s * 1.25, s * 1.25, hex(col));
  }
  if (a.hp < a.max) { const w2 = a.r * 1.8, bx = a.x - w2 / 2, by = top - 0.05; le.rect(bx - 0.04, by - 0.04, w2 + 0.08, 0.26, hex('#12101e')); le.rect(bx, by, w2 * clamp(a.hp / a.max, 0, 1), 0.18, hex(col)); }
  void fx;
}

function drawHero(G: HordeGame): void {
  const R = G.run, P = R.P, fx = G.fx, le = G.le, H = fx.hero, t = R.t, V = G.view;
  le.img('glow', P.x, P.y + 1.15, 3.8, 1.7, colA('#ffc860', 0.55));    // 脚下暖色光盘
  for (const gh of fx.ghosts) { const fi = FI.hero_run_w, sc = V.heroH / (fi.ch! / PPU); le.img('hero_run_w', gh.x, gh.y + 1.25, fi.w / PPU * sc * (gh.f > 0 ? 1 : -1), fi.h / PPU * sc, colA('#9fe3ff', gh.life / 0.22 * 0.5), 0, 0.5, fi.pb! / fi.h); }
  le.img('shadow', P.x, P.y + 1.2, 2.2, 0.9, hex('#ffffff'));
  const b = P.moving ? Math.sin(H.bob) : Math.sin(t * 2.2) * 0.3, q = 0.05 * b, cp = 1 + 0.12 * H.cast;
  const key = H.cast > 0.3 ? 'hero_cast' : P.moving ? 'hero_run' : 'hero_idle', fi = FI[key], sc = V.heroH / (fi.ch! / PPU) * cp;
  const w = fi.w / PPU * sc * (1 + q) * (P.face > 0 ? 1 : -1), h = fi.h / PPU * sc / (1 + q), y = P.y + 1.25 - Math.abs(b) * 0.12, ay = fi.pb! / fi.h;
  const al = P.inv > 0 && (fx.frame >> 2) % 2 ? 0.5 : 1;
  if (P.flash <= 0) le.img(key + '_o', P.x, y, w, h, colA('#ffffff', al), 0, 0.5, ay);   // 白描边，怪堆里也找得到
  le.img(P.flash > 0 ? key + '_w' : key, P.x, y, w, h, colA('#ffffff', al), 0, 0.5, ay);
  // 血条（带白色残影）和护盾
  const bx = P.x - 1.2, by = P.y + 1.55, bw = 2.4, bh = 0.28, hr = clamp(P.hp / P.max, 0, 1);
  le.rect(bx - 0.07, by - 0.07, bw + 0.14, bh + 0.14, hex('#12101e')); le.rect(bx, by, bw * H.lag, bh, hex('#ffffff')); le.rect(bx, by, bw * hr, bh, hex(hr > 0.3 ? '#5fe07a' : '#ff5a4d'));
  if (P.sh > 0) { const k = clamp(P.sh / Math.max(1, P.shMax), 0, 1); le.rect(bx, by - 0.24, bw * k, 0.16, hex('#c9ffe0')); le.img('disc', P.x, P.y - 0.15, 3.1, 3.1, colA('#7dffb0', 0.12 + 0.18 * k)); le.img('ring', P.x, P.y - 0.15, 3.2, 3.2, colA('#c9ffe0', 0.5 + 0.3 * k)); }
  void F; void TAU; void hyp;
}
