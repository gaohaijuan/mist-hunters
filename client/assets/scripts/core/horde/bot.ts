// 自动走位机器人（照样机 ?auto=1 的 autopilot / teleEscape / autoIdx 和 shopStep 里的自动招兵）：能无头打完整一局。
// plan：army 全招兵（默认）、gear 全开装备箱、mix 两边都花、none 不花钱（样机 ?plan=）；lairHunt：没首领时去打巢穴（?lair=hunt）；ads：凑对刷新能看就看（?ads=1）
import type { Card, Mob, Popup } from './types';
import type { Driver, Run } from './run';
import { alive } from './spawn';
import { cluster, trailLen } from './skills';
import { nearest } from './grid';
import { teleIn } from './bosses';
import { adPair, armyN, buy, capN, pairCands, price, rerollCost, setTier, tierMax } from './army';
import { buyChest } from './bosses';

const hyp = Math.hypot, TAU = Math.PI * 2, clamp = (v: number, a: number, b: number) => v < a ? a : v > b ? b : v;

export type BotPlan = 'army' | 'gear' | 'mix' | 'none';
export interface BotOpts { plan?: BotPlan; lairHunt?: boolean; ads?: boolean }

export class Bot implements Driver {
  plan: BotPlan; lairHunt: boolean; ads: boolean;
  private autoE: Mob | null = null; private autoT = 0; private shopT = 0;
  constructor(o: BotOpts = {}) { this.plan = o.plan || 'army'; this.lairHunt = o.lairHunt ?? true; this.ads = !!o.ads; }

  /** 站在预警区里就往外走，快砸了就冲刺 */
  private teleEscape(R: Run): [number, number, boolean] | null {
    const P = R.P;
    for (const z of R.tele) {
      if (!teleIn(z, P.x, P.y, 0.9)) continue; const left = z.t0 + z.w - R.t; let ex: number, ey: number;
      if (z.sh === 'c') { ex = P.x - z.x; ey = P.y - z.y; }
      else if (z.sh === 'o') { const dx = P.x - z.x, dy = P.y - z.y, d = hyp(dx, dy) || 1, s0 = d < (z.r1! + z.r2!) / 2 ? -1 : 1; ex = dx / d * s0; ey = dy / d * s0; }
      else if (z.sh === 'l') { const s0 = (-(P.x - z.x) * z.uy! + (P.y - z.y) * z.ux!) >= 0 ? 1 : -1; ex = -z.uy! * s0; ey = z.ux! * s0; }
      else { const s0 = Math.sin(Math.atan2(P.y - z.y, P.x - z.x) - z.ang!) >= 0 ? 1 : -1; ex = -Math.sin(z.ang!) * s0; ey = Math.cos(z.ang!) * s0; }
      const l = hyp(ex, ey) || 1; return [ex / l, ey / l, left < 0.35];
    }
    return null;
  }

  steer(R: Run): void {
    const P = R.P, I = R.input, N = R.N, t = R.t;
    { const esc = this.teleEscape(R); if (esc) { I.mx = esc[0]; I.my = esc[1]; if (esc[2] && P.dashCd <= 0) R.dash(); return; } }   // 先躲首领的预警区
    if (this.lairHunt && !R.boss) {                                    // 走到巢穴首领身边再照常打
      let best: Mob | null = null, bd = 1e9; for (const L of R.lairs) if (L.e) { const d = hyp(L.e.x - P.x, L.e.y - P.y); if (d < bd) { bd = d; best = L.e; } }
      if (best && bd > 6) { I.mx = (best.x - P.x) / bd; I.my = (best.y - P.y) / bd; return; }
    }
    if (P.skills.loop) {                                               // 光圈：挑一群怪绕着转圈，半径按光痕长度能合上的圈来定
      if (t > this.autoT || !this.autoE || this.autoE.dead) { this.autoE = cluster(R) || nearest(R.ents, P.x, P.y, 20); this.autoT = t + 2.5; }
      const E = this.autoE;
      if (E) {
        const R0 = Math.min(5, 0.8 * R.cfg.hero.spd * trailLen(R) / TAU), dx = P.x - E.x, dy = P.y - E.y, d = hyp(dx, dy) || 1, k = clamp((R0 - d) / R0, -1, 1) * 1.5;
        let ax = -dy / d + dx / d * k, ay = dx / d + dy / d * k, rx = 0, ry = 0;
        R.grid.near(P.x, P.y, 2.2, (e, ex, ey) => { const q = hyp(ex, ey) || 0.1; rx -= ex / (q * q); ry -= ey / (q * q); }); ax += rx * 0.6; ay += ry * 0.6;
        const l = hyp(ax, ay) || 1; I.mx = ax / l; I.my = ay / l;
        if (P.dashCd <= 0) { let cl = 0; R.grid.near(P.x, P.y, 2.0, () => cl++); if (cl >= 2 * N) R.dash(); }
        if (R.charge >= R.burstNeed() && alive(R) > 30 * N) R.burst();
        return;
      }
    }
    let rx = 0, ry = 0, c = 0; R.grid.near(P.x, P.y, 8, (e, dx, dy) => { const d = hyp(dx, dy) || 0.1; rx -= dx / (d * d); ry -= dy / (d * d); c++; });   // 躲开身边的怪，顺带绕圈
    const w = t * 0.35; let ax = Math.cos(w), ay = Math.sin(w);
    if (c) { const l = hyp(rx, ry) || 1; ax = rx / l - ry / l * 0.7 + ax * 0.25; ay = ry / l + rx / l * 0.7 + ay * 0.25; }
    const l = hyp(ax, ay) || 1; I.mx = ax / l; I.my = ay / l;
    if (P.dashCd <= 0) { let cl = 0; R.grid.near(P.x, P.y, 2.4, () => cl++); if (cl >= 2 * N) R.dash(); }
    if (R.charge >= R.burstNeed() && alive(R) > 30 * N) R.burst();
  }

  /** 新技能优先，其次稀有度高的；血少时拿保命属性；保命技能最多拿 1 个 */
  pickCard(R: Run, cards: Card[]): number {
    const P = R.P, GD = ['shield', 'heal', 'haste'], nG = GD.filter(k => P.skills[k]).length;
    const cs = cards.map(c => c.nw && GD.indexOf(c.id!) >= 0 && nG >= 1 ? Object.assign({}, c, { nw: 0, r: -1 }) : c);
    let b = 0;
    for (let i = 0; i < cs.length; i++) { const c = cs[i], d = cs[b]; if ((c.nw && !d.nw) || (!!c.nw === !!d.nw && c.r > d.r) || (c.st && !d.nw && P.hp < P.max * 0.6)) b = i; }
    return b;
  }

  /** 弹窗一律选第一个（装备已按好坏排过） */
  pickPop(_R: Run, _p: Popup): number { return 0; }

  /** 每 0.5 秒花一次金币：能配对的先买，其次有空位就买，钱多了刷新 */
  shop(R: Run, dt: number): void {
    const plan = this.plan; if (plan === 'none') return;
    this.shopT -= dt; if (this.shopT > 0) return; this.shopT = 0.5;
    if (plan === 'gear') { if (R.gold >= R.chestP) buyChest(R); return; }
    if (plan === 'mix' && R.spentG < R.spent && R.gold >= R.chestP && (armyN(R) >= capN(R) || R.gold >= R.chestP + price(R, R.tier + 1))) { buyChest(R); return; }   // mix：先凑对招兵，队伍满了或钱多出来就开装备箱
    const full = armyN(R) >= capN(R), ms = R.allies.length ? Math.min(...R.allies.map(a => a.star)) : 1;   // 满了就切到场上最低星那档去凑对；没满、钱够就招最高星
    if (full) { const w = clamp(ms - 1, 0, tierMax(R)); if (R.tier !== w) setTier(R, w); } else if (R.tier < tierMax(R) && R.gold > price(R, tierMax(R) + 1) * 1.5) setTier(R, tierMax(R));
    const idx = R.shop.findIndex(c => c && R.allies.some(a => a.di === c.di && a.star === c.star));
    if (idx >= 0 && R.gold >= price(R, R.shop[idx]!.star)) return buy(R, idx);
    if (armyN(R) < capN(R) && R.gold >= price(R, R.tier + 1)) return buy(R, 0);
    if (plan === 'mix' && full && R.gold >= R.chestP) return buyChest(R);
    if (this.ads && R.RUN.ads.pair < R.cfg.economy.ads.pair && R.t > 240 && pairCands(R).some(c => R.gold >= price(R, c.star))) return adPair(R);
    if (R.gold >= price(R, R.tier + 1) * (full ? 1 : 2) + rerollCost(R)) R.reroll();
  }
}
