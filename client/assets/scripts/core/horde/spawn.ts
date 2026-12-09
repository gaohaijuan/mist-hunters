// 刷怪（docs/02 第 4 节；照样机 spawnPos / spawn / pickKind / spawnTick）。数量档 N：只数 ×N，单只生命、伤害、经验 ÷N
import type { Mob } from './types';
import type { Run } from './run';

const TAU = Math.PI * 2, clamp = (v: number, a: number, b: number) => v < a ? a : v > b ? b : v;

export function curve(c: number[], m: number): number { return 1 + c[0] * m + c[1] * m * m + c[2] * m * m * m; }

/** 从主角出发朝角度 a 到屏幕边缘的距离 */
export function edge(R: Run, a: number): number { return Math.min((R.VW / 2) / Math.abs(Math.cos(a) || 1e-6), (R.VH / 2) / Math.abs(Math.sin(a) || 1e-6)); }

export function spawnPos(R: Run, bias: number): [number, number] {
  const P = R.P;
  const a = (P.moving && R.rnd() < bias) ? P.ma + R.rr(-1.2, 1.2) : R.rr(0, TAU), d = Math.max(edge(R, a), Math.min(R.VW, R.VH) * 0.75) + R.rr(2, 5);   // 不往前方偏刷，竖直方向刷远一点
  return [P.x + Math.cos(a) * d, P.y + Math.sin(a) * d];
}

export function spawn(R: Run, di: number, x: number, y: number): Mob {
  const C = R.cfg, M = C.mobs, d = M.defs[di], m = R.t / 60, small = !d.elite && !d.boss, ZC = M.zc, BS = C.bosses.bosses, BK = C.bosses.bossK;
  let hp: number, dmg: number, spd: number;
  if (d.boss) {                                                        // 无尽：随机一个本章首领，每来一个血 +50%
    const inCh = R.bossIdx < BS.length, bi = inCh ? R.bossIdx : R.RUN.endBi, b = BS[bi], em = inCh ? 1 : 1 + BK.endlessHp * R.RUN.endK;
    hp = b.hp * BK.hpBase * ZC * BK.hpX[Math.min(R.bossIdx, BK.hpX.length - 1)] * em; dmg = b.dmg * Math.sqrt(ZC) * (1 + 0.15 * (em - 1)); spd = b.spd;
  } else {
    hp = d.hp * (d.elite ? 4.8 * curve(M.curves.pe, m) : 4.95 * curve(M.curves.pm, m)) * ZC / (small ? R.N : 1);
    dmg = d.dmg * (d.elite ? 1 : 1.25) * curve(M.curves.qm, m) * Math.sqrt(ZC) / (small ? R.N : 1);
    spd = d.spd * M.mobSpd;
  }
  const e: Mob = {
    id: ++R.nextId, di, def: d, x, y, r: d.r, hp, max: hp, dmg, spd, iv: d.iv, atk: d.iv * 0.5, cast: d.iv * 0.6, kx: 0, ky: 0, flash: 0,
    frz: 0, burn: 0, bt: 0, bdps: 0, ch: 0, cht: 0, shk: 0, rcd: 0, dead: 0, ph: R.rr(0, 6), aura: false, fa: 0, fc: 0, ft: 0,
    chg: 0, cvx: 0, cvy: 0, dx: 0, dy: 0, el: 'none', lw: 0, lrest: 0, lax: 0, lay: 0, byA: false, ramT: -9,
    bi: 0, bw: 0, bcd: 0, blast: '', casts: 0, lct: -1, rage: false, t0: 0, lair: null,
  };
  R.ents.push(e); return e;
}

export function pickKind(R: Run, m: number, cheap?: boolean): number {
  const D = R.cfg.mobs.defs, NK = R.cfg.mobs.nk; let tot = 0; const w: number[] = [];
  for (let i = 0; i < NK; i++) { const d = D[i]; let v = 0; if (d.t0 <= m && (!cheap || d.cost <= 1.2)) v = Math.min(1 + 0.5 * Math.max(0, m - d.t0), 4) / d.cost * (d.ranged ? 3 : 1); w.push(v); tot += v; }
  let r = R.rnd() * tot; for (let i = 0; i < NK; i++) { r -= w[i]; if (r <= 0) return i; } return 0;
}

export function alive(R: Run): number { let n = 0; for (let i = 0; i < R.ents.length; i++) if (!R.ents[i].dead) n++; return n; }

export function spawnTick(R: Run, dt: number, m: number): void {
  const N = R.N, P = R.P, D = R.cfg.mobs.defs, NK = R.cfg.mobs.nk, BDI = R.cfg.mobs.bossDi, BS = R.cfg.bosses.bosses, BK = R.cfg.bosses.bossK;
  const cap = N === 1 ? 50 : N === 2 ? 120 : 180, bk = R.boss ? (R.bossIdx >= 4 ? 0.3 : 0.45) : 1, Rt = 0.6 * (0.9 + 0.32 * m + 0.025 * m * m) * N * bk;
  R.Kc *= Math.exp(-dt / 12); R.budget += dt * Rt * clamp(1.25 * (R.Kc / 12) / Math.max(Rt, 0.001), 1, 3);
  let n = alive(R), made = 0;
  while (R.budget >= 1 && made < 8) { const k = pickKind(R, m), c = D[k].cost; if (c > R.budget) break; if (n >= cap) { R.budget = Math.min(R.budget, c); break; } const p = spawnPos(R, 0); spawn(R, k, p[0], p[1]); R.budget -= c; n++; made++; }
  let smalls = 0; for (let i = 0; i < R.ents.length; i++) if (!R.ents[i].dead && !R.ents[i].def.elite && !R.ents[i].def.boss) smalls++;
  const floor = Math.floor(Math.min((4 + 1.6 * m) * N * bk, 36 * N));
  for (let i = 0; i < Math.min(floor - smalls, 3 * N) && n < cap; i++, n++) { const p = spawnPos(R, 0); spawn(R, pickKind(R, m), p[0], p[1]); }
  if (R.t >= R.nextElite) {
    const c: number[] = []; for (let i = NK; i < BDI; i++) if (D[i].t0 <= m) c.push(i);
    if (c.length && n < cap) { const p = spawnPos(R, 0); spawn(R, c[(R.rnd() * c.length) | 0], p[0], p[1]); R.banner('elite'); }
    R.nextElite = R.t + Math.max(55 - 2.5 * m, 25);
  }
  if (R.RUN.endless && !R.boss && R.t >= R.RUN.endNext) {             // 无尽：每 5 分钟来一个
    R.RUN.endBi = (R.rnd() * BS.length) | 0; R.RUN.endK++; R.RUN.endNext = R.t + BK.endlessEvery;
    const p = spawnPos(R, 0); const b = spawn(R, BDI, p[0], p[1]); b.bi = R.RUN.endBi; b.bcd = BK.firstCast; b.t0 = R.t; R.boss = b;
    R.banner('endlessBoss', { n: R.RUN.endK }); R.ev({ k: 'shake', a: 0.4 });
  }
  if (R.bossIdx < BS.length && m >= BS[R.bossIdx].at && !R.boss) {
    const p = spawnPos(R, 0); const b = spawn(R, BDI, p[0], p[1]); b.bi = R.bossIdx; b.bcd = BK.firstCast; b.t0 = R.t; R.boss = b;
    R.banner('boss'); R.ev({ k: 'shake', a: 0.4 });
  }
  if (R.t >= R.nextWave) {
    let ty = (R.rnd() * 4) | 0; if (ty === R.lastWave) ty = (ty + 1) % 4; R.lastWave = ty; R.nextWave = R.t + Math.max(60 - 1.5 * m, 35);
    const q = 0.6 * N, base = P.moving ? P.ma : R.rr(0, TAU); let k = pickKind(R, m, true);
    if (ty === 0) {                                                    // 兽群包围：移动方向留 70° 缺口，会走位就能冲出去
      const c = Math.max(1, Math.floor((12 + 2.5 * m) * q)); const gap = P.moving ? P.ma : R.rr(0, TAU);
      for (let i = 0; i < c && n < cap; i++) { const a = i / c * TAU, da = Math.abs(((a - gap) % TAU + TAU + Math.PI) % TAU - Math.PI); if (da < 0.61) continue; const d = Math.max(edge(R, a), R.VH * 0.75) + 3; spawn(R, k, P.x + Math.cos(a) * d, P.y + Math.sin(a) * d); n++; }
      R.banner('waveRing');
    }
    else if (ty === 1) {                                               // 兽墙压境
      const c = Math.max(1, Math.floor((10 + 2 * m) * q));
      for (let i = 0; i < c && n < cap; i++, n++) { const a = base - 1.2 + 2.4 * (c > 1 ? i / (c - 1) : 0.5), d = Math.max(edge(R, a), R.VH * 0.75) + 6 + (i % 2) * 1.6; spawn(R, k, P.x + Math.cos(a) * d, P.y + Math.sin(a) * d); }
      R.banner('waveWall');
    }
    else if (ty === 2) {                                               // 兽群冲锋：挑最快的便宜怪横穿
      for (let i = 0; i < NK; i++) if (D[i].t0 <= m && D[i].cost <= 1.2 && D[i].spd > D[k].spd) k = i;
      const c = Math.max(1, Math.floor((10 + 2 * m) * q)), a = base + (R.rnd() < 0.5 ? 1.57 : -1.57) + R.rr(-0.4, 0.4), d = edge(R, a) + 3, row = Math.ceil(c / 2), ux = Math.cos(a), uy = Math.sin(a);
      for (let i = 0; i < c && n < cap; i++, n++) { const col = i % row - (row - 1) / 2, rw = (i / row) | 0, e = spawn(R, k, P.x + ux * (d + rw * 3) - uy * col * 2.6, P.y + uy * (d + rw * 3) + ux * col * 2.6); const v = e.spd * 1.4; e.cvx = -ux * v; e.cvy = -uy * v; e.chg = (2 * d + 12) / v; }
      R.banner('waveCharge');
    }
    else {                                                             // 兽群来袭：一团
      k = pickKind(R, m); let c = Math.floor((5 + 0.8 * m) * q); if (c < 3) c = 2; const a = R.rr(0, TAU), d = edge(R, a) + 4;
      for (let i = 0; i < c && n < cap; i++, n++) { const sa = 2.4 * i, sr = 1 + 1.6 * Math.sqrt(i) * 0.7; spawn(R, k, P.x + Math.cos(a) * d + Math.cos(sa) * sr, P.y + Math.sin(a) * d + Math.sin(sa) * sr); }
      R.banner('waveSwarm');
    }
  }
}
