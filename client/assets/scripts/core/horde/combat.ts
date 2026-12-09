// 伤害、击杀、掉经验、主角和兵挨打（照样机「伤害和击杀」一节：raw / hit / react / kill / removeDead / hurt / hurtAlly）
import type { El } from './config';
import type { Ally, Mob } from './types';
import type { Run } from './run';
import { buffPop, has } from './army';
import { bossLoot, lairDown } from './bosses';

const hyp = Math.hypot;

export interface HitOpt { cr?: number; cdb?: number; freeze?: number }

/** 直接扣血（不吃加成、不暴击） */
export function raw(R: Run, e: Mob, d: number, dx?: number, dy?: number): void {
  if (e.dead) return;
  e.hp -= d; e.flash = 0.07;
  if (e.hp <= 0) kill(R, e, dx || 0, dy || 0);
}

/** 打一下：主角和兵的攻击都走这里（R.BYA = 这一下是兵打的）。kn 击退，frz 冰冷层数，heavy 重击 */
export function hit(R: Run, e: Mob, base: number, el: El, dx: number, dy: number, kn: number, frz?: number, heavy?: boolean, o?: HitOpt): void {
  if (e.dead) return;
  const P = R.P, C = R.cfg, GS = R.GS, BYA = R.BYA;
  let d = base * P.dm * (1 + C.hero.dmgMin * R.t / 60) * (BYA ? 1 : (1 + (GS.dmg || 0)) * ((P.buff.rage || 0) > R.t ? 1 + C.economy.rune.dmg : 1));   // 样机假设：遗物、天赋、装备合计让伤害每分钟多 20%
  const cr = C.hero.crit + (o && o.cr || 0) + (BYA ? 0 : GS.crit || 0), cm = C.hero.critDmg + (o && o.cdb || 0) + (BYA ? 0 : GS.cdmg || 0);
  let forced = false, blazed = false;
  if (e.aura) d *= 1.15;
  if (BYA && e.def.boss) d *= C.bosses.bossK.ally;   // 首领扛兵
  if (e.rcd <= 0 && el !== 'none') {                   // 三系反应：两系碰在一起触发，用掉状态（docs/03 第 3.2 节）
    const cold = e.frz > 0 || e.ch > 0;
    if ((el === 'fire' && cold) || (el === 'frost' && e.burn > 0)) { d *= 1.8; react(R, e, 'steam', d); e.frz = 0; e.ch = 0; e.burn = 0; }
    else if ((el === 'storm' && cold) || (el === 'frost' && e.shk > 0)) { forced = true; react(R, e, 'shatter', d * cm); e.frz = 0; e.ch = 0; e.shk = 0; }
    else if (el === 'storm' && e.burn > 0) { const b = e.bdps * e.burn; e.burn = 0; d += b; react(R, e, 'blaze', b * 0.7); }
    else if (el === 'fire' && e.shk > 0) { const b = d * 0.36; e.shk = 0; blazed = true; d += b; react(R, e, 'blaze', b * 0.7); }
  }
  const crit = forced || R.rnd() < cr; if (crit) d *= cm;
  e.hp -= d; if (BYA) R.RUN.dmgAlly += d; else R.RUN.dmgHero += d;
  e.flash = 0.09; e.el = el;
  if (el === 'fire' && !blazed) { e.burn = 3; e.bdps = Math.max(e.bdps, d * 0.12); }
  else if (el === 'frost') {
    if (o && o.freeze) { if (!e.def.boss) e.frz = Math.max(e.frz, e.def.elite ? o.freeze * 0.4 : o.freeze); }
    else if (frz) { e.ch += frz; e.cht = 3; if (e.ch >= 4) { e.ch = 0; if (!e.def.boss) e.frz = Math.max(e.frz, e.def.elite ? 0.6 : 1.5); } }
  }
  else if (el === 'storm') e.shk = 3;
  const l = hyp(dx, dy) || 1, km = e.def.boss ? 0.08 : e.def.elite ? 0.3 : 1 - (e.def.kr || 0);
  e.kx += dx / l * kn * km; e.ky += dy / l * kn * km;
  if (R.fxB-- > 0) R.ev({ k: 'hit', x: e.x, y: e.y - e.r * 0.4, el, ux: dx / l, uy: dy / l, heavy: !!heavy, mob: e });
  if (!e.def.boss && R.t >= R.stopT && ((heavy && (e.hp <= 0 || d >= e.max * 0.3)) || (crit && e.hp <= 0))) { R.stopT = R.t + 0.45; R.ev({ k: 'stop', s: heavy ? 0.05 : 0.03 }); }   // 顿帧只给重击打死、重击打掉三成血、暴击打死；间隔至少 0.45 秒
  e.fa += d; if (crit) e.fc = 1; if (e.ft <= 0) e.ft = 0.18;
  if (e.hp <= 0) { emitNum(R, e); kill(R, e, dx / l, dy / l); } else R.sfx('hit', el);
}

/** 伤害数字：0.18 秒内的伤害合成一个数 */
export function emitNum(R: Run, e: Mob): void {
  if (e.fa >= 6) R.ev({ k: 'num', x: e.x, y: e.y - e.r * 1.5, v: Math.round(e.fa), crit: !!e.fc, big: !!(e.def.elite || e.def.boss) });
  e.fa = 0; e.fc = 0;
}

function react(R: Run, e: Mob, k: 'steam' | 'shatter' | 'blaze', d: number): void {
  e.rcd = 0.45; const x = e.x, y = e.y - 0.4;
  R.ev({ k: 'react', kind: k, x, y });
  if (R.every('l_' + k, 0.35)) R.ev({ k: 'text', key: 'text.react.' + k, x, y: y - 1.2 });
  if (k === 'steam') { R.grid.near(e.x, e.y, 3, (o, dx, dy) => { if (o !== e) raw(R, o, d * 0.5, dx, dy); }); R.sfx('ice'); }
  else if (k === 'shatter') { let c = 0; R.grid.near(e.x, e.y, 3.5, (o, dx, dy) => { if (o !== e && c < 6) { c++; raw(R, o, d * 0.3, dx, dy); } }); R.sfx('ice'); }
  else { R.grid.near(e.x, e.y, 2.5, (o, dx, dy) => { if (o !== e) raw(R, o, d, dx, dy); }); R.sfx('boom'); }
}

export function kill(R: Run, e: Mob, dx: number, dy: number): void {
  const C = R.cfg;
  if (e.def.elite) R.RUN.kE++;
  if (e.def.boss) R.bossLog.push({ bi: e.bi, sec: Math.round(R.t - (e.t0 || R.t)), casts: e.casts || 0 });   // 首领活了几秒 / 放了几招
  e.byA = R.BYA; if (R.BYA) R.aKills++;
  e.dead = 0.1; e.dx = dx; e.dy = dy; R.kills++; R.charge++;
  if (!e.def.elite && !e.def.boss) R.Kc += e.def.cost;
  R.sfx('kill');
  const A = C.army.army, gv = (e.def.boss ? A.coinBoss : e.def.elite ? A.coinElite : A.coin * 2 / R.N) * (1 + 0.2 * (R.buffs.coin || 0) + (R.GS.coin || 0));
  R.gold += gv; R.goldIn += gv;
  if (!R.BYA && R.GS.kheal) R.P.hp = Math.min(R.P.max, R.P.hp + R.GS.kheal / R.N);
  R.ev({ k: 'kill', mob: e, x: e.x, y: e.y, dx, dy, byA: e.byA });
}

/** 经验球（场上太多时并进随机一颗） */
export function orb(R: Run, x: number, y: number, v: number): void {
  if (R.orbs.length > 360) { R.orbs[(R.rnd() * R.orbs.length) | 0].v += v; return; }
  const a = R.rr(0, Math.PI * 2), s = R.rr(1, 4);
  R.orbs.push({ x, y, vx: Math.cos(a) * s, vy: Math.sin(a) * s, v, mag: false, sp: 4 });
}

/** 死透了：掉经验；精英掉宝箱、巢穴首领给装备；定时首领掉战利品、给兵种能力、算过关 */
export function removeDead(R: Run, e: Mob): void {
  const d = e.def, C = R.cfg, XA = C.hero.xp.ally;
  R.ev({ k: 'gone', mob: e });
  R.ev({ k: 'decal', x: e.x, y: e.y + e.r * 0.3, r: e.r, el: e.el });
  if (d.boss) {
    R.ev({ k: 'stop', s: 0.14 }); R.ev({ k: 'slow', s: 0.35, d: 0.45 }); R.ev({ k: 'zoom', a: 0.08 }); R.ev({ k: 'shake', a: 0.7 }); R.ev({ k: 'flash', a: 0.18 });
    R.ev({ k: 'fx', kind: 'bossDown', x: e.x, y: e.y });
    for (let i = 0; i < 14; i++) orb(R, e.x + R.rr(-2, 2), e.y + R.rr(-2, 2), Math.ceil((60 + 20 * (R.bossIdx + 1)) / 14 * (e.byA ? XA : 1)));
    R.boss = null; bossLoot(R, R.bossIdx); R.bossIdx++; R.RUN.kB++; R.sfx('burst'); R.banner('bossDown');
    buffPop(R, 'boss');
    if (R.bossIdx === C.bosses.bosses.length && !R.RUN.wonAt) { R.RUN.wonAt = R.t; R.banner('won'); if (!R.driver) R.over = { won: true }; }
  }
  else if (d.elite) {
    if (e.lair) lairDown(R, e);
    if (R.rnd() < C.army.army.chest) R.chests.push({ x: e.x, y: e.y, t0: R.t });
    R.ev({ k: 'stop', s: 0.06 }); R.ev({ k: 'zoom', a: 0.03 }); R.ev({ k: 'shake', a: 0.35 }); R.ev({ k: 'fx', kind: 'eliteDown', x: e.x, y: e.y });
    for (let i = 0; i < 5; i++) orb(R, e.x + R.rr(-1, 1), e.y + R.rr(-1, 1), Math.ceil(d.xp / 5 * (e.byA ? XA : 1)));
    R.sfx('boom');
  }
  else { let v = d.xp * 1.65 / R.N * (e.byA ? XA : 1); v = Math.floor(v) + (R.rnd() < v % 1 ? 1 : 0); if (v > 0) orb(R, e.x, e.y, v); }
}

export function heroMax(R: Run): number { const P = R.P, H = R.cfg.hero; return (H.hp0 + H.hpLv * (P.lv - 1)) * (1 + H.hstat.hp.v * (P.st.hp || 0) + (R.GS.hp || 0)); }
export function heroSpd(R: Run): number {                             // 疾跑：基础 +10%（随移速词条涨），冲刺加速另算
  const P = R.P, h = P.skills.haste;
  return 1 + (R.GS.spd || 0) + ((P.buff.spd || 0) > R.t ? R.cfg.economy.rune.spd : 0) + (h ? 0.1 * h.dm + (P.rushT > 0 ? 0.25 * (h.on.rush || 0) : 0) : 0);
}
export function dashMax(R: Run): number { const h = R.P.skills.haste; return R.cfg.hero.dash.cd * (h ? h.cdm : 1); }

function shieldBreak(R: Run): void {                                   // 护盾碎了：有「破盾冲击」就震开身边的怪
  const P = R.P, S = P.skills.shield; R.ev({ k: 'fx', kind: 'shieldBreak', x: P.x, y: P.y - 0.8 }); R.sfx('ice');
  if (!S || !S.on.shock) return;
  R.grid.near(P.x, P.y, 5, (e, dx, dy) => hit(R, e, 60 * S.on.shock, 'none', dx, dy, 16, 0, true));
  R.ev({ k: 'fx', kind: 'shock', x: P.x, y: P.y }); R.ev({ k: 'shake', a: 0.2 });
}

/** 主角挨打 */
export function hurt(R: Run, d: number): void {
  const P = R.P, H = R.cfg.hero;
  if (P.inv > 0 || R.over) return;
  R.hits++;
  let dd = d * 0.92 * (1 - H.hstat.armor.v * (P.st.armor || 0)) * (1 - (R.GS.dr || 0)); R.RUN.taken += dd;
  if (P.sh > 0) {
    const S = P.skills.shield; if (S && S.on.harden) dd *= 1 - Math.min(0.5, 0.15 * S.on.harden);
    const ab = Math.min(P.sh, dd); P.sh -= ab; dd -= ab;
    if (P.sh <= 0.01) { P.sh = 0; shieldBreak(R); }
    if (dd <= 0) { P.flash = 0.05; return; }
  }
  P.hp -= dd; P.flash = 0.1; P.hacc += dd; R.sfx('hurt');
  if (R.every('hurtBig', 0.5)) {                                       // 整套受伤反馈半秒最多一次：红字、火花、颜色错开、震屏、顿帧、振动
    R.ev({ k: 'shake', a: 0.3 }); R.ev({ k: 'stop', s: 0.04 }); R.ev({ k: 'hurt', d: dd, big: true, acc: Math.max(1, Math.round(P.hacc)) }); R.ev({ k: 'vib', ms: 60 }); P.hacc = 0;
  } else { R.ev({ k: 'shake', a: 0.04 }); R.ev({ k: 'hurt', d: dd, big: false, acc: 0 }); }
  if (P.hp <= 0 && !R.driver) { R.deaths++; P.hp = 0; R.over = { won: false }; return; }   // 倒下：弹出复活 / 结算
  if (P.hp <= 0) {                                                     // 机器人：直接满血爬起来
    R.deaths++; P.hp = P.max; P.inv = H.revive.autoInv; R.banner('revive'); R.ev({ k: 'fx', kind: 'revive', x: P.x, y: P.y });
    clearAround(R);
  }
}

/** 复活时清场：身边的小怪直接死，精英和首领推开 */
export function clearAround(R: Run): void {
  const P = R.P;
  R.grid.near(P.x, P.y, R.cfg.hero.revive.clearR, (e, dx, dy) => { if (e.def.boss || e.def.elite) { e.kx += dx * 2; e.ky += dy * 2; } else raw(R, e, 1e9, dx, dy); });
}

/** 兵挨打（e = 打它的怪，有反伤就打回去） */
export function hurtAlly(R: Run, a: Ally, d: number, e?: Mob): void {
  const dd = d * R.cfg.army.army.taken * (a.role === 'tank' ? 0.7 : 1) * (R.TRI ? 0.85 : 1);
  R.aIn += dd; a.hp -= dd; a.flash = 0.08;
  if (e && has(a, 'thorns')) { R.BYA = true; hit(R, e, a.dmg * 0.6, 'none', e.x - a.x, e.y - a.y, 3); R.BYA = false; }
}
