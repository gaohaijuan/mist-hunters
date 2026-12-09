// 一局的状态和每一步（照样机 prototypes/hook-army 的状态变量、step(dt) 和一局的头尾）。
// 不碰引擎、不读系统时间、随机数只用种子流；画面效果全部变成事件（drainEvents）。
import type { HordeConfig } from './config';
import type { Ally, Card, Chest, HordeEvent, Lair, LootItem, Mob, Orb, Pickup, Popup, RunOver, RunStats, ShopSlot, Shot, SkillState, Tele, TrailPt, Zone, GearOpt } from './types';
import { Rng, lootSeed } from './rng';
import { Grid } from './grid';
import { clearAround, dashMax, emitNum, heroSpd, hit, hurt, hurtAlly, raw, removeDead } from './combat';
import { alive, spawn, spawnPos, spawnTick } from './spawn';
import { burst as doBurst, burstNeed, cast, guardStep, levelUp, makeCards, newSkill, pickCard, trailStep } from './skills';
import * as army from './army';
import * as bosses from './bosses';

const hyp = Math.hypot, TAU = Math.PI * 2;

/** 自动驾驶（机器人）接口：设了就是自动局——开局就计时、升级和弹窗自动选、倒下直接满血爬起来、过关不停 */
export interface Driver {
  /** 每步开头（t 已经加过、移动之前）：写 run.input、可以 run.dash() / run.burst() */
  steer(run: Run, dt: number): void;
  /** 升级三选一选第几张 */
  pickCard(run: Run, cards: Card[]): number;
  /** 弹窗选第几个 */
  pickPop(run: Run, pop: Popup): number;
  /** 兽栏阶段（每步，在兵行动之后）：招兵、开装备箱 */
  shop(run: Run, dt: number): void;
}

export interface RunOpts {
  seed: number;
  /** 一屏宽高（u），影响刷怪位置、哪些怪算在屏幕里。默认 25 × 44.4（9:16） */
  vw?: number; vh?: number;
  driver?: Driver | null;
  /** 升级时立即弹卡（设置项，默认开）；关掉就存着，run.openSaved() 再选 */
  instant?: boolean;
  /** 巢穴首领开关（默认开） */
  lairs?: boolean;
}

export interface Hero {
  x: number; y: number; hp: number; max: number; lv: number; xp: number; dm: number;
  inv: number; flash: number; face: number; ma: number; moving: number;
  dashT: number; dashCd: number; ddx: number; ddy: number;
  sh: number; shMax: number; hotT: number; hotV: number; rushT: number; hacc: number;
  /** 符文增益：到这个时刻为止（spd / rage） */
  buff: Record<string, number>;
  /** 保命属性卡拿了几张（hp / armor） */
  st: Record<string, number>;
  skills: Record<string, SkillState>;
}

export class Run {
  readonly cfg: HordeConfig;
  readonly seed: number;
  readonly VW: number; readonly VH: number;
  /** 数量档 */
  readonly N: number;
  driver: Driver | null;
  instant: boolean;
  lairsOn: boolean;

  /** 输入：移动方向（长度 ≤1，摇杆或键盘） */
  input = { mx: 0, my: 0 };

  // 随机数：rnd 规则，lrnd 战利品 / 洗炼 / 符文种类
  private rng: Rng; private lrng: Rng;
  rnd(): number { return this.rng.next(); }
  lrnd(): number { return this.lrng.next(); }
  rr(a: number, b: number): number { return a + (b - a) * this.rng.next(); }

  // ---- 时间、计数
  t = 0; frame = 0; started = false;
  kills = 0; deaths = 0; hits = 0; aKills = 0; aIn = 0; teleHits = 0; teleN = 0; encN = 0; encT = 0;
  budget = 3; Kc = 0; nextWave = 60; lastWave = -1; nextElite = 240; recycled = 0;
  bossIdx = 0; boss: Mob | null = null;
  charge = 0; burstN = 0; stopT = -9; fxB = 0;
  bossLog: { bi: number; sec: number; casts: number }[] = [];
  lairLog: { sec: number; min: number }[] = [];
  RUN: RunStats = { picks: 0, ads: { skR: 0, skB: 0, gR: 0, gB: 0, pair: 0, wash: 0, revive: 0, settle: 0 }, dbl: false, loot: [], stones: 0, kL: 0, revived: false, wonAt: 0, endless: false, endNext: 0, endK: 0, endBi: 0, dmgHero: 0, dmgAlly: 0, taken: 0, kE: 0, kB: 0 };
  over: RunOver | null = null;

  // ---- 主角
  P: Hero = { x: 0, y: 0, hp: 215, max: 215, lv: 1, xp: 0, dm: 1, inv: 0, flash: 0, face: 1, ma: 0, moving: 0, dashT: 0, dashCd: 0, ddx: 1, ddy: 0, sh: 0, shMax: 0, hotT: 0, hotV: 0, rushT: 0, hacc: 0, buff: {}, st: {}, skills: {} };
  /** 局内装备 */
  gear: { ring: { st: string; v: number }[]; amulet: { st: string; v: number }[] } = { ring: [], amulet: [] };
  /** 装备属性合计（dmg、cd、hp、crit、cdmg、dr、regen、spd、xp、coin、kheal） */
  GS: Record<string, number> = {};
  gearRef = new Map<GearOpt, { st: string; v: number } | null>();
  chestP: number; chestN = 0; spentG = 0; goldIn = 0;

  // ---- 场上的东西
  ents: Mob[] = []; shots: Shot[] = []; orbs: Orb[] = []; zones: Zone[] = []; tele: Tele[] = [];
  delayed: { at: number; fn: () => void }[] = [];
  trail: TrailPt[] = []; loops = 0; capSum = 0; capMax = 0;
  pickups: Pickup[] = []; runeNext: number; magI = 0;
  lairs: Lair[]; lairK = 0;
  chests: Chest[] = [];
  grid = new Grid();
  nextId = 0;

  // ---- 兵和兽栏
  allies: Ally[] = []; downed: { a: Ally; at: number }[] = []; tanks: Ally[] = [];
  buffs: Record<string, number> = {};
  shop: (ShopSlot | null)[] = [null, null, null];
  banned: number[] = []; banLeft: number; tier = 0;
  gold = 0; spent = 0; buys = 0; merges = 0; lostA = 0; best = 1; evos = 0;
  mergeT = 0; chain = 0; chainT = 0; TRI = false; told = 0;
  downBy: Record<string, number> = {};
  /** 兵打的这一下（伤害计算时用） */
  BYA = false;

  // ---- 选择
  /** 当前的升级三选一（null = 没有） */
  cards: Card[] | null = null;
  /** 存着没选的升级次数 */
  pend = 0;
  /** 当前弹窗（装备、兵种能力、四星能力、五星终极），后面排队的在 evoQ */
  evo: Popup | null = null; evoQ: Popup[] = [];
  skFree: number; banSk = new Set<string>(); banG = new Set<string>();

  private events: HordeEvent[] = [];
  private thr: Record<string, number> = {};

  constructor(cfg: HordeConfig, opts: RunOpts) {
    this.cfg = cfg; this.seed = opts.seed | 0;
    this.rng = new Rng(this.seed); this.lrng = new Rng(lootSeed(this.seed));
    this.VW = opts.vw ?? 25; this.VH = opts.vh ?? 25 * 16 / 9;
    this.N = cfg.mobs.density; this.driver = opts.driver || null; this.instant = opts.instant ?? true; this.lairsOn = opts.lairs ?? true;
    this.chestP = cfg.gear.gear.chest0; this.runeNext = cfg.economy.rune.at; this.banLeft = cfg.army.army.bans; this.skFree = cfg.economy.skFree;
    this.lairs = cfg.bosses.lair.pos.map((q, idx) => ({ x: q[0], y: q[1], k: 0, next: cfg.bosses.lair.at, e: null, idx }));
    this.P.hp = this.P.max = cfg.hero.hp0;
    // 开局：自带火球术、兽栏发一手、身边刷 4 × N 只雾灵
    this.P.skills[cfg.skills.start] = newSkill(this, cfg.skills.start, 0);
    army.rollShop(this); this.banner('start');
    for (let i = 0; i < 4 * this.N; i++) { const p = spawnPos(this, 0); spawn(this, 0, p[0], p[1]); }
  }

  // ================= 给界面层用的 =================
  /** 取走这段时间的画面事件 */
  drainEvents(): HordeEvent[] { const e = this.events; this.events = []; return e; }
  /** 要等玩家选（升级卡、弹窗、倒下 / 结算）时 step 不走 */
  get paused(): boolean { return !!(this.cards || this.evo || this.over); }
  get saved(): number { return this.pend; }
  get minutes(): number { return this.t / 60; }

  /** 冲刺：朝走的方向，站着就朝面向 */
  dash(): void {
    const P = this.P, I = this.input; if (P.dashCd > 0 || P.dashT > 0) return;
    const il = hyp(I.mx, I.my); if (il > 0.12) { P.ddx = I.mx / il; P.ddy = I.my / il; } else { P.ddx = P.face; P.ddy = 0; }
    P.dashT = this.cfg.hero.dash.time; P.dashCd = dashMax(this); if (P.skills.haste && P.skills.haste.on.rush) P.rushT = 2; P.inv = Math.max(P.inv, this.cfg.hero.dash.inv);
    this.sfx('dash'); this.ev({ k: 'fx', kind: 'dash', x: P.x, y: P.y + 0.6, ang: Math.atan2(P.ddy, P.ddx) });
  }
  /** 灯爆（攒够击杀才放得出） */
  burst(): void { doBurst(this); }
  burstNeed(): number { return burstNeed(this); }
  /** 升级卡选第 i 张 */
  choose(i: number): void { const c = this.cards; if (!c || !c[i]) return; pickCard(this, c[i]); this.pend--; this.cards = this.pend > 0 ? makeCards(this) : null; }
  /** 关了「立即选卡」时：打开存着的升级 */
  openSaved(): void { if (this.pend > 0 && !this.cards && !this.evo && !this.over) this.cards = makeCards(this); }
  /** 激励位：刷新升级卡（先用免费次数） */
  skRefresh(): void { if (!this.cards) return; if (this.skFree > 0) this.skFree--; else if (this.RUN.ads.skR < this.cfg.economy.ads.skR) this.RUN.ads.skR++; else return; this.cards = makeCards(this); this.sfx('pick'); }
  /** 激励位：屏蔽第 i 张（新技能、保命属性或那条升级这局不再出），重发一手 */
  skBan(i: number): void {
    const c = this.cards && this.cards[i]; if (!c || this.RUN.ads.skB >= this.cfg.economy.ads.skB) return;
    const K = c.nw ? ['sk:' + c.id] : c.st ? ['st:' + c.st] : c.afs ? c.afs.map(a => 'af:' + c.id + ':' + a) : []; if (!K.length) return;
    this.RUN.ads.skB++; for (const k of K) this.banSk.add(k); this.cards = makeCards(this);
  }
  /** 弹窗选第 i 项 */
  popPick(i: number): void { army.popPick(this, i); }
  /** 激励位：刷新装备三选一 */
  gRefresh(): void { const E = this.evo; if (!E || E.kind !== 'gear' || this.RUN.ads.gR >= this.cfg.economy.ads.gR) return; this.RUN.ads.gR++; E.opts = bosses.gearOpts(this); }
  /** 激励位：屏蔽装备第 i 项的属性（这局装备里不再出） */
  gBan(i: number): void { const E = this.evo, o = E && E.kind === 'gear' ? E.opts[i] as GearOpt : null; if (!E || !o || !o.st || this.RUN.ads.gB >= this.cfg.economy.ads.gB) return; this.RUN.ads.gB++; this.banG.add(o.st); E.opts = bosses.gearOpts(this); }
  // 兽栏
  buy(i: number): void { army.buy(this, i); }
  ban(i: number): void { army.ban(this, i); }
  reroll(): void { army.reroll(this); }
  setTier(k: number): void { army.setTier(this, k); }
  adPair(): void { army.adPair(this); }
  buyChest(): void { bosses.buyChest(this); }
  price(star: number): number { return army.price(this, star); }
  rerollCost(): number { return army.rerollCost(this); }
  tierMax(): number { return army.tierMax(this); }
  capN(): number { return army.capN(this); }
  armyN(): number { return army.armyN(this); }
  pairCands(): { di: number; star: number }[] { return army.pairCands(this); }
  // 一局的头尾（docs/01 第 9–11 条）
  /** 倒下后看广告复活（每局 1 次） */
  reviveAd(): void {
    const O = this.over; if (!O || O.won || O.done || this.RUN.revived) return;
    const P = this.P, H = this.cfg.hero.revive; this.RUN.revived = true; this.RUN.ads.revive++; this.over = null; P.hp = P.max * H.adHp; P.inv = H.adInv; this.banner('revive'); this.ev({ k: 'fx', kind: 'revive', x: P.x, y: P.y }); clearAround(this);
  }
  /** 倒下后不复活，去结算 */
  settle(): void { if (this.over && !this.over.won) this.over.done = true; }
  /** 退出本局（直接结算） */
  quit(): void { this.over = { won: false, done: true, quit: true }; }
  /** 战利品页看完，进结算表 */
  finishLoot(): void { if (this.over) this.over.lootDone = true; }
  /** 要不要先看战利品页 */
  get lootPage(): boolean { const O = this.over; return !!O && (O.won || !!O.done) && !O.lootDone && (this.RUN.loot.length > 0 || this.RUN.stones > 0); }
  /** 过关后继续（无尽：每 5 分钟来一个首领） */
  goEndless(): void { if (!this.over || !this.over.won || this.RUN.endless) return; this.over = null; this.RUN.endless = true; this.RUN.endNext = this.t + this.cfg.bosses.bossK.endlessEvery; this.banner('endless'); }
  /** 激励位：结算天赋经验 ×2 */
  adSettle(): void { if (this.RUN.dbl) return; this.RUN.dbl = true; this.RUN.ads.settle++; }
  /** 激励位：战利品洗炼 */
  wash(i: number): void { bosses.wash(this, i); }
  /** 天赋经验各项（存活、击杀、首领、胜利），没乘翻倍 */
  talentParts(): { k: string; v: number }[] { const T = this.cfg.hero.talent; return [{ k: 'alive', v: Math.round(this.t / 60 * T.perMin) }, { k: 'kills', v: Math.round(this.kills / 2 * T.perKill) }, { k: 'boss', v: T.perBoss * this.RUN.kB }, { k: 'win', v: this.RUN.wonAt ? T.win : 0 }]; }
  talentXp(): number { let b = 0; for (const p of this.talentParts()) b += p.v; return b * (this.RUN.dbl ? 2 : 1); }
  /** 升到下一级要的经验 */
  need(lv: number): number { const X = this.cfg.hero.xp; return Math.round((5 + 4 * (lv - 1) + 0.35 * (lv - 1) * (lv - 1)) * (1 + X.k * Math.max(0, lv - 1 - X.n0))); }
  alive(): number { return alive(this); }

  // ================= 规则层内部用 =================
  ev(e: HordeEvent): void { this.events.push(e); }
  banner(key: string, args?: Record<string, string | number>): void { this.ev(args ? { k: 'banner', key, args } : { k: 'banner', key }); }
  /** 节流：key 在 gap 秒内只放行一次 */
  every(key: string, gap: number): boolean { if ((this.thr[key] || -9) + gap > this.t) return false; this.thr[key] = this.t; return true; }
  /** 音效事件（高频的照样机节流） */
  sfx(id: string, a?: number | string): void {
    const gap = SFX_GAP[id]; if (gap && !this.every('s_' + id, gap)) return;
    this.ev(a === undefined ? { k: 'sfx', id } : { k: 'sfx', id, a });
  }
  /** delay 秒后执行 */
  later(delay: number, fn: () => void): void { this.delayed.push({ at: this.t + delay, fn }); }

  /** 走一步（界面层按固定 1/60 秒调；要等玩家选择时不走） */
  step(dt: number): void {
    if (this.paused) return;
    const P = this.P, I = this.input, C = this.cfg;
    if (!this.started) { if (this.driver || hyp(I.mx, I.my) > 0.12 || P.dashT > 0) this.started = true; else return; }   // 原地不动不计时，开始走才开局（docs/01 第 3 节第 1 条）
    this.t += dt; this.frame++; const t = this.t, m = t / 60; this.recycled = 0;
    if (this.frame % 10 === 0) {                                       // 被包围的比例（调手感用）
      let mask = 0; this.grid.near(P.x, P.y, 7, (e, dx, dy) => { mask |= 1 << (((Math.atan2(dy, dx) + Math.PI) / TAU * 8) | 0) % 8; });
      let c = 0; for (let i = 0; i < 8; i++) if (mask >> i & 1) c++; this.encT++; if (c >= 6) this.encN++;
    }
    this.fxB = 26;                                                     // 每帧命中事件的限额
    if (this.driver) this.driver.steer(this, dt);
    if (P.dashT > 0) {                                                 // 最后一步只走剩下的时长，总距离正好 4.5（#18）
      const st = Math.min(dt, P.dashT), v = C.hero.dash.dist / C.hero.dash.time; P.dashT -= st; if (P.dashT < 1e-6) P.dashT = 0;
      P.x += P.ddx * v * st; P.y += P.ddy * v * st; P.moving = 1;
    } else {
      const il = hyp(I.mx, I.my);
      if (il > 0.12) { const k = Math.min(1, il) / il, hs = C.hero.spd * heroSpd(this); P.x += I.mx * k * hs * dt; P.y += I.my * k * hs * dt; P.ma = Math.atan2(I.my, I.mx); P.moving = 1; if (Math.abs(I.mx) > 0.15) P.face = I.mx > 0 ? 1 : -1; }
      else P.moving = 0;
    }
    P.dashCd -= dt; trailStep(this); guardStep(this, dt);
    P.hp = Math.min(P.max, P.hp + (C.hero.regen0 + C.hero.regenLv * (P.lv - 1) + (this.GS.regen || 0)) * dt); P.flash -= dt; P.inv -= dt;
    this.grid.build(this.ents); spawnTick(this, dt, m);
    this.tanks.length = 0; for (const a of this.allies) if (a.taunt) this.tanks.push(a);
    for (const id in P.skills) { const s = P.skills[id]; s.cd -= dt; if (s.cd <= 0) s.cd = cast(this, id, s) ? Math.max(0.25, C.skills.skills[id].cd * 1.4 * s.cdm * (1 - Math.min(0.6, this.GS.cd || 0))) : 0.2; }   // 冷却 = 表冷却 × 1.4 × 技能冷却倍率
    this.mobStep(dt);
    if (this.allies.length) army.allyStep(this, dt);
    army.shopStep(this, dt); bosses.teleStep(this); bosses.lairStep(this); bosses.pickStep(this);
    this.shotStep(dt);
    this.zoneStep();
    const D = this.delayed; for (let i = 0; i < D.length; i++) if (D[i].at <= this.t) { const f = D[i].fn; D[i] = D[D.length - 1]; D.pop(); i--; f(); }
    this.orbStep(dt);
  }

  private mobStep(dt: number): void {
    const P = this.P, C = this.cfg, AURA = C.mobs.aura, LA = C.bosses.lair, ents = this.ents;
    for (let i = 0; i < ents.length; i++) {
      const e = ents[i];
      if (e.dead) { e.dead -= dt; if (e.dead <= 0) { removeDead(this, e); ents[i] = ents[ents.length - 1]; ents.pop(); i--; } continue; }
      e.flash -= dt; e.lrest -= dt;
      if (e.ft > 0) { e.ft -= dt; if (e.ft <= 0) emitNum(this, e); }
      const dx = P.x - e.x, dy = P.y - e.y, d = hyp(dx, dy) || 1; let sp = e.spd;
      if (e.burn > 0) { e.burn -= dt; e.bt -= dt; if (e.bt <= 0) { e.bt = 0.5; raw(this, e, e.bdps * 0.5, 0, 0); if (e.dead) continue; } }
      e.rcd -= dt; e.shk -= dt; if (e.ch > 0) { e.cht -= dt; if (e.cht <= 0) e.ch = 0; sp *= 1 - 0.15 * e.ch; }   // 冰冷每层减速 15%
      if (e.def.boss) { bosses.bossAI(this, e, dt); if (e.bw > 0) sp = 0; }
      if (e.lair && hyp(P.x - e.lair.x, P.y - e.lair.y) > LA.leash) {  // 巢穴首领：主角离开巢穴 12 u 就回去、慢慢回血
        const hx = e.lair.x - e.x, hy = e.lair.y - e.y, hd = hyp(hx, hy); if (hd > 0.4) { e.x += hx / hd * e.spd * dt; e.y += hy / hd * e.spd * dt; }
        e.hp = Math.min(e.max, e.hp + e.max * 0.08 * dt); sp = 0; e.atk = Math.max(e.atk, 0.3);
      }
      if (e.frz > 0) { e.frz -= dt; sp = 0; }
      else if (e.lw > 0) { e.lw -= dt; sp = 0; if (e.lw <= 0) { e.cvx = e.lax * 15; e.cvy = e.lay * 15; e.chg = 0.55; e.lrest = 2.4; } }   // 冲角兽：蓄力 0.5 秒再直线冲
      else if (e.chg > 0) { e.chg -= dt; e.x += e.cvx * dt; e.y += e.cvy * dt; sp = e.spd; }
      else if (e.def.ranged && d < 13) {                               // 远程怪：站住射（雾巫一次 3 发）
        sp = 0; e.cast -= dt;
        if (e.cast <= 0 && d < 14) { e.cast = e.iv; const a0 = Math.atan2(dy, dx), nn = e.def.shots || 1; for (let j = 0; j < nn; j++) { const a = a0 + (j - (nn - 1) / 2) * 0.28; const sh: Shot = { ty: 2, x: e.x, y: e.y - 0.6, vx: Math.cos(a) * 11, vy: Math.sin(a) * 11, life: 2.6, dmg: e.dmg }; this.shots.push(sh); this.ev({ k: 'shot', shot: sh }); } }
      }
      else if (e.def.lunge && e.lrest <= 0 && d < 8 && d > 2.5) { e.lw = 0.5; e.lax = dx / d; e.lay = dy / d; sp = 0; }
      else {
        const tk = this.tanks.length ? army.taunter(this, e) : null;
        if (tk) { const tx = tk.x - e.x, ty = tk.y - e.y, td = hyp(tx, ty) || 1; if (td > e.r + tk.r * 0.8) { e.x += tx / td * sp * dt; e.y += ty / td * sp * dt; } }
        else { e.x += dx / d * sp * dt; e.y += dy / d * sp * dt; }
      }
      e.x += e.kx * dt; e.y += e.ky * dt; const kd = Math.exp(-9 * dt); e.kx *= kd; e.ky *= kd; e.ph += dt * (sp > 0 ? 9 : 0);
      const er = e.r; this.grid.near(e.x, e.y, er * 0.2, (o, ox, oy) => { if (o !== e) { const dd = hyp(ox, oy) || 0.01, mn = (er + o.r) * 0.82; if (dd < mn) { const p = (mn - dd) * 0.35; e.x -= ox / dd * p; e.y -= oy / dd * p; } } });
      e.atk -= dt;
      if (e.atk <= 0 && !e.def.ranged && e.frz <= 0) {                 // 碰到主角打主角，碰到兵就打兵
        if (d <= er + 1.0) { e.atk = e.iv; hurt(this, e.dmg); }
        else if (this.allies.length) { for (const a of this.allies) { const q = er + a.r * 0.9 + 0.25; if (Math.abs(a.x - e.x) < q && Math.abs(a.y - e.y) < q && hyp(a.x - e.x, a.y - e.y) < q) { e.atk = e.iv; hurtAlly(this, a, e.dmg, e); break; } } }
      }
      e.aura = d <= AURA + er;
      if (d > hyp(this.VW, this.VH) * 0.8 && this.recycled < 1 && !e.def.boss && !e.def.elite && e.chg <= 0 && e.lw <= 0) { const p = spawnPos(this, 0); e.x = p[0]; e.y = p[1]; this.recycled++; }   // 太远的小怪挪回屏幕边上
    }
  }

  private shotStep(dt: number): void {
    const P = this.P, shots = this.shots;
    for (let i = 0; i < shots.length; i++) {
      const s = shots[i]; let gone = false;
      s.x += s.vx * dt; s.y += s.vy * dt; s.life -= dt;
      if (s.ty === 2) {                                                // 怪的弹：打主角，也打兵
        if (hyp(s.x - P.x, s.y - (P.y - 1)) < 0.9) { hurt(this, s.dmg); gone = true; }
        else for (const a of this.allies) if (hyp(s.x - a.x, s.y - (a.y - a.r)) < a.r + 0.3) { hurtAlly(this, a, s.dmg); gone = true; break; }
      } else {
        let h: Mob | null = null; this.grid.near(s.x, s.y, 0.3, e => { if (!h && e !== s.skip && !(s.hits && s.hits.indexOf(e) >= 0)) h = e; });
        const hm = h as Mob | null;
        if (hm) {
          if (s.ty === 0) { gone = true; hit(this, hm, s.dmg, 'fire', s.vx, s.vy, 5, 0, false, { cdb: s.cdb }); this.grid.near(s.x, s.y, s.child ? 1.4 : 2.3, (o, dx, dy) => { if (o !== hm) hit(this, o, s.dmg * 0.5, 'fire', dx, dy, 4); }); this.ev({ k: 'fx', kind: 'boltBoom', x: s.x, y: s.y, r: s.child ? 1.5 : 2.6 }); if (!s.child) this.ev({ k: 'shake', a: 0.025 }); this.sfx('boom'); }
          else if (s.ty === 5) { gone = true; this.BYA = true; const el = s.el || 'none'; hit(this, hm, s.dmg, el, s.vx, s.vy, 1.5, el === 'frost' ? 1 : 0); if (s.spl) this.grid.near(s.x, s.y, 2, (o, dx, dy) => { if (o !== hm) hit(this, o, s.dmg * 0.5, el, dx, dy, 2); }); this.BYA = false; }   // 远程兵的弹
          else if (s.ty === 3) { gone = true; hit(this, hm, s.dmg, 'storm', s.vx, s.vy, 2, 0, false, { cr: 0.1, cdb: s.cdb }); }
          else { hit(this, hm, s.dmg, 'frost', s.vx, s.vy, 1.5, s.chill); s.hits!.push(hm); if (--s.pierce! < 0) gone = true; }
          if (gone && (s.split || 0) > 0 && !s.child) {               // 分裂：分出的不再分
            const k = 1 + s.split!, b = Math.atan2(s.vy, s.vx), sp = hyp(s.vx, s.vy) * 0.8;
            for (let j = 0; j < k; j++) { const a = b + (k === 1 ? 0 : -0.7 + 1.4 * j / (k - 1)); const c: Shot = { ty: s.ty, x: s.x, y: s.y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, life: 0.45, dmg: s.dmg * 0.4, child: 1, skip: hm, cdb: s.cdb }; shots.push(c); this.ev({ k: 'shot', shot: c }); }
          }
        }
      }
      if (gone || s.life <= 0) { shots[i] = shots[shots.length - 1]; shots.pop(); i--; }
    }
  }

  private zoneStep(): void {                                          // 火雨：一波，每颗落地结算；每只怪每波最多吃 2 颗
    const zones = this.zones;
    for (let i = 0; i < zones.length; i++) {
      const z = zones[i];
      for (let j = 0; j < z.falls.length; j++) {
        const f = z.falls[j]; if (this.t < f.at + f.dur) continue;
        this.ev({ k: 'fx', kind: 'rainDrop', x: f.x, y: f.y, r: z.br }); this.ev({ k: 'shake', a: 0.035 }); this.ev({ k: 'zoom', a: 0.008 }); this.sfx('boom');
        this.grid.near(f.x, f.y, z.br, (e, dx, dy) => { const c = z.hits.get(e) || 0; if (c < 2) { z.hits.set(e, c + 1); hit(this, e, z.dmg, 'fire', dx, dy, 3, 0, true); } });
        if (z.molten) { z.pools.push({ x: f.x, y: f.y, r: 1.8 * Math.sqrt(z.r / 8), end: this.t + 2, next: this.t + 0.5 }); z.end = Math.max(z.end, this.t + 2); }
        z.falls.splice(j, 1); j--;
      }
      for (const q of z.pools) if (this.t >= q.next && this.t < q.end) { q.next += 0.5; this.grid.near(q.x, q.y, q.r, e => hit(this, e, z.dmg * 0.2 * z.molten, 'fire', 0, 0, 0)); }   // 燃烧地面
      if (this.t > z.end && !z.falls.length) { zones.splice(i, 1); i--; }
    }
  }

  private orbStep(dt: number): void {                                 // 经验球：进提灯光圈（或被磁铁吸）就飞过来
    const P = this.P, orbs = this.orbs, AURA = this.cfg.mobs.aura, X = this.cfg.hero.xp;
    for (let i = 0; i < orbs.length; i++) {
      const o = orbs[i], dx = P.x - o.x, dy = P.y - 0.8 - o.y, d = hyp(dx, dy) || 1;
      if (o.mag || d < AURA) {
        o.mag = true; o.sp += 55 * dt; o.x += dx / d * o.sp * dt; o.y += dy / d * o.sp * dt;
        if (d < 0.7 + o.sp * dt) {
          P.xp += o.v * (1 + (this.GS.xp || 0)); this.sfx('pick'); orbs[i] = orbs[orbs.length - 1]; orbs.pop(); i--;
          while (P.xp >= this.need(P.lv) && P.lv < X.maxLv) { P.xp -= this.need(P.lv); levelUp(this); }
        }
      } else { o.x += o.vx * dt; o.y += o.vy * dt; o.vx *= 0.9; o.vy *= 0.9; }
    }
  }
}

const SFX_GAP: Record<string, number> = { kill: 0.045, hit: 0.045, boom: 0.07, zap: 0.08, ice: 0.1, pick: 0.05, hurt: 0.2 };

export type { LootItem };
