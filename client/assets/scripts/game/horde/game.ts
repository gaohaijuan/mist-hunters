// 一局的画面总管：建图层、开局、固定步长推规则层（step(1/60)，帧率掉了最多追 3 步）、顿帧和慢动作、画、自查数字（window.hbGame）。
// 网址参数：?seed= 种子；?auto=1 机器人自动打（&plan=army|gear|mix|none）；?speed=N 每帧多走 N 步（测试用）；?dev=1 显示帧率、绘制次数、脚本耗时、实体数；
//   ?lang=en 英文。截图用：?seek=秒 先无头快进（机器人打），&hold=1 停在那一帧；&tele=1 快进后再走到首领放预警区；
//   ?cards=1 弹升级三选一；?evo=gear|lair|1|4|5 弹装备箱 / 巢穴装备 / 兵种能力 / 四星 / 五星；?over=die|used|end|win|win2 倒下 / 复活用过 / 倒下后结算 / 过关 / 跳过战利品；
//   ?loot=demo|demo9 塞几件战利品；?pause=1 暂停菜单。
import { Color, Label, Node, UIOpacity, director } from 'cc';
import { Bot, Run, type Ally, type BotPlan, type HordeConfig, type Mob } from '../../core/horde/index';
import { SET, qn, qs, t } from './env';
import { FI, GfxLayer, L, LabelLayer, PPU, SpriteLayer, VW, glyphMaybeReset, glyphStat, mkNode, type FrameInfo } from './kit';
import { Fx, type ViewCfg } from './fx';
import { drawWorld } from './world';
import { drawHud } from './hud';
import { drawCards, drawEvo, drawOver, drawPause } from './popups';
import { Plane, type Btn } from './ui';
import { Input } from './input';

export class HordeGame {
  run!: Run; fx!: Fx;
  readonly worldRoot: Node; readonly worldCam: Node;
  readonly lg: SpriteLayer; readonly g1: GfxLayer; readonly le: SpriteLayer; readonly g2: GfxLayer; readonly lf: SpriteLayer; readonly tw: LabelLayer;
  readonly hud: Plane; readonly pop: Plane;
  readonly btn: Record<string, Btn> = {};
  readonly arrows: number[][] = [];
  readonly sortE: Mob[] = []; readonly sortA: Ally[] = [];
  readonly input: Input;
  readonly settings = SET;
  pause = false; banMode: 'sk' | 'g' | null = null; banArm = false; press: { i: number; id: number; t0: number } | null = null; lootPg = 0;
  readonly auto = qs('auto') === '1'; readonly plan = (qs('plan') || 'army') as BotPlan; readonly speed = Math.max(1, Math.min(64, qn('speed', 1) | 0));
  readonly dev = qs('dev') === '1'; readonly touch: boolean; hold = qs('hold') === '1';
  perf = 0; vtime = 0; private acc = 0;
  private devL: Label | null = null;
  private popPrev = false;
  private stat = { t: 0, n: 0, fps: 0, js: 0, jsN: 0, jsAcc: 0, st: 0, stAcc: 0 };

  constructor(root: Node, readonly cfg: HordeConfig, readonly view: ViewCfg) {
    const W = globalThis as any; this.touch = !!(W.matchMedia && W.matchMedia('(pointer: coarse)').matches);
    this.worldRoot = mkNode(root, 'world'); this.worldCam = mkNode(this.worldRoot, 'cam');
    this.lg = new SpriteLayer(this.worldCam, 'ground', false); this.g1 = new GfxLayer(this.worldCam, 'g1', false); this.le = new SpriteLayer(this.worldCam, 'ents', false);
    this.g2 = new GfxLayer(this.worldCam, 'g2', false); this.lf = new SpriteLayer(this.worldCam, 'fx', false); this.tw = new LabelLayer(this.worldCam, 'words', false, true);
    const touch = () => this.touch;
    this.hud = new Plane(root, 'hud', true, this.btn, touch); this.pop = new Plane(root, 'pop', false, this.btn, touch);
    if (this.dev) {
      const n = mkNode(root, 'dev'); const l = n.addComponent(Label); l.fontSize = 22; l.lineHeight = 28; l.color = new Color(255, 255, 255, 255); l.enableOutline = true; l.outlineWidth = 2; l.outlineColor = new Color(0, 0, 0, 255);
      l.horizontalAlign = Label.HorizontalAlign.LEFT; l.overflow = Label.Overflow.NONE; n.addComponent(UIOpacity); this.devL = l;
    }
    this.input = new Input(this);
    this.newRun(qn('seed', 20261207) | 0);
  }

  frameInfo(key: string): FrameInfo { return FI[key] || FI.white; }

  /** 开一局（再来一局也走这里）；按网址参数快进、弹截图用的弹窗 */
  newRun(seed: number): void {
    const seek = qn('seek', 0), bot = this.auto || seek > 0;
    this.run = new Run(this.cfg, { seed, vw: VW, vh: L.VH, driver: bot ? new Bot({ plan: this.plan, ads: qs('ads') === '1' }) : null, instant: SET.instant, lairs: qs('lair') !== '0' });
    this.fx = new Fx(this.run, this.cfg, this.view); this.pause = false; this.banMode = null; this.banArm = false; this.press = null; this.lootPg = 0; this.acc = 0;
    const R = this.run, fx = this.fx;
    if (seek > 0) {
      const n = Math.round(seek * 60);
      for (let i = 0; i < n; i++) { R.step(1 / 60); const ev = R.drainEvents(); if (i > n - 120) { fx.handle(ev); fx.step(1 / 60); } }
      if (qs('tele') === '1') for (let i = 0; i < 60 * 60 && !R.tele.some(z => R.t - z.t0 > z.w * 0.5); i++) { R.step(1 / 60); fx.handle(R.drainEvents()); fx.step(1 / 60); }
      if (!this.auto) R.driver = null;
      fx.cam.x = R.P.x; fx.cam.y = R.P.y;
    }
    this.debugOpen();
  }
  restart(): void { this.newRun((this.run.seed + 1) | 0); }

  private debugOpen(): void {
    const R = this.run, ev = qs('evo'), ov = qs('over'), lo = qs('loot');
    if (qs('cards') === '1') { R.pend = Math.max(1, R.pend); R.driver = null; R.openSaved(); }
    if (ev === 'gear') { R.driver = null; R.gold = Math.max(R.gold, 999); R.buyChest(); }
    else if (ev === 'lair' || ev === '1' || ev === '4' || ev === '5') {   // 这几种弹窗都让规则层自己弹：巢穴首领倒下、开宝箱、合成出四星 / 五星
      R.driver = null; R.started = true; const P = R.P;
      if (ev === 'lair') { const Lr = R.lairs[0]; R.t = Math.max(R.t, this.cfg.bosses.lair.at + 1); P.x = Lr.x + 5; P.y = Lr.y; }
      else if (ev === '1') R.chests.push({ x: P.x + 1, y: P.y, t0: R.t });
      else { const g0 = R.gold, s0 = R.spent, b0 = R.buys; R.gold = 1e9; for (let i = 0; i < 2; i++) { R.shop[0] = { di: 5, star: +ev - 1 }; R.buy(0); } R.gold = g0; R.spent = s0; R.buys = b0; R.shop[0] = { di: 0, star: 1 }; }
      for (let i = 0; i < 600 && !R.evo; i++) { if (ev === 'lair' && R.lairs[0].e) R.lairs[0].e.hp = Math.min(R.lairs[0].e.hp, 1); R.step(1 / 60); this.fx.handle(R.drainEvents()); this.fx.step(1 / 60); }
      this.fx.cam.x = P.x; this.fx.cam.y = P.y;
    }
    if (lo === 'demo') { R.RUN.loot.push({ slot: 'hood', q: 0, aff: [] }, { slot: 'gloves', q: 1, aff: ['crit1'] }, { slot: 'staff', q: 0, aff: [] }); R.RUN.stones = 5; }
    if (lo === 'demo9') { const S = this.cfg.bosses.loot.slots; for (let i = 0; i < 9; i++) R.RUN.loot.push({ slot: S[i % S.length], q: i % 3, aff: [] }); R.RUN.stones = 12; }
    if (ov) {
      R.driver = null;
      if (ov === 'win' || ov === 'win2') { R.RUN.wonAt = R.RUN.wonAt || R.t; R.over = { won: true, lootDone: ov === 'win2' }; }
      else if (ov === 'used') { R.RUN.revived = true; R.over = { won: false }; }
      else if (ov === 'end') R.over = { won: false, done: true };
      else R.over = { won: false };
    }
    if (qs('pause') === '1') this.pause = true;
  }

  // ---------- 界面动作（广告是假的：点了直接给奖励，飘一行「看了广告」）
  adFx(s: string): void { const P = this.run.P; this.fx.floater(P.x, P.y - 3.6, t('ui.adFx', { s }), '#7dffb0', 0.9, 1.0); }
  choose(i: number): void { const R = this.run; if (this.banMode === 'sk') { this.banMode = null; const b = R.RUN.ads.skB; R.skBan(i); if (R.RUN.ads.skB > b) this.adFx(t('ui.adFx.skBan')); return; } R.choose(i); }
  skRefresh(): void { const R = this.run, ad = R.skFree <= 0, b = R.RUN.ads.skR; this.banMode = null; R.skRefresh(); if (ad && R.RUN.ads.skR > b) this.adFx(t('ui.adFx.skR')); }
  popPick(i: number): void {
    const R = this.run, E = R.evo; if (!E) return;
    if (this.banMode === 'g' && E.kind === 'gear') { this.banMode = null; const o = E.opts[i] as { st?: string }, b = R.RUN.ads.gB; R.gBan(i); if (R.RUN.ads.gB > b) this.adFx(t('ui.adFx.gBan', { s: t('gear.stat.' + o.st) })); return; }
    this.banMode = null; R.popPick(i);
  }
  gRefresh(): void { const R = this.run, b = R.RUN.ads.gR; this.banMode = null; R.gRefresh(); if (R.RUN.ads.gR > b) this.adFx(t('ui.adFx.gR')); }
  toggleBan(k: 'sk' | 'g'): void { const R = this.run, A = this.cfg.economy.ads; if (this.banMode === k) this.banMode = null; else if (k === 'sk' ? R.RUN.ads.skB < A.skB : R.RUN.ads.gB < A.gB) this.banMode = k; }
  adPair(): void { const R = this.run, b = R.RUN.ads.pair; R.adPair(); if (R.RUN.ads.pair > b) this.adFx(t('text.ad.pair')); }

  // ---------- 每帧
  private stepOnce(): void {
    const R = this.run;
    if (!this.auto) { R.input.mx = this.input.mx; R.input.my = this.input.my; }
    R.step(1 / 60); this.fx.handle(R.drainEvents()); this.fx.step(1 / 60);
  }
  update(dt: number): void {
    const t0 = performance.now(), R = this.run, fx = this.fx; this.vtime += dt;
    if (!(R.paused || this.pause || this.hold)) {
      const d = Math.min(0.05, dt);
      if (fx.freeze > 0) fx.freeze -= d;
      else {
        this.acc += d * (fx.slowT > 0 ? fx.slowS : 1); fx.slowT -= d;
        let n = 0; while (this.acc >= 1 / 60 && n < 3) { this.stepOnce(); this.acc -= 1 / 60; n++; } if (n === 3) this.acc = 0;
        for (let i = 1; i < this.speed && !R.paused; i++) this.stepOnce();
      }
    }
    fx.handle(R.drainEvents());                                         // 选卡、招兵这些在两步之间发生的事件
    if (this.auto && R.RUN.wonAt && !R.over && R.t > R.RUN.wonAt + 3) R.over = { won: true };   // 自动局：过关 3 秒后进结算（规则层的自动局不停）
    const popNow = !!(R.cards || R.evo || R.over || this.pause); glyphMaybeReset(popNow && !this.popPrev); this.popPrev = popNow;   // 字形图快满了就清；弹窗打开时（暂停中）顺手提前清
    const t1 = performance.now(); this.draw();
    const ms = performance.now() - t0; this.perf += (ms - this.perf) * 0.05; this.stat.stAcc += t1 - t0; this.report(dt, ms);
  }
  private draw(): void {
    const R = this.run; for (const k in this.btn) delete this.btn[k];
    this.hud.begin(); this.pop.begin();
    drawWorld(this); drawHud(this);
    if (this.pause) drawPause(this);
    if (R.over) drawOver(this); else if (R.evo) drawEvo(this); else if (R.cards) drawCards(this);
    this.hud.end(); this.pop.end();
  }
  private report(dt: number, ms: number): void {
    const S = this.stat; S.t += dt; S.n++; S.jsAcc += ms; S.jsN++;
    if (S.t < 0.5) return;
    S.fps = Math.round(S.n / S.t * 10) / 10; S.js = +(S.jsAcc / S.jsN).toFixed(2); S.st = +(S.stAcc / S.jsN).toFixed(2); S.stAcc = 0; S.t = 0; S.n = 0; S.jsAcc = 0; S.jsN = 0;
    const R = this.run, dc = director.root?.device?.numDrawCalls ?? -1;
    let alive = 0; for (const e of R.ents) if (!e.dead) alive++;
    const st = {
      t: Math.round(R.t * 10) / 10, lv: R.P.lv, deaths: R.deaths, over: R.over ? (R.over.won ? 'won' : R.over.done ? 'done' : 'down') : '', wonAt: Math.round(R.RUN.wonAt),
      fps: S.fps, drawCalls: dc, jsMs: S.js, stepMs: S.st, drawMs: +(S.js - S.st).toFixed(2), ents: alive, allies: R.allies.length, kills: R.kills, gold: Math.floor(R.gold), best: R.best, boss: R.bossIdx,
      loot: R.RUN.loot.length, lootPage: R.lootPage, popup: R.cards ? 'cards' : R.evo ? R.evo.kind : '', shots: R.shots.length, parts: this.fx.parts.length, flicks: this.input.flicks,
      glyph: glyphStat(), sprites: this.lg.count + this.le.count + this.lf.count, labels: this.tw.count + this.hud.tx.count + this.pop.tx.count + this.pop.tc.count,
    };
    (globalThis as Record<string, unknown>).hbGame = st;
    if (this.devL) {
      this.devL.string = `${st.fps} fps  draw ${dc}  js ${st.jsMs} ms\nmob ${alive}  ally ${st.allies}  shot ${st.shots}  part ${st.parts}\nsprite ${st.sprites}  label ${st.labels}`;
      const n = this.devL.node; n.setPosition((0.6 - VW / 2) * PPU + 160, (L.VH / 2 - 7.4) * PPU);
    }
  }
}

