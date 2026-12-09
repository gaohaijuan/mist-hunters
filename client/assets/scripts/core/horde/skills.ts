// 主角技能、词条、升级选卡、灯爆、光圈、保命系（照样机「技能」「光圈」两节和 newSkill / applyAffix / makeCards / pickCard / levelUp / burst）
import type { El } from './config';
import type { AffixGain, Card, Mob, SkillState, TrailPt } from './types';
import type { Run } from './run';
import { heroMax, hit, raw } from './combat';
import { nearest } from './grid';

const TAU = Math.PI * 2, hyp = Math.hypot;

export function newSkill(R: Run, id: string, r: number): SkillState {
  return { id, lv: 1, dm: R.cfg.skills.rarityDm[r], cdm: 1, am: 1, du: 1, cdb: 0, bm: 1, lm: 1, n: { cap: 0, grab: 0, spread: 0, volley: 0, split: 0, pierce: 0, chains: 0, drops: 0, strikes: 0 }, on: {}, up: {}, cd: 0.4 };
}
function cloneSkill(s: SkillState): SkillState { return { ...s, n: { ...s.n }, on: { ...s.on }, up: { ...s.up } }; }

/** 词条加成（docs/02 第 5.3 节）：改 s，返回加了多少（界面拼卡面文字） */
export function applyAffix(R: Run, s: SkillState, a: string, r: number): AffixGain {
  const f = R.cfg.skills.affixes[a], MAG = R.cfg.skills.mag, u = s.up[a] || 0; s.up[a] = u + 1;
  if (f.k === 'pct') { const x = MAG.pct[r] / 100 / (1 + 0.5 * u); s.dm *= 1 + x; return { a, v: x }; }
  if (f.k === 'cd') { const x = MAG.cd[r] / 100 * (s.cdm - 0.2) / 0.8; s.cdm -= x; return { a, v: x }; }
  if (f.k === 'area') { const x = MAG.area[r] / 100 * (5 - s.am) / 4; s.am += x; return { a, v: x }; }
  if (f.k === 'dur') { const x = MAG.dur[r] / 100 * (6 - s.du) / 5; s.du += x; return { a, v: x }; }
  if (f.k === 'lpct') { const x = MAG.pct[r] / 100 / (1 + 0.5 * u); s.lm *= 1 + x; return { a, v: x }; }   // 旧版「忠诚」，现在没有技能用
  if (f.k === 'bpct') { const x = MAG.pct[r] / 100 / (1 + 0.5 * u); s.bm *= 1 + x; return { a, v: x }; }
  if (f.k === 'cdmg') { const x = MAG.cdmg[r] / 100 / (1 + 0.3 * u); s.cdb += x; return { a, v: x }; }
  if (f.k === 'cnt') { const v = Math.min(MAG.cnt[r], (f.max || 0) - (s.n[a] || 0)); s.n[a] = (s.n[a] || 0) + v; return { a, v: v * (f.mul || 1) }; }
  if (!s.on[a]) { s.on[a] = MAG.on0[r]; return { a, v: 0, opened: true }; }
  const x = MAG.on[r] / 100 / (1 + 0.5 * (u - 1)); s.on[a] *= 1 + x; return { a, v: x };
}
export function canUp(R: Run, s: SkillState, a: string): boolean {
  const f = R.cfg.skills.affixes[a];
  return f.k === 'cnt' ? (s.n[a] || 0) < (f.max || 0) : f.k === 'cd' ? s.cdm > 0.26 : f.k === 'lpct' ? false : true;
}
function afW(R: Run, s: SkillState, a: string): number { const f = R.cfg.skills.affixes[a]; return a === 'dmg' ? 1.2 : f.k === 'cnt' || f.k === 'cd' ? 1 : f.k === 'on' ? (s.on[a] ? 0.7 : 1.1) : 0.8; }

/** 按权重挑一个 */
export function wpick<T>(R: Run, list: T[], wf: (x: T) => number): T {
  let tot = 0; for (const x of list) tot += wf(x);
  let r = R.rnd() * tot; for (const x of list) { r -= wf(x); if (r <= 0) return x; }
  return list[list.length - 1];
}
/** 稀有度：等级越高好卡越多 */
export function rollRar(R: Run): number { const L = 1 + Math.min(0.01 * R.P.lv, 0.3); return wpick(R, [0, 1, 2, 3, 4], i => [60, 25 * L, 10 * L * L, 4 * L * L * L, L * L * L * L][i]); }

interface Cand { id?: string; nw?: number; st?: string; w: number; dup?: number }
/** 升级三选一（docs/02 第 5.1 节） */
export function makeCards(R: Run): Card[] {
  const P = R.P, SK = R.cfg.skills.skills, own = Object.keys(P.skills), cand: Cand[] = [], out: Card[] = [], per: Record<string, string[]> = {};
  if (own.length < R.cfg.skills.maxOwn) for (const id in SK) if (!P.skills[id] && !R.banSk.has('sk:' + id)) cand.push({ id, nw: 1, w: own.length < 3 ? 1.6 : 0.9 });
  for (const id of own) if (SK[id].af.some(a => canUp(R, P.skills[id], a))) { cand.push({ id, w: 1.3 }); cand.push({ id, w: 1.3, dup: 1 }); }
  const HS = R.cfg.hero.hstat; for (const k in HS) if ((P.st[k] || 0) < HS[k].max && !R.banSk.has('st:' + k)) cand.push({ st: k, w: 0.7 });   // 保命属性：一手最多一张同名
  while (out.length < 3 && cand.length) {
    const c = wpick(R, cand, x => x.dup && !per[x.id!] ? 0.0001 : x.w); cand.splice(cand.indexOf(c), 1); const r = rollRar(R);
    if (c.st) { out.push({ st: c.st, r: 1 }); continue; }
    if (c.nw) { out.push({ id: c.id, nw: 1, r }); continue; }
    const id = c.id!, s = P.skills[id], used = per[id] || (per[id] = []), pool = SK[id].af.filter(a => canUp(R, s, a) && used.indexOf(a) < 0 && !R.banSk.has('af:' + id + ':' + a));
    if (!pool.length) continue;
    const afs: string[] = []; for (let k = 0; k < (r === 4 ? 2 : 1) && pool.length; k++) { const a = wpick(R, pool, x => afW(R, s, x)); pool.splice(pool.indexOf(a), 1); afs.push(a); used.push(a); }
    const tmp = cloneSkill(s); out.push({ id, r, afs, gains: afs.map(a => applyAffix(R, tmp, a, r)) });
  }
  if (!out.length) out.push({ gold: 1, r: 0 });
  return out;
}

export function pickCard(R: Run, c: Card): void {
  const P = R.P;
  if (c.gold) { const g = R.cfg.economy.cardGold; R.gold += g; R.goldIn += g; }
  else if (c.st) { const q = P.max; P.st[c.st] = (P.st[c.st] || 0) + 1; P.max = heroMax(R); P.hp = Math.min(P.max, P.hp + P.max - q); }
  else if (c.nw) { P.skills[c.id!] = newSkill(R, c.id!, c.r); }
  else { const s = P.skills[c.id!]; for (const a of c.afs!) applyAffix(R, s, a, c.r); s.lv++; s.dm *= 1 + 0.04 / (1 + 0.125 * Math.max(0, s.lv - 2)); }
  R.ev({ k: 'card', card: c }); R.sfx('lvl');
}

export function levelUp(R: Run): void {
  const P = R.P, H = R.cfg.hero;
  P.lv++; P.max = heroMax(R); P.hp = Math.min(P.max, P.hp + H.lvHeal); P.dm = 1 + H.dmgLv * (P.lv - 1);
  if (R.driver) { const cs = makeCards(R); pickCard(R, cs[R.driver.pickCard(R, cs)]); }
  else { R.pend++; if (!R.cards && R.instant) R.cards = makeCards(R); }   // 设置里关掉「立即选卡」：升级先存着（run.saved），界面点「升级 ×n」再 run.openSaved()
  R.ev({ k: 'levelUp', lv: P.lv }); R.ev({ k: 'zoom', a: 0.025 });
  R.grid.near(P.x, P.y, 4.5, (e, dx, dy) => { if (e.def.boss || e.dead) return; const d = hyp(dx, dy) || 1; e.kx += dx / d * 16; e.ky += dy / d * 16; });   // 升级气浪：把贴身的怪推开（docs/01 第 5.3 节）
}

export function burstNeed(R: Run): number { const B = R.cfg.skills.burst; return (B.base + B.inc * R.burstN) * R.N; }
/** 灯爆：攒够击杀后清屏（首领 8%、精英 30%） */
export function burst(R: Run): void {
  if (R.charge < burstNeed(R)) return;
  const P = R.P; R.charge = 0; R.burstN++;
  R.ev({ k: 'stop', s: 0.09 }); R.ev({ k: 'shake', a: 0.85 }); R.ev({ k: 'zoom', a: 0.07 }); R.ev({ k: 'flash', a: 0.22 }); R.sfx('burst'); R.ev({ k: 'fx', kind: 'burst', x: P.x, y: P.y }); R.banner('burst');
  for (let i = 0; i < R.ents.length; i++) {
    const e = R.ents[i]; if (e.dead) continue; const dx = e.x - P.x, dy = e.y - P.y, d = hyp(dx, dy); if (d > 34) continue;
    R.later(d / 36 * 0.6, () => { if (e.def.boss) hit(R, e, e.max * 0.08 / P.dm, 'none', dx, dy, 0); else if (e.def.elite) hit(R, e, e.max * 0.3 / P.dm, 'none', dx, dy, 6); else raw(R, e, 1e9, dx / (d || 1), dy / (d || 1)); });
  }
  for (let i = 0; i < R.orbs.length; i++) R.orbs[i].mag = true;
}

/** 怪最多的地方（随机抽 12 只看身边 5 u 有几只） */
export function cluster(R: Run): Mob | null {
  let best: Mob | null = null, bs = 2; const P = R.P;
  for (let i = 0; i < 12 && R.ents.length; i++) {
    const e = R.ents[(R.rnd() * R.ents.length) | 0]; if (e.dead || Math.abs(e.x - P.x) > R.VW / 2 || Math.abs(e.y - P.y) > R.VH / 2) continue;
    let c = 0; R.grid.near(e.x, e.y, 5, () => c++); if (c > bs) { bs = c; best = e; }
  }
  return best;
}

function shoot(R: Run, id: string, s: SkillState, tx: number, ty: number, e: Mob): void {   // 弹道类：多发成扇形，带分裂、穿透参数
  const n = 1 + s.n.spread, base = Math.atan2(e.y - 0.5 - ty, e.x - tx), dmg = R.cfg.skills.skills[id].dmg * 1.4 * s.dm * Math.pow(0.92, s.n.spread);
  for (let i = 0; i < n; i++) {
    const a = base + (i - (n - 1) / 2) * 0.21, cx = Math.cos(a), cy = Math.sin(a);
    const sh = id === 'bolt' ? { ty: 0, x: tx, y: ty, vx: cx * 26, vy: cy * 26, life: 1.3, dmg, split: s.n.split, cdb: s.cdb }
      : id === 'spark' ? { ty: 3, x: tx, y: ty, vx: cx * 40, vy: cy * 40, life: 0.85, dmg, split: s.n.split, cdb: s.cdb }
      : { ty: 4, x: tx, y: ty, vx: cx * 22, vy: cy * 22, life: 1.5, dmg, pierce: 2 + s.n.pierce, hits: [] as Mob[], chill: s.du };
    R.shots.push(sh); R.ev({ k: 'shot', shot: sh });
  }
  R.ev({ k: 'fx', kind: 'muzzle', x: tx, y: ty, el: id });
}
function zapPath(R: Run, from: Mob, n: number, reach: number, used: Mob[]): Mob[] { const list: Mob[] = []; let e = from; for (let j = 0; j < n; j++) { const o = nearest(R.ents, e.x, e.y, reach, used); if (!o) break; used.push(o); list.push(o); e = o; } return list; }
/** 一条电光：逐个跳，每跳 35 毫秒 */
export function zap(R: Run, list: Mob[], fx: number, fy: number, dmg: number, delay0: number): void {
  const pts = [fx, fy]; for (const o of list) pts.push(o.x, o.y - 0.4); R.ev({ k: 'arc', pts, col: '#d9c2ff', life: 0.2 });
  list.forEach((o, k) => R.later(delay0 + 0.035 * k, () => { const px = k ? list[k - 1].x : fx, py = k ? list[k - 1].y : fy; hit(R, o, dmg, 'storm', o.x - px, o.y - py, 3); }));
}

/** 放一次技能，返回放没放出去（没放出去 0.2 秒后再试） */
export function cast(R: Run, id: string, s: SkillState): boolean {
  const P = R.P, def = R.cfg.skills.skills[id];
  if (id === 'loop' || id === 'haste') return false;                  // 光圈靠走位（trailStep）；疾跑是被动
  if (id === 'shield') { P.shMax = P.max * 0.2 * s.dm; P.sh = P.shMax; R.ev({ k: 'fx', kind: 'shield', x: P.x, y: P.y - 0.8 }); return true; }   // 护盾：生命上限 20%，不叠加，到点刷新
  if (id === 'heal') {
    if (P.hp > P.max * 0.85) return false; const v = P.max * 0.12 * s.dm; P.hp = Math.min(P.max, P.hp + v); R.ev({ k: 'heal', x: P.x, y: P.y - 2.6, v });
    if (s.on.hot) { P.hotT = 4; P.hotV = P.max * 0.02 * s.on.hot; }
    if (s.on.mend) for (const a of R.allies) if (a.hp > 0 && hyp(a.x - P.x, a.y - P.y) < 9) { a.hp = Math.min(a.max, a.hp + a.max * 0.12 * s.dm * Math.min(1.5, s.on.mend)); R.ev({ k: 'fx', kind: 'mend', x: a.x, y: a.y - a.r }); }
    R.sfx('pick'); return true;
  }
  const tx = P.x + P.face * 0.95, ty = P.y - 2.0;
  if (id === 'bolt' || id === 'spark' || id === 'frost') {
    const e = nearest(R.ents, P.x, P.y, 30); if (!e) return false; shoot(R, id, s, tx, ty, e);
    for (let v = 1; v <= s.n.volley; v++) R.later(0.1 * v, () => { const e2 = nearest(R.ents, P.x, P.y, 30); if (e2) shoot(R, id, s, P.x + P.face * 0.95, P.y - 2.0, e2); });   // 连发
    if (id === 'spark') R.sfx('zap'); return true;
  }
  if (id === 'chain') {
    const first = nearest(R.ents, P.x, P.y, 26); if (!first) return false; const used = [first], dmg = def.dmg * 1.4 * s.dm, reach = 12 * s.am;
    const main = [first].concat(zapPath(R, first, 4 + s.n.chains, reach, used)); zap(R, main, tx, ty, dmg, 0);
    if (s.on.fork) for (let k = 0; k < main.length; k++) if (R.rnd() < 0.15 * s.on.fork) { const br = zapPath(R, main[k], 2, reach, used); if (br.length) zap(R, br, main[k].x, main[k].y - 0.4, dmg, 0.035 * (k + 1)); }   // 分叉
    R.sfx('zap'); return true;
  }
  if (id === 'nova' || id === 'flame') {
    const fire = id === 'flame', Rr = 10 * s.am; let c = 0; R.grid.near(P.x, P.y, Rr * 0.8, () => c++); if (c < (fire ? 4 : 3)) return false;
    R.ev({ k: 'fx', kind: id, x: P.x, y: P.y, r: Rr }); R.ev({ k: 'shake', a: fire ? 0.14 : 0.07 }); R.ev({ k: 'zoom', a: fire ? 0.03 : 0.015 }); R.sfx(fire ? 'boom' : 'ice');
    const dmg = def.dmg * 1.4 * def.tc * s.dm;
    R.grid.near(P.x, P.y, Rr, (e, dx, dy) => { const d = hyp(dx, dy); R.later(d / Rr * 0.3, () => fire ? hit(R, e, dmg, 'fire', dx, dy, 12 * s.du, 0, true) : hit(R, e, dmg, 'frost', dx, dy, 1.5, 0, false, { freeze: 2 * s.du })); });
    return true;
  }
  if (id === 'rain') {                                                // 一次只落一波
    const e = cluster(R) || nearest(R.ents, P.x, P.y, 26); if (!e) return false; const Rr = 8 * s.am, cnt = 6 + s.n.drops;
    const z = { x: e.x, y: e.y, r: Rr, br: 2.2 * Math.sqrt(s.am), dmg: def.dmg * 1.4 * def.tc * s.dm, falls: [] as { x: number; y: number; at: number; dur: number }[], pools: [], hits: new Map<Mob, number>(), molten: s.on.molten || 0, end: R.t + 0.3 + cnt * 0.08 + 0.6 };
    for (let j = 0; j < cnt; j++) { const a = R.rr(0, TAU), d = Math.sqrt(R.rnd()) * Rr * 0.85; z.falls.push({ x: e.x + Math.cos(a) * d, y: e.y + Math.sin(a) * d, at: R.t + j * 0.08, dur: 0.3 }); }
    R.zones.push(z); R.ev({ k: 'fx', kind: 'rain', x: z.x, y: z.y, r: Rr }); return true;
  }
  if (id === 'thunder') {
    const cand: Mob[] = []; for (let i = 0; i < R.ents.length; i++) { const e = R.ents[i]; if (!e.dead && Math.abs(e.x - P.x) < R.VW / 2 && Math.abs(e.y - P.y) < R.VH / 2) cand.push(e); } if (!cand.length) return false;
    const Rr = 2 * s.am, dmg = def.dmg * 1.4 * s.dm, n = 3 + s.n.strikes; cand.sort((a, b) => (Number(a.shk > 0) - Number(b.shk > 0)) || R.rnd() - 0.5);
    for (let k = 0; k < Math.min(n, cand.length); k++) {
      const e = cand[k], x = e.x, y = e.y; R.ev({ k: 'fx', kind: 'thunderWarn', x, y, r: Rr });   // 0.25 秒预警
      R.later(0.25 + k * 0.06, () => { R.ev({ k: 'fx', kind: 'thunder', x, y, r: Rr }); R.ev({ k: 'shake', a: 0.03 }); R.sfx('zap'); R.grid.near(x, y, Rr, (o, dx, dy) => hit(R, o, dmg, 'storm', dx, dy, 2)); });
    }
    return true;
  }
  return false;
}

/** 保命系每帧：持续回血、冲刺加速计时、冲撞 */
export function guardStep(R: Run, dt: number): void {
  const P = R.P;
  if (P.hotT > 0) { P.hotT -= dt; P.hp = Math.min(P.max, P.hp + P.hotV * dt); }
  P.rushT -= dt; const h = P.skills.haste;
  if (h && h.on.ram && P.dashT > 0) R.grid.near(P.x, P.y, 1.8, (e, dx, dy) => { if (R.t - (e.ramT || -9) > 0.4) { e.ramT = R.t; hit(R, e, 40 * h.on.ram, 'none', dx || P.ddx, dy || P.ddy, 14, 0, true); } });
}

// ---------- 光圈（docs/06 第 3 节）：光痕留 t 秒；新的一段和旧光痕相交就成圈，圈里全炸
export function trailLen(R: Run): number { const s = R.P.skills.loop; return s ? R.cfg.skills.loop.t * (0.5 + 0.5 * s.du) : 0; }
function segX(ax: number, ay: number, bx: number, by: number, cx: number, cy: number, dx: number, dy: number): number[] | null {
  const r1x = bx - ax, r1y = by - ay, r2x = dx - cx, r2y = dy - cy, den = r1x * r2y - r1y * r2x; if (Math.abs(den) < 1e-9) return null;
  const u = ((cx - ax) * r2y - (cy - ay) * r2x) / den, v = ((cx - ax) * r1y - (cy - ay) * r1x) / den;
  return u >= 0 && u <= 1 && v >= 0 && v <= 1 ? [ax + r1x * u, ay + r1y * u] : null;
}
function polyArea(p: { x: number; y: number }[]): number { let a = 0; for (let i = 0, j = p.length - 1; i < p.length; j = i++) a += (p[j].x + p[i].x) * (p[j].y - p[i].y); return Math.abs(a) / 2; }
function inPoly(p: { x: number; y: number }[], x: number, y: number): boolean { let c = false; for (let i = 0, j = p.length - 1; i < p.length; j = i++) { const a = p[i], b = p[j]; if ((a.y > y) !== (b.y > y) && x < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x) c = !c; } return c; }

export function trailStep(R: Run): void {
  const s = R.P.skills.loop; if (!s) return; const T = trailLen(R), L0 = R.cfg.skills.loop, trail = R.trail, P = R.P;
  while (trail.length && R.t - trail[0].t > T) trail.shift();
  const L = trail[trail.length - 1]; if (L && hyp(P.x - L.x, P.y - L.y) < L0.step) return;
  const c: TrailPt = { x: P.x, y: P.y, t: R.t };
  if (L) {
    const n = trail.length;
    for (let i = 0; i < n - 3; i++) { const a = trail[i], b = trail[i + 1], I = segX(a.x, a.y, b.x, b.y, L.x, L.y, c.x, c.y); if (!I) continue; const poly = [{ x: I[0], y: I[1] }].concat(trail.slice(i + 1)); if (polyArea(poly) >= L0.minA) { loopFire(R, poly, s); trail.length = 0; trail.push({ x: I[0], y: I[1], t: R.t }, c); return; } }
    for (let i = 0; i < n - 12; i++) { const a = trail[i]; if (hyp(a.x - c.x, a.y - c.y) >= L0.snap) continue; const poly = trail.slice(i).concat([c]); if (polyArea(poly) >= 6) { loopFire(R, poly, s); trail.length = 0; trail.push(c); return; } }   // 差一点没合上也算
  }
  trail.push(c);
}
function loopFire(R: Run, poly: { x: number; y: number }[], s: SkillState): void {   // 圈爆：先把圈里的怪往中间收一下，0.16 秒后一起炸
  let cx = 0, cy = 0, x0 = 1e9, x1 = -1e9, y0 = 1e9, y1 = -1e9; for (const p of poly) { cx += p.x; cy += p.y; x0 = Math.min(x0, p.x); x1 = Math.max(x1, p.x); y0 = Math.min(y0, p.y); y1 = Math.max(y1, p.y); } cx /= poly.length; cy /= poly.length;
  const L0 = R.cfg.skills.loop, area = polyArea(poly), inside: Mob[] = [];
  for (let i = 0; i < R.ents.length; i++) { const e = R.ents[i]; if (e.dead || e.x < x0 || e.x > x1 || e.y < y0 || e.y > y1) continue; if (inPoly(poly, e.x, e.y)) inside.push(e); }
  const n = inside.length, dmg = R.cfg.skills.skills.loop.dmg * 1.4 * s.dm * (1 + Math.min(L0.capMax, L0.cap * n)); R.loops++; R.capSum += n; R.capMax = Math.max(R.capMax, n);
  R.ev({ k: 'loop', pts: poly.map(p => [p.x, p.y]), n, col: s.on.ember ? '#ffb84d' : s.on.rime ? '#bff1ff' : s.on.arc ? '#e6d8ff' : '#ffe9a0' });
  for (const e of inside) {
    const dx = e.x - cx, dy = e.y - cy, d = hyp(dx, dy) || 1; e.kx -= dx / d * 6; e.ky -= dy / d * 6;
    R.later(0.16 + Math.min(0.12, d * 0.02), () => {
      if (s.on.rime) hit(R, e, dmg * 0.15 * s.on.rime, 'frost', dx, dy, 0, 0, false, { freeze: 1.2 * s.on.rime });   // 先冻再烧，自动触发融化
      if (s.on.ember) hit(R, e, dmg * 0.25 * s.on.ember, 'fire', dx, dy, 0);
      hit(R, e, dmg, 'light' as El, dx, dy, 4, 0, true);
    });
  }
  if (s.on.ember) { const r = Math.sqrt(area / Math.PI); R.zones.push({ x: cx, y: cy, r, br: 0, dmg, falls: [], pools: [{ x: cx, y: cy, r: r * 0.9, end: R.t + 2, next: R.t + 0.5 }], hits: new Map(), molten: s.on.ember, end: R.t + 2 }); }
  if (s.on.arc && n) { const used = inside.slice(), k = Math.round(3 * s.on.arc); for (let j = 0; j < k; j++) { const src = inside[j % n], o = nearest(R.ents, src.x, src.y, 10, used); if (!o) break; used.push(o); zap(R, [o], src.x, src.y - 0.4, dmg * 0.6, 0.2 + 0.04 * j); } }
  if (n) { R.ev({ k: 'shake', a: Math.min(0.55, 0.08 + 0.025 * n) }); R.ev({ k: 'zoom', a: Math.min(0.05, 0.01 + 0.003 * n) }); if (n >= 8 * R.N) { R.ev({ k: 'stop', s: 0.06 }); R.ev({ k: 'flash', a: 0.08 }); } R.sfx(n >= 8 * R.N ? 'burst' : 'boom'); }
  else R.sfx('hit', 'none');
}
