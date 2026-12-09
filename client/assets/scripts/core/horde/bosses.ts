// 定时首领的地板技能和预警区、巢穴首领、首领掉落和洗炼、局内装备（装备箱 / 巢穴）、符文和磁铁
// （照样机 bossAI / bossCast / teleIn / teleStep / lairStep / lairDown / bossLoot / wash / gearAdd / gearOpts / gearPop / buyChest / pickStep）
import type { GearStat } from './config';
import type { GearOpt, Mob, Tele } from './types';
import type { Run } from './run';
import { heroMax, heroSpd, hurt, hurtAlly } from './combat';
import { spawn } from './spawn';
import { popup } from './army';
import { rollRar, wpick } from './skills';

const TAU = Math.PI * 2, hyp = Math.hypot;

// ---- 首领地板技能：先画红色预警区（由里往外填满），填满就砸下，伤害很高，要走开或冲刺躲（冲刺无敌也算）
export function bossAI(R: Run, e: Mob, dt: number): void {
  const BS = R.cfg.bosses.bosses, BK = R.cfg.bosses.bossK, B = BS[e.bi] || BS[0];
  e.bw = Math.max(0, (e.bw || 0) - dt); e.bcd -= dt;
  if (!e.rage && e.hp < e.max * BK.rage) {                            // 后半段狂暴
    e.rage = true; e.spd *= BK.spd; e.dmg *= BK.dmg; R.banner('bossRage'); R.ev({ k: 'shake', a: 0.6 }); R.ev({ k: 'flash', a: 0.12 });
    R.ev({ k: 'fx', kind: 'bossRage', x: e.x, y: e.y, r: e.r }); R.sfx('burst'); e.bcd = Math.min(e.bcd, 0.8);
  }
  if (e.bcd > 0 || e.bw > 0 || e.chg > 0) return;
  const pick = (no: string) => { const L = B.sk.filter(k => k !== no); return L[(R.rnd() * L.length) | 0]; };
  const k = pick(e.blast); e.blast = k; e.casts = (e.casts || 0) + 1; bossCast(R, e, k);
  if (R.rnd() < (B.dbl || 0) + (e.rage ? BK.dbl : 0)) bossCast(R, e, pick(k));
  e.bcd = B.cd * (e.rage ? BK.cd : 1);
}
function bossCast(R: Run, e: Mob, k: string): void {
  const BS = R.cfg.bosses.bosses, B = BS[e.bi] || BS[0], S = R.cfg.bosses.bossSkills[k], P = R.P, I = R.input;
  const w = S.w * (B.wm || 1) * (e.rage ? R.cfg.bosses.bossK.w : 1), il = hyp(I.mx, I.my), vs = il > 0.12 ? R.cfg.hero.spd * heroSpd(R) * Math.min(1, il) / il : 0;
  const ax = P.x + I.mx * vs * w * 0.7, ay = P.y + I.my * vs * w * 0.7, dx = ax - e.x, dy = ay - e.y;   // 预判：瞄主角 0.7 个预警时间后会到的地方
  const d = hyp(dx, dy) || 1, ux = dx / d, uy = dy / d; e.bw = Math.max(e.bw, w); R.teleN++;
  const two = e.lct === R.t; e.lct = R.t;
  R.ev({ k: 'text', key: 'bossSkill.' + k, x: e.x, y: e.y - e.r * 2.2 - (two ? 1.6 : 0), col: '#ff6a5a' });   // 一次两招：第二个名字往上错开
  const T = (o: Partial<Tele> & { sh: Tele['sh']; x: number; y: number }) => { const z: Tele = Object.assign({ k, t0: R.t, w, p: S.p }, o); R.tele.push(z); R.ev({ k: 'tele', tele: z }); };
  if (k === 'slam') T({ sh: 'c', x: ax, y: ay, r: 4.2 });
  else if (k === 'meteor') for (let i = 0; i < 6; i++) {                // 落石：脚下、前进路线上两个，其余散在周围
    const a = R.rr(0, TAU), q = i > 2 ? R.rr(2.5, 8) : 0, f = i === 0 ? 0 : i === 1 ? 0.6 : i === 2 ? 1.1 : 0;
    T({ sh: 'c', x: P.x + (ax - P.x) * f + Math.cos(a) * q, y: P.y + (ay - P.y) * f + Math.sin(a) * q, r: 2.4, w: w + i * 0.12 });
  }
  else if (k === 'charge') T({ sh: 'l', x: e.x, y: e.y, ux, uy, len: Math.min(26, d + 6), wid: 2.8, boss: e });
  else if (k === 'quake') T({ sh: 'o', x: e.x, y: e.y, r1: 3.6, r2: 10.5 });
  else T({ sh: 'v', x: e.x, y: e.y, ang: Math.atan2(dy, dx), half: 0.62, len: 13 });
}
/** 点在不在预警区里（pad 往外放宽） */
export function teleIn(z: Tele, x: number, y: number, pad?: number): boolean {
  const dx = x - z.x, dy = y - z.y, d = hyp(dx, dy), q = pad || 0;
  if (z.sh === 'c') return d < z.r! + q;
  if (z.sh === 'o') return d > z.r1! - q && d < z.r2! + q;
  if (z.sh === 'l') { const al = dx * z.ux! + dy * z.uy!, pe = Math.abs(-dx * z.uy! + dy * z.ux!); return al > -q && al < z.len! + q && pe < z.wid! / 2 + q; }
  if (d > z.len! + q) return false; let da = Math.atan2(dy, dx) - z.ang!; da = Math.atan2(Math.sin(da), Math.cos(da)); return Math.abs(da) < z.half! + (d > 0.5 ? q / d : 3);
}
export function teleStep(R: Run): void {
  const P = R.P;
  for (let i = 0; i < R.tele.length; i++) {
    const z = R.tele[i]; if (R.t < z.t0 + z.w) continue; R.tele.splice(i, 1); i--;
    const dmg = P.max * z.p; if (teleIn(z, P.x, P.y) && P.inv <= 0) { R.teleHits++; hurt(R, dmg); }
    for (const a of R.allies) if (teleIn(z, a.x, a.y)) hurtAlly(R, a, dmg);
    if (z.boss && !z.boss.dead) { z.boss.cvx = z.ux! * z.len! / 0.3; z.boss.cvy = z.uy! * z.len! / 0.3; z.boss.chg = 0.3; }
    const cx = z.sh === 'l' ? z.x + z.ux! * z.len! / 2 : z.sh === 'v' ? z.x + Math.cos(z.ang!) * z.len! / 2 : z.x, cy = z.sh === 'l' ? z.y + z.uy! * z.len! / 2 : z.sh === 'v' ? z.y + Math.sin(z.ang!) * z.len! / 2 : z.y;
    R.ev({ k: 'teleBoom', tele: z, x: cx, y: cy }); R.ev({ k: 'shake', a: z.sh === 'c' && z.r! < 3 ? 0.15 : 0.4 }); R.sfx('boom');
    R.ev({ k: 'decal', x: cx, y: cy, r: z.sh === 'c' ? z.r! * 0.6 : 2.4, el: 'fire' });
  }
}

// ---- 巢穴首领（docs/07 第 5.1 节、docs/02 第 4.4 节）：4 个固定巢穴，到点刷出（用精英的样子，放大），打死给局内装备三选一和金币
export function lairStep(R: Run): void {
  if (!R.lairsOn) return;
  const BS = R.cfg.bosses.bosses, BK = R.cfg.bosses.bossK, LA = R.cfg.bosses.lair, NK = R.cfg.mobs.nk;
  for (let i = 0; i < R.lairs.length; i++) {
    const L = R.lairs[i]; if (L.e || R.t < L.next) continue;
    const bi = Math.min(R.bossIdx, BS.length - 1), hb = BS[bi].hp * BK.hpBase * R.cfg.mobs.zc * BK.hpX[bi], e = spawn(R, NK + i % 3, L.x, L.y);
    e.lair = L; e.t0 = R.t; e.r *= LA.size; e.hp = e.max = hb * LA.hpK * (1 + LA.grow * R.lairK); e.dmg *= LA.dmgK * (1 + 0.05 * R.lairK); L.e = e;
  }
}
export function lairDown(R: Run, e: Mob): void {
  const L = e.lair!, LA = R.cfg.bosses.lair;
  R.lairLog.push({ sec: Math.round(R.t - e.t0), min: Math.floor(R.t / 60) }); L.e = null; L.k++; R.lairK++; R.RUN.kL++; L.next = R.t + LA.re;
  const gv = LA.gold0 + LA.goldK * R.lairK; R.gold += gv; R.goldIn += gv;
  R.banner('lairDown'); gearPop(R, true);
}

/** 定时首领：有几率掉局外装备、炼星石（lrnd 那条随机数） */
export function bossLoot(R: Run, i: number): void {
  const LO = R.cfg.bosses.loot, last = i >= R.cfg.bosses.bosses.length - 1 && !R.RUN.endless, slot = last ? LO.last : LO.slots[i % LO.slots.length];
  let got = false;
  if (R.lrnd() < LO.p) { R.RUN.loot.push({ slot, q: 0, aff: [] }); got = true; }
  const st = last ? LO.lastStones : R.lrnd() < LO.stoneP ? 1 + (R.lrnd() < 0.5 ? 1 : 0) : 0; if (st) R.RUN.stones += st;
  if (got || st) R.ev({ k: 'text', key: 'text.loot', x: R.P.x, y: R.P.y - 4.4, args: { slot: got ? slot : '', stones: st } });
}
/** 结算洗炼（激励位）：35% 升一档品质，否则 50% 追加一条词条，否则 2 颗炼星石 */
export function wash(R: Run, i: number): void {
  const it = R.RUN.loot[i], LO = R.cfg.bosses.loot; if (!it || it.w) return; it.w = true; R.RUN.ads.wash++;
  if (it.q < R.cfg.skills.rarity.length - 1 && R.lrnd() < LO.up) { it.q++; it.res = { k: 'up', q: it.q }; return; }
  const left = LO.subs.filter(a => it.aff.indexOf(a) < 0);
  if (left.length && R.lrnd() < LO.aff) { const a = left[(R.lrnd() * left.length) | 0]; it.aff.push(a); it.res = { k: 'aff', sub: a }; return; }
  R.RUN.stones += LO.keep; it.res = { k: 'miss', stones: LO.keep };
}

// ---- 局内装备（docs/02 第 7.1 节的叠加规则）
function gearAdd(R: Run, st: GearStat, slot: string, q: number, first: boolean): number {
  const G = R.cfg.gear.gear, base = (st as unknown as Record<string, number>)[slot] * (st.atk ? G.pow : 1), tot = R.GS[st.id] || 0, pieces = R.gear.ring.length + R.gear.amulet.length;
  let v = base * G.Q[q] * (first ? 1.5 : 1);
  if (st.stack === 'div') v /= 1 + 0.08 * pieces; else if (st.stack === 'cap') v *= Math.max(0, 1 - tot / st.cap!); else if (tot > 3 * base) v *= 0.25 * Math.pow(3 * base / tot, 2);
  return v;
}
/** 装备三选一的三件：已有的属性权重 2，有空格的新属性 0.5；屏蔽了的不出；不够 3 张补金币；好的排前面 */
export function gearOpts(R: Run): GearOpt[] {
  const G = R.cfg.gear, cand: { slot: string; st: GearStat; own?: { st: string; v: number }; w: number }[] = [];
  for (const slot in G.gear.slots) for (const st of G.stats) {
    if ((st as unknown as Record<string, number | undefined>)[slot] == null || R.banG.has(st.id)) continue;
    const list = R.gear[slot as 'ring' | 'amulet'], own = list.find(g0 => g0.st === st.id);
    if (own) cand.push({ slot, st, own, w: 2 }); else if (list.length < G.gear.slots[slot]) cand.push({ slot, st, w: 0.5 });
  }
  const opts: GearOpt[] = [];
  while (opts.length < 3 && cand.length) {
    const c = wpick(R, cand, x => x.w); cand.splice(cand.indexOf(c), 1); const q = rollRar(R), v = gearAdd(R, c.st, c.slot, q, !c.own);
    const o: GearOpt = { id: c.slot + c.st.id, q, slot: c.slot, st: c.st.id, v, own: !!c.own, total: (R.GS[c.st.id] || 0) + v, sc: 0.5 * q + 2 * (G.prio[c.st.id] || 0) };
    R.gearRef.set(o, c.own || null); opts.push(o);
  }
  while (opts.length < 3) { const gv = Math.max(G.gear.goldMin, Math.floor(R.chestP / 2)); opts.push({ id: 'gold' + opts.length, q: 0, sc: -1, gold: gv }); }
  opts.sort((a, b) => b.sc - a.sc);
  return opts;
}
/** 装备箱（花金币）或巢穴首领（不花钱）的装备三选一 */
export function gearPop(R: Run, lair?: boolean): void {
  popup(R, {
    kind: 'gear', lair: !!lair, opts: gearOpts(R), pick: p => {
      const o = p as GearOpt;
      if (o.gold) { R.gold += o.gold; return; }
      const own = R.gearRef.get(o), slot = o.slot as 'ring' | 'amulet', st = o.st!;
      if (own) own.v += o.v!; else R.gear[slot].push({ st, v: o.v! });
      R.GS[st] = (R.GS[st] || 0) + o.v!;
      if (st === 'hp') { const P = R.P, q0 = P.hp / P.max; P.max = heroMax(R); P.hp = P.max * q0; }
    },
  });
}
export function buyChest(R: Run): void {
  if (R.gold < R.chestP) { R.ev({ k: 'deny', key: 'noGold' }); return; }
  const G = R.cfg.gear.gear; R.gold -= R.chestP; R.spentG += R.chestP; R.chestN++; R.chestP = Math.floor(R.chestP * G.mul + G.add); R.sfx('pick'); gearPop(R);
}

// ---- 符文和磁铁（docs/02 第 4.2 节）：到点刷在离主角一段距离的地方，走到身边 1.8 u 内捡起
export function pickStep(R: Run): void {
  const P = R.P, RU = R.cfg.economy.rune, MG = R.cfg.economy.magnet;
  const far = (a: number, b: number): [number, number] => { const an = R.rr(0, TAU), d = R.rr(a, b); return [P.x + Math.cos(an) * d, P.y + Math.sin(an) * d]; };
  if (R.t >= R.runeNext) { R.runeNext += RU.every; if (R.pickups.filter(q => q.rune).length < RU.max) { const q = far(RU.near, RU.far), K = RU.kinds[(R.lrnd() * RU.kinds.length) | 0]; R.pickups.push({ x: q[0], y: q[1], rune: K.k, mag: false, t0: R.t }); } }
  if (R.magI < MG.at.length && R.t >= MG.at[R.magI]) { R.magI++; const q = far(MG.near, MG.far); R.pickups.push({ x: q[0], y: q[1], rune: null, mag: true, t0: R.t }); }
  for (let i = 0; i < R.pickups.length; i++) {
    const q = R.pickups[i]; if (hyp(q.x - P.x, q.y - P.y) > RU.pick) continue; R.pickups.splice(i, 1); i--; R.RUN.picks++;
    if (q.mag) { for (const o of R.orbs) o.mag = true; R.banner('magnet'); }
    else if (q.rune === 'heal') { P.hp = Math.min(P.max, P.hp + P.max * RU.heal); R.banner('rune.heal'); }
    else { P.buff[q.rune!] = R.t + RU.dur; R.banner('rune.' + q.rune, { s: RU.dur }); }
    R.ev({ k: 'fx', kind: 'pickup', x: q.x, y: q.y, el: q.mag ? 'magnet' : q.rune! }); R.sfx('pick');
  }
}
