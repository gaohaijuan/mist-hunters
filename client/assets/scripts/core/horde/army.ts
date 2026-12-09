// 兽栏招兵（docs/06 第 4 节；照样机「兽栏和兵」一节）：招兵、剔除、刷新、凑对、合成升星、兵种能力 / 四星能力 / 五星终极、兵的 AI
import type { Ally, Mob, Popup, PopOpt } from './types';
import type { Run } from './run';
import { curve } from './spawn';
import { heroSpd, hit, hurtAlly } from './combat';
import { nearest } from './grid';

const hyp = Math.hypot, clamp = (v: number, a: number, b: number) => v < a ? a : v > b ? b : v;

export function capN(R: Run): number { return R.cfg.army.army.cap0 + (R.buffs.cap || 0); }
export function armyN(R: Run): number { return R.allies.length + R.downed.length; }
export function roleCount(R: Run): { tank: number; heal: number; dps: number } { const c = { tank: 0, heal: 0, dps: 0 }; for (const a of R.allies) c[a.role === 'tank' ? 'tank' : a.role === 'heal' ? 'heal' : 'dps']++; return c; }
export function has(a: Ally, k: string): boolean { return a.ab.indexOf(k) >= 0; }
/** 兽栏只卖现在会刷、没被剔除的怪 */
export function shopPool(R: Run): number[] { const m = R.t / 60, D = R.cfg.mobs.defs, L: number[] = []; for (let i = 0; i < R.cfg.mobs.nk; i++) if (D[i].t0 <= m && R.banned.indexOf(i) < 0) L.push(i); return L.length ? L : [0]; }
export function price(R: Run, star: number): number { const A = R.cfg.army.army; return Math.round((A.price0 + A.priceMin * R.t / 60) * A.tierX[star - 1] * (1 - 0.15 * Math.min(3, R.buffs.cheap || 0))); }
export function rerollCost(R: Run): number { return Math.max(1, Math.round(price(R, 1) * R.cfg.army.army.reroll)); }
/** 现在最高能招几星（0 = 1 星） */
export function tierMax(R: Run): number { let k = 0; const at = R.cfg.army.army.tierAt; for (let i = 0; i < at.length; i++) if (R.t >= at[i]) k = i; return k; }
export function rollSlot(R: Run, i: number): void { const L = shopPool(R); R.shop[i] = { di: L[(R.rnd() * L.length) | 0], star: R.tier + 1 }; }
export function rollShop(R: Run): void { for (let i = 0; i < 3; i++) rollSlot(R, i); }

export function setAllyStats(R: Run, a: Ally): void {
  const C = R.cfg, ST = C.army.star, d = a.def, m = R.t / 60, k = a.star - 1, R0 = C.army.roles[a.role], c = d.cost || 1, b = R.buffs;
  a.max = (60 + c * 20) * C.army.army.hpK * ST.H[k] * R0.hp * curve(C.mobs.curves.qm, m) * (has(a, 'iron') ? 1.6 : 1) * (1 + 0.2 * (b.allHp || 0)) * (a.role === 'tank' ? 1 + 0.3 * (b.tankHp || 0) : 1);   // 生命跟着怪的伤害曲线长（每 5 秒重算）
  a.dmg = (10 + c * 6) * ST.P[k] * R0.dmg * (has(a, 'might') ? 1.5 : 1) * (1 + 0.15 * (b.allDmg || 0)) * (a.role === 'melee' ? 1 + 0.25 * (b.meleeUp || 0) : 1);
  a.r = Math.min(d.r, 1.2) * ST.sc[k]; a.sc = a.r / d.r; a.spd = Math.max(6.5, d.spd * 1.5);
  a.iv = (a.role === 'range' ? 1.0 / (1 + 0.2 * (b.rangeUp || 0)) : a.role === 'heal' ? 1.4 : 0.9) * (has(a, 'rage') ? 0.6 : 1); a.ranged = a.role === 'range' || a.role === 'heal';
  a.taunt = a.role === 'tank' ? ST.taunt[k] : 0; a.hiv = a.role === 'heal' ? ST.hiv[k] : 0; a.hcd = a.hcd || 1; a.gcd = a.gcd || 2;
}
export function makeAlly(R: Run, di: number, x: number, y: number, star: number, ab?: string[]): Ally {
  const def = R.cfg.mobs.defs[di];
  const atk = R.rr(0, 0.4), ph = R.rr(0, 6), slot = R.rnd();
  const a: Ally = {
    id: ++R.nextId, di, def, role: def.role, star, ab: ab || [], ult: null, x, y, kx: 0, ky: 0, atk, ph, flash: 0, born: R.t, face: 1, tgt: null, slot, lunge: 0, pop: 0.35, reveal: 0, rf: 0,
    hp: 0, max: 0, dmg: 0, r: 0, sc: 1, spd: 0, iv: 1, ranged: false, taunt: 0, hiv: 0, hcd: 0, gcd: 0, downAt: 0,
  };
  setAllyStats(R, a); a.hp = a.max; R.allies.push(a); R.best = Math.max(R.best, star); return a;
}
/** 队伍满了：卖掉一只配不上对的最低星兵，退一半钱 */
function sellOne(R: Run, keepDi: number, keepStar: number): boolean {
  const L = R.allies.filter(a => a.star < 4 && !(a.di === keepDi && a.star === keepStar)).sort((a, b) => a.star - b.star || a.born - b.born); const v = L[0]; if (!v) return false;
  R.allies.splice(R.allies.indexOf(v), 1); const back = Math.round(price(R, v.star) * 0.5); R.gold += back;
  R.ev({ k: 'sell', ally: v, gold: back }); return true;
}
export function buy(R: Run, i: number): void {
  const c = R.shop[i]; if (!c) return; const cost = price(R, c.star);
  if (R.gold < cost) { R.ev({ k: 'deny', key: 'noGold' }); return; }
  const pair = R.allies.some(a => a.di === c.di && a.star === c.star);
  if (armyN(R) >= capN(R) && !pair && !sellOne(R, c.di, c.star)) { R.ev({ k: 'deny', key: 'armyFull' }); return; }
  R.gold -= cost; R.spent += cost; R.buys++;
  const x = R.P.x + R.rr(-1.5, 1.5), y = R.P.y + R.rr(1, 2), a = makeAlly(R, c.di, x, y, c.star); a.pop = 0.4;
  R.ev({ k: 'recruit', ally: a }); R.sfx('pick'); rollSlot(R, i); R.mergeT = 0.05;
}
/** 剔除：这种怪本局不再出现在兽栏 */
export function ban(R: Run, i: number): void {
  const c = R.shop[i]; if (!c || R.banLeft <= 0) { R.ev({ k: 'deny', key: 'noBan' }); return; }
  R.banned.push(c.di); R.banLeft--; R.banner('ban', { mob: R.cfg.mobs.defs[c.di].id });
  for (let k = 0; k < 3; k++) { const s = R.shop[k]; if (s && s.di === c.di) rollSlot(R, k); }
  R.sfx('hurt');
}
export function reroll(R: Run, free?: boolean): void {
  const c = rerollCost(R);
  if (!free) { if (R.gold < c) { R.ev({ k: 'deny', key: 'noGold' }); return; } R.gold -= c; R.spent += c; }
  rollShop(R); R.sfx('pick');
}
export function setTier(R: Run, k: number): void { R.tier = clamp(k, 0, tierMax(R)); for (let i = 0; i < 3; i++) { const s = R.shop[i]; if (s) s.star = R.tier + 1; } }
/** 凑对刷新能选的：场上已有的兵种和星级（不超过现在能招的星级） */
export function pairCands(R: Run): { di: number; star: number }[] {
  const m = tierMax(R) + 1, seen: Record<string, number> = {}, L: { di: number; star: number }[] = [];
  for (const a of R.allies) { const k = a.di + '_' + a.star; if (a.star < 5 && a.star <= m && !seen[k]) { seen[k] = 1; L.push({ di: a.di, star: a.star }); } }
  return L;
}
/** 激励位「凑对」：3 张都是场上已有的兵种和星级 */
export function adPair(R: Run): void {
  if (R.RUN.ads.pair >= R.cfg.economy.ads.pair) return; const L = pairCands(R);
  if (!L.length) { R.ev({ k: 'deny', key: 'noPair' }); return; }
  R.RUN.ads.pair++; L.sort((a, b) => b.star - a.star); for (let i = 0; i < 3; i++) R.shop[i] = Object.assign({}, L[i % L.length]);
  R.ev({ k: 'text', key: 'text.ad.pair', x: R.P.x, y: R.P.y - 3.6 }); R.sfx('pick');
}

/** 合成：两只同名同星 → 高一星，种类在兽栏的怪里随机（「幸运合成」有机会多升一星）；每 0.15 秒最多合一次，连着能合就接着合（连锁） */
export function mergeStep(R: Run): void {
  for (let k = 1; k <= 4; k++) {
    const seen: Record<number, Ally> = {};
    for (const a of R.allies) {
      if (a.star !== k || R.t - a.born < 0.3) continue; const o = seen[a.di]; if (!o) { seen[a.di] = a; continue; }
      const x = (a.x + o.x) / 2, y = (a.y + o.y) / 2, ab = a.ab.length >= o.ab.length ? a.ab : o.ab;
      R.allies.splice(R.allies.indexOf(a), 1); R.allies.splice(R.allies.indexOf(o), 1);
      let ns = k + 1, lucky = false; if (ns < 5 && R.buffs.luck && R.rnd() < 0.1 * R.buffs.luck) { ns++; lucky = true; }
      const L = shopPool(R), n = makeAlly(R, L[(R.rnd() * L.length) | 0], x, y, ns, ab.slice()); n.reveal = 0.6; n.pop = 0.6; R.merges++;
      R.chain = R.chainT > 0 ? R.chain + 1 : 1; R.chainT = 1.2;
      R.ev({ k: 'merge', ally: n, chain: R.chain, lucky });
      const top = ns === 5;
      R.later(0.6, () => {                                             // 揭晓：0.6 秒剪影轮换后定格
        if (R.allies.indexOf(n) < 0) return;
        R.ev({ k: 'reveal', ally: n }); R.ev({ k: 'shake', a: top ? 0.6 : 0.08 + 0.04 * n.star }); R.ev({ k: 'zoom', a: top ? 0.06 : 0.01 * n.star });
        if (top) { R.ev({ k: 'stop', s: 0.1 }); R.ev({ k: 'flash', a: 0.15 }); R.banner('star5', { mob: n.def.id }); }
        R.sfx(top || n.star >= 4 ? 'burst' : 'ann', 1.2 + 0.1 * n.star);
        if (n.star >= 4) starPop(R, n);
      });
      return;
    }
  }
}

// ---- 弹窗：兵种能力三选一（首领、宝箱）、4 星二选一能力、5 星二选一终极技能、装备三选一。同时来几个就排队
export function popup(R: Run, p: Popup): void {
  if (R.evo) R.evoQ.push(p); else R.evo = p;
  R.ev({ k: 'popup', pop: p });
  if (R.evo === p && R.driver) popPick(R, R.driver.pickPop(R, p));
}
export function popPick(R: Run, i: number): void {
  const E = R.evo; if (!E) return; const o = E.opts[i]; if (!o) return;
  R.evo = null; R.evos++; E.pick(o);
  if (R.evoQ.length) { R.evo = R.evoQ.shift()!; if (R.driver) popPick(R, R.driver.pickPop(R, R.evo)); }
}
function rescale(R: Run, a: Ally): void { const q = a.hp / a.max; setAllyStats(R, a); a.hp = a.max * q; }
/** 兵种能力三选一（可以叠） */
export function buffPop(R: Run, from: 'boss' | 'chest'): void {
  const L = R.cfg.army.buffs.slice(), opts: PopOpt[] = [];
  while (opts.length < 3) opts.push({ id: L.splice((R.rnd() * L.length) | 0, 1)[0] });
  popup(R, { kind: 'buff', from, opts, pick: o => { R.buffs[o.id] = (R.buffs[o.id] || 0) + 1; for (const a of R.allies) rescale(R, a); } });
}
function starPop(R: Run, a: Ally): void {
  if (a.star === 5) {
    const L = R.cfg.army.ult.slice(), opts: PopOpt[] = []; while (opts.length < 2) opts.push({ id: L.splice((R.rnd() * L.length) | 0, 1)[0] });
    popup(R, { kind: 'star5', ally: a, opts, pick: o => { a.ult = o.id; } }); return;
  }
  const L = R.cfg.army.abil.filter(k => !has(a, k)), opts: PopOpt[] = []; while (opts.length < 2 && L.length) opts.push({ id: L.splice((R.rnd() * L.length) | 0, 1)[0] });
  popup(R, { kind: 'star4', ally: a, opts, pick: o => { a.ab.push(o.id); rescale(R, a); } });
}

/** 治疗兵：挑血最少的（兵和主角一起比），星越高一次治得越多 */
function heal(R: Run, a: Ally): void {
  const P = R.P, ST = R.cfg.army.star, L: [number, Ally | null][] = [];
  for (const b of R.allies) if (b.hp > 0 && b.hp < b.max && hyp(b.x - a.x, b.y - a.y) < 11) L.push([b.hp / b.max, b]);
  if (P.hp < P.max && hyp(P.x - a.x, P.y - a.y) < 11) L.push([P.hp / P.max, null]);
  if (!L.length) return; L.sort((p, q) => p[0] - q[0]); const k = a.star - 1, f = ST.heal[k] * (1 + 0.3 * (R.buffs.healUp || 0));
  for (let i = 0; i < Math.min(ST.hn[k], L.length); i++) {
    const b = L[i][1];
    if (!b) { const v = P.max * f * 0.5; P.hp = Math.min(P.max, P.hp + v); R.ev({ k: 'arc', pts: [a.x, a.y - a.r, P.x, P.y - 1], col: '#7dffb0', life: 0.22 }); R.ev({ k: 'heal', x: P.x, y: P.y - 2.4, v }); }
    else { const v = b.max * f; b.hp = Math.min(b.max, b.hp + v); R.ev({ k: 'arc', pts: [a.x, a.y - a.r, b.x, b.y - b.r], col: '#7dffb0', life: 0.22 }); if (i === 0) R.ev({ k: 'heal', x: b.x, y: b.y - b.r * 1.8, v }); }
  }
}
/** 五星终极技能，每隔几秒自动放 */
function ultAct(R: Run, a: Ally): void {
  const u = a.ult, P = R.P; a.gcd = u === 'grove' ? 3 : 3.5; const base = a.dmg * (R.TRI ? 1.2 : 1) * 1.2;
  if (u === 'grove') { for (const b of R.allies) if (b.hp > 0) b.hp = Math.min(b.max, b.hp + b.max * 0.08); P.hp = Math.min(P.max, P.hp + P.max * 0.04); R.ev({ k: 'fx', kind: 'ult.grove', x: a.x, y: a.y }); return; }
  if (u === 'stomp') { let c = 0; R.grid.near(a.x, a.y, 5.5, (e, dx, dy) => { c++; hit(R, e, base, 'none', dx, dy, 10, 0, true); }); if (c) { R.ev({ k: 'fx', kind: 'ult.stomp', x: a.x, y: a.y + 0.5 }); R.ev({ k: 'shake', a: 0.25 }); R.sfx('boom'); } return; }
  if (u === 'glacier') { R.grid.near(a.x, a.y, 6, (e, dx, dy) => hit(R, e, base * 0.4, 'frost', dx, dy, 1, 0, false, { freeze: 2 })); R.ev({ k: 'fx', kind: 'ult.glacier', x: a.x, y: a.y }); R.sfx('ice'); return; }
  if (u === 'storm') {
    const L: Mob[] = []; R.grid.near(a.x, a.y, 10, e => L.push(e)); L.sort(() => R.rnd() - 0.5);
    for (const e of L.slice(0, 6)) { R.ev({ k: 'fx', kind: 'ult.storm', x: e.x, y: e.y }); hit(R, e, base, 'storm', 0, 1, 2, 0, true); }
    if (L.length) { R.ev({ k: 'shake', a: 0.12 }); R.sfx('zap'); } return;
  }
  const e = a.tgt; if (!e) return; const x = e.x, y = e.y;             // 喷火
  R.grid.near(x, y, 4, (o, dx, dy) => hit(R, o, base, 'fire', dx, dy, 3, 0, true));
  R.ev({ k: 'fx', kind: 'ult.breath', x, y, pts: [a.x, a.y - a.r, x, y] }); R.ev({ k: 'shake', a: 0.12 }); R.sfx('boom');
}
function allyAttack(R: Run, a: Ally, e: Mob): void {
  const crit = has(a, 'crit') && R.rnd() < 0.2, base = a.dmg * (R.TRI ? 1.2 : 1) * (crit ? 2 : 1), sp = has(a, 'splash');
  if (has(a, 'leech')) a.hp = Math.min(a.max, a.hp + base * 0.15);
  if (a.ranged) { const dx = e.x - a.x, dy = e.y - a.y, d = hyp(dx, dy) || 1; const sh = { ty: 5, x: a.x, y: a.y - 0.6, vx: dx / d * 18, vy: dy / d * 18, life: 0.8, dmg: base, el: 'none' as const, spl: sp, heal: a.role === 'heal' }; R.shots.push(sh); R.ev({ k: 'shot', shot: sh }); return; }
  a.lunge = 0.14; hit(R, e, base, 'none', e.x - a.x, e.y - a.y, 2);
  if (sp) R.grid.near(e.x, e.y, 2, (o, dx, dy) => { if (o !== e) hit(R, o, base * 0.5, 'none', dx, dy, 2); });
}

export function allyStep(R: Run, dt: number): void {
  const P = R.P, A = R.cfg.army.army, HS = R.cfg.hero.spd;
  const back = P.moving ? P.ma + Math.PI : (P.face > 0 ? Math.PI : 0); const c = roleCount(R); R.TRI = c.tank > 0 && c.heal > 0 && c.dps > 0;
  const allies = R.allies;
  for (let i = 0; i < allies.length; i++) {
    const a = allies[i];
    if (a.hp <= 0 && !a.downAt) a.downAt = R.t;   // 先记下这一帧倒下的，治疗救不回来（issue #28）
    if (a.downAt) {                                // 兵死了不消失，过一会儿在主角身边复活
      const rv = A.revive[a.star - 1]; R.ev({ k: 'allyDown', ally: a, rv }); R.ev({ k: 'decal', x: a.x, y: a.y + a.r * 0.3, r: a.r, el: 'none' });
      allies.splice(i, 1); i--; R.lostA++; const dk = a.role[0] + a.star; R.downBy[dk] = (R.downBy[dk] || 0) + 1; a.tgt = null; R.downed.push({ a, at: R.t + rv }); continue;
    }
    a.flash -= dt; a.atk -= dt; a.lunge = Math.max(0, a.lunge - dt); a.pop = Math.max(0, a.pop - dt); a.reveal = Math.max(0, a.reveal - dt);
    a.rf = (a.rf || 5) - dt; if (a.rf <= 0) { a.rf = 5; rescale(R, a); }   // 兵跟着时间成长
    if (a.hiv) { a.hcd -= dt; if (a.hcd <= 0) { a.hcd = a.hiv; heal(R, a); } }
    const dh = hyp(P.x - a.x, P.y - a.y), eng = a.role === 'tank' ? A.engage + 2 : a.role === 'heal' ? 6 : a.role === 'range' ? 10 : A.engage;
    if (!a.tgt || a.tgt.dead || hyp(a.tgt.x - a.x, a.tgt.y - a.y) > eng + 2 || dh > A.leash) a.tgt = dh < A.leash ? nearest(R.ents, a.x, a.y, eng) : null;
    if (a.ult) { a.gcd -= dt; if (a.gcd <= 0) { R.BYA = true; ultAct(R, a); R.BYA = false; } }
    let tx: number, ty: number, sp = a.spd;
    if (a.tgt && (a.role === 'melee' || a.role === 'tank')) {
      const e = a.tgt, dx = e.x - a.x, dy = e.y - a.y, d = hyp(dx, dy) || 1, reach = a.ranged ? 7 : a.r + e.r + 0.3; a.face = dx > 0 ? 1 : -1;
      if (d > reach) { tx = e.x; ty = e.y; } else { tx = a.x; ty = a.y; if (a.atk <= 0) { a.atk = a.iv; R.BYA = true; allyAttack(R, a, a.tgt); R.BYA = false; } }
    } else {                                       // 治疗跟在身后，坦克走在前面
      const ang = back + (a.slot - 0.5) * (a.role === 'heal' ? 1.2 : 2.4), rad = a.role === 'heal' ? 2.0 : a.role === 'tank' ? 1.8 : a.role === 'range' ? 2.4 + a.slot * 1.6 : 2.4 + a.slot * 2.6;
      tx = P.x + Math.cos(a.role === 'tank' ? P.ma : ang) * rad; ty = P.y + Math.sin(a.role === 'tank' ? P.ma : ang) * rad;
      const hs = HS * heroSpd(R); if (dh > 5) sp = Math.max(sp, hs * 1.15); else if (a.ranged && dh > 3) sp = Math.max(sp, hs);   // 追赶速度按主角现在的跑速算（issue #28）
      if (a.ranged) { const th = nearest(R.ents, a.x, a.y, 3.4); if (th) { const ox = a.x - th.x, oy = a.y - th.y, od = hyp(ox, oy) || 1; tx += ox / od * 4; ty += oy / od * 4; sp = Math.max(sp, a.spd * 1.25); } }   // 远程、治疗：怪靠近就躲开
      if (a.ranged && a.tgt && a.atk <= 0) { a.face = a.tgt.x > a.x ? 1 : -1; a.atk = a.iv; R.BYA = true; allyAttack(R, a, a.tgt); R.BYA = false; }
    }
    const mx = tx - a.x, my = ty - a.y, md = hyp(mx, my); if (md > 0.15) { const v = Math.min(sp, md / dt); a.x += mx / md * v * dt; a.y += my / md * v * dt; a.ph += dt * 9; if (!a.tgt) a.face = mx > 0 ? 1 : -1; }
    a.x += a.kx * dt; a.y += a.ky * dt; const kd = Math.exp(-9 * dt); a.kx *= kd; a.ky *= kd;
    R.grid.near(a.x, a.y, a.r * 0.82, (e, ox, oy) => { if (e.def.boss && a.star < 4) return; const dd = hyp(ox, oy) || 0.01, mn = (a.r + e.r) * 0.82; if (dd < mn) { const p = (mn - dd) * 0.5, w = e.def.boss ? 0.2 : 1; e.x += ox / dd * p * w; e.y += oy / dd * p * w; a.x -= ox / dd * p * 0.6; a.y -= oy / dd * p * 0.6; } });   // 兵挡住怪
    for (let j = i + 1; j < allies.length; j++) { const b = allies[j], ox = b.x - a.x, oy = b.y - a.y, dd = hyp(ox, oy) || 0.01, mn = (a.r + b.r) * 0.8; if (dd < mn) { const p = (mn - dd) * 0.5; a.x -= ox / dd * p; a.y -= oy / dd * p; b.x += ox / dd * p; b.y += oy / dd * p; } }
  }
  R.mergeT -= dt; R.chainT -= dt; if (R.mergeT <= 0) { R.mergeT = 0.15; mergeStep(R); }
}

/** 兽栏每帧：到点解锁高星的提示；宝箱进提灯光圈就开；倒下的兵到点复活；机器人在这里花金币 */
export function shopStep(R: Run, dt: number): void {
  const P = R.P;
  if (tierMax(R) > 0 && !R.told) { R.told = 1; R.ev({ k: 'text', key: 'text.tier2', x: P.x, y: P.y - 4 }); }
  if (tierMax(R) > 1 && R.told === 1) { R.told = 2; R.ev({ k: 'text', key: 'text.tier3', x: P.x, y: P.y - 4 }); }
  for (let i = 0; i < R.chests.length; i++) { const c = R.chests[i]; if (hyp(c.x - P.x, c.y - P.y) < R.cfg.mobs.aura) { R.chests.splice(i, 1); i--; R.ev({ k: 'fx', kind: 'chest', x: c.x, y: c.y }); buffPop(R, 'chest'); } }
  for (let i = 0; i < R.downed.length; i++) {
    const D = R.downed[i]; if (R.t < D.at) continue; R.downed.splice(i, 1); i--;
    const a = D.a; a.downAt = 0; a.x = P.x + R.rr(-1.5, 1.5); a.y = P.y + R.rr(0.8, 1.8); a.kx = a.ky = 0; setAllyStats(R, a); a.hp = a.max; a.pop = 0.4; a.born = R.t; R.allies.push(a);
    R.ev({ k: 'allyBack', ally: a }); R.mergeT = 0.05;
  }
  if (R.driver) R.driver.shop(R, dt);
}

/** 坦克把附近的怪引过去（四星以上连首领一起引） */
export function taunter(R: Run, e: Mob): Ally | null {
  for (const k of R.tanks) { if (e.def.boss && k.star < 4) continue; const q = k.taunt; if (Math.abs(k.x - e.x) < q && Math.abs(k.y - e.y) < q && hyp(k.x - e.x, k.y - e.y) < q) return k; }
  return null;
}

export { hurtAlly };
