// 压力样机（docs/00 第 7 节的关口）：300 只怪 + 200 发弹道 + 伤害数字，看 Cocos 网页包和中低端安卓机能不能稳定 60 帧、最低 45。
// 唯一挂在场景里的脚本，画布、相机、所有精灵都由代码生成（照底座的做法）。所有图在一张图集里，好让引擎合批成一两次绘制。
// 子弹穿透 3 只，好让场上一直有约 B 发。
// 池子里的节点不开关（active 反复切换会打断合批，实测数字一多绘制次数从 2 涨到 110 以上），藏起来用缩放 0。
// 网址参数：?n=怪数 &b=弹道数 &sort=0 关掉按 y 排遮挡 &shadow=0 不画影子 &num=0 不出伤害数字 &stats=0 不显示左上角数字
import { _decorator, Camera, Canvas, Color, Component, JsonAsset, Label, Layers, Node, Rect, ResolutionPolicy, Size, Sprite, SpriteFrame, Texture2D, UITransform, Vec2, Widget, director, game, profiler, resources, view } from 'cc';
const { ccclass } = _decorator;

const PPU = 30;                                  // 竖屏一屏宽 25 u = 设计宽 750 像素（docs/04 第 3.1 节）
const UI = Layers.Enum.UI_2D;
// 9 种怪：图集里的名字、显示高度 (u)、出现权重、移速 (u/秒)；高度照 docs/04 第 3.1 节，权重和移速照样机 hook-army
const TYPES: [string, number, number, number][] = [
  ['wisp', 1.4, 30, 3.4], ['bat', 1.1, 10, 5.9], ['beetle', 1.5, 10, 3.6], ['shroom', 1.5, 7, 3.2], ['sprout', 1.4, 5, 3.6],
  ['golem', 2.3, 4, 2.9], ['charger', 1.8, 8, 4.2], ['witch', 1.8, 5, 3.2], ['reaver', 2.0, 4, 3.1],
];
const HERO_H = 2.5;

interface Mon { t: number; x: number; y: number; hp: number; sp: number; ph: number; hit: number; r: number }
interface Bul { n: Node; x: number; y: number; vx: number; vy: number; life: number; last: number; left: number }
interface Num { n: Node; ds: Sprite[]; x: number; y: number; life: number }

function param(name: string, def: number): number {
  try {
    const v = new URLSearchParams((globalThis as { location?: { search: string } }).location?.search ?? '').get(name);
    return v === null || v === '' || isNaN(Number(v)) ? def : Number(v);
  } catch { return def; }
}

@ccclass('Boot')
export class Boot extends Component {
  private frames: Record<string, SpriteFrame> = {};
  private world!: Node;
  private mons: Mon[] = [];
  private monNodes: { n: Node; s: Sprite; ut: UITransform; key: string }[] = [];
  private shadows: Node[] = [];
  private buls: Bul[] = [];
  private bulFree: Node[] = [];
  private nums: Num[] = [];
  private numFree: Num[] = [];
  private stats!: Label;
  private ready = false;
  private t = 0;
  private hx = 0;
  private hy = 0;
  private fireAcc = 0;
  private frame = 0;
  private order: number[] = [];
  // 网格（2 u 一格，64×64 循环）：找邻居推开、子弹找目标都用它
  private head = new Int32Array(4096);
  private next = new Int32Array(0);
  // 测量
  private last = 0;
  private gaps: number[] = [];
  private simMs: number[] = [];
  private statT = 0;
  private statFrames = 0;
  private hits = 0;
  private readonly N = Math.max(0, Math.min(2000, param('n', 300)));
  private readonly B = Math.max(0, Math.min(2000, param('b', 200)));
  private readonly SORT = param('sort', 1) !== 0;
  private readonly SHADOW = param('shadow', 1) !== 0;
  private readonly NUMS = param('num', 1) !== 0;
  private readonly STATS = param('stats', 1) !== 0;

  protected override onLoad(): void {
    view.setDesignResolutionSize(750, 1334, ResolutionPolicy.FIXED_WIDTH);
    profiler.hideStats();
    game.frameRate = 60;
    const canvas = this.createCanvas();
    this.world = this.layer(canvas, 'world');
    this.stats = this.createStats(canvas);
    resources.load('atlas/texture', Texture2D, (err, tex) => {
      if (err || !tex) { this.fail('图集读不出来：' + (err?.message ?? '')); return; }
      resources.load('atlas_frames', JsonAsset, (err2, js) => {
        if (err2 || !js) { this.fail('图集表读不出来：' + (err2?.message ?? '')); return; }
        const fr = (js.json as { frames: Record<string, { x: number; y: number; w: number; h: number }> }).frames;
        for (const k in fr) {
          const f = fr[k], sf = new SpriteFrame();
          sf.texture = tex;
          sf.rect = new Rect(f.x, f.y, f.w, f.h);
          sf.originalSize = new Size(f.w, f.h);
          sf.offset = new Vec2(0, 0);
          this.frames[k] = sf;
        }
        this.build();
      });
    });
  }

  private createCanvas(): Node {
    const canvasNode = new Node('Canvas');
    canvasNode.layer = UI;
    canvasNode.addComponent(UITransform);
    this.node.scene.addChild(canvasNode);
    const cameraNode = new Node('Camera');
    cameraNode.layer = UI;
    cameraNode.setPosition(0, 0, 1000);
    canvasNode.addChild(cameraNode);
    const camera = cameraNode.addComponent(Camera);
    camera.projection = Camera.ProjectionType.ORTHO;
    camera.visibility = UI;
    camera.clearFlags = Camera.ClearFlag.SOLID_COLOR;
    camera.clearColor = new Color(143, 208, 106, 255);   // 草地 #8FD06A（docs/04 第 8 节：地面亮、低对比）
    camera.near = 1;
    camera.far = 2000;
    const canvas = canvasNode.addComponent(Canvas);
    canvas.cameraComponent = camera;
    const w = canvasNode.addComponent(Widget);
    w.isAlignTop = w.isAlignBottom = w.isAlignLeft = w.isAlignRight = true;
    w.top = w.bottom = w.left = w.right = 0;
    return canvasNode;
  }

  private layer(parent: Node, name: string): Node {
    const n = new Node(name);
    n.layer = UI;
    n.addComponent(UITransform);
    parent.addChild(n);
    return n;
  }

  private createStats(canvas: Node): Label {
    const n = new Node('stats');
    n.layer = UI;
    canvas.addChild(n);
    const ut = n.addComponent(UITransform);
    ut.setAnchorPoint(0, 1);
    ut.setContentSize(720, 200);
    const vs = view.getVisibleSize();
    n.setPosition(-vs.width / 2 + 16, vs.height / 2 - 16);
    const l = n.addComponent(Label);
    l.fontSize = 24;
    l.lineHeight = 30;
    l.color = new Color(20, 30, 20, 255);
    l.horizontalAlign = Label.HorizontalAlign.LEFT;
    l.verticalAlign = Label.VerticalAlign.TOP;
    l.overflow = Label.Overflow.NONE;
    l.string = '读图集…';
    n.active = this.STATS;
    return l;
  }

  private fail(msg: string): void {
    this.stats.node.active = true;
    this.stats.string = msg;
    (globalThis as Record<string, unknown>).hbStress = { error: msg };
  }

  private sprite(parent: Node, key: string, w: number, h: number): { n: Node; s: Sprite; ut: UITransform } {
    const n = new Node(key);
    n.layer = UI;
    const s = n.addComponent(Sprite);
    s.sizeMode = Sprite.SizeMode.CUSTOM;
    s.type = Sprite.Type.SIMPLE;
    s.trim = false;
    s.spriteFrame = this.frames[key];
    const ut = n.getComponent(UITransform)!;
    ut.setContentSize(w, h);
    parent.addChild(n);
    return { n, s, ut };
  }

  private size(key: string, hu: number): [number, number] {
    const f = this.frames[key].rect;
    const h = hu * PPU;
    return [h * f.width / f.height, h];
  }

  private build(): void {
    const lShadow = this.layer(this.world, 'shadows');
    const lMon = this.layer(this.world, 'mons');
    const lBul = this.layer(this.world, 'bullets');
    const lNum = this.layer(this.world, 'numbers');
    const tot = TYPES.reduce((a, b) => a + b[2], 0);
    let seed = 7;
    const rnd = (): number => (seed = (seed * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < this.N; i++) {
      let r = rnd() * tot, t = 0;
      while (r > TYPES[t][2]) { r -= TYPES[t][2]; t++; }
      const m: Mon = { t, x: 0, y: 0, hp: 0, sp: TYPES[t][3], ph: rnd() * 6.28, hit: 0, r: TYPES[t][1] * 0.32 };
      this.spawn(m, rnd() * 6.28, 6 + rnd() * 22);
      this.mons.push(m);
    }
    // 显示用的节点池：按 y 排好序以后，第 i 个节点画第 i 只（不挪节点顺序，只换图）；最后一个位置留给主角
    for (let i = 0; i <= this.N; i++) {
      const key = i < this.N ? TYPES[this.mons[i].t][0] : 'hero_run';
      const [w, h] = i < this.N ? this.size(key, TYPES[this.mons[i].t][1]) : this.size(key, HERO_H);
      if (this.SHADOW) { const sh = this.sprite(lShadow, 'shadow', w * 0.8, w * 0.3); this.shadows.push(sh.n); }
      const o = this.sprite(lMon, key, w, h);
      o.ut.setAnchorPoint(0.5, 0.08);
      this.monNodes.push({ ...o, key });
    }
    for (let i = 0; i < this.B + 20; i++) { const o = this.sprite(lBul, 'bullet', 0.9 * PPU, 0.9 * PPU); o.n.setScale(0, 0); this.bulFree.push(o.n); }
    if (this.NUMS) for (let i = 0; i < 150; i++) {
      const n = new Node('num');
      n.layer = UI;
      n.addComponent(UITransform);
      lNum.addChild(n);
      const ds: Sprite[] = [];
      for (let d = 0; d < 3; d++) { const o = this.sprite(n, 'd0', 15, 21); o.n.setPosition((d - 1) * 14, 0); ds.push(o.s); }
      n.setScale(0, 0);
      this.numFree.push({ n, ds, x: 0, y: 0, life: 0 });
    }
    this.next = new Int32Array(this.N);
    this.order = this.mons.map((_, i) => i);
    this.ready = true;
  }

  private spawn(m: Mon, a: number, d: number): void {
    m.x = this.hx + Math.cos(a) * d;
    m.y = this.hy + Math.sin(a) * d;
    m.hp = 3 + (m.t === 5 ? 6 : 0);
  }

  private cell(x: number, y: number): number { return ((Math.floor(x / 2) & 63) << 6) | (Math.floor(y / 2) & 63); }

  protected override update(dt: number): void {
    if (!this.ready) return;
    const t0 = performance.now();
    if (this.last) { this.gaps.push(t0 - this.last); if (this.gaps.length > 240) this.gaps.shift(); }
    this.last = t0;
    dt = Math.min(dt, 1 / 20);
    this.t += dt;
    this.frame++;
    // 主角绕一个大圈慢慢走，镜头跟着
    const ha = this.t * 0.22;
    this.hx = Math.cos(ha) * 9;
    this.hy = Math.sin(ha * 1.3) * 7;
    const mons = this.mons, N = mons.length, head = this.head, next = this.next;
    head.fill(-1);
    for (let i = 0; i < N; i++) { const c = this.cell(mons[i].x, mons[i].y); next[i] = head[c]; head[c] = i; }
    // 怪：朝主角走，和身边的怪互相推开
    for (let i = 0; i < N; i++) {
      const m = mons[i];
      let dx = this.hx - m.x, dy = this.hy - m.y;
      const d = Math.hypot(dx, dy) || 1;
      if (d > 40) { this.spawn(m, Math.atan2(-dy, -dx) + Math.PI + (Math.random() - 0.5), 26); continue; }
      let vx = dx / d * m.sp, vy = dy / d * m.sp;
      if (d < 1.2) { vx = -vx * 0.5; vy = -vy * 0.5; }
      const cx = Math.floor(m.x / 2), cy = Math.floor(m.y / 2);
      let px = 0, py = 0;
      for (let ox = -1; ox <= 1; ox++) for (let oy = -1; oy <= 1; oy++) {
        for (let j = head[(((cx + ox) & 63) << 6) | ((cy + oy) & 63)]; j >= 0; j = next[j]) {
          if (j === i) continue;
          const o = mons[j], ex = m.x - o.x, ey = m.y - o.y, q = ex * ex + ey * ey, rr = m.r + o.r;
          if (q < rr * rr && q > 1e-6) { const k = (rr - Math.sqrt(q)) / Math.sqrt(q); px += ex * k; py += ey * k; }
        }
      }
      m.x += vx * dt + px * 0.5;
      m.y += vy * dt + py * 0.5;
      if (m.hit > 0) m.hit -= dt;
      dx = dy = 0;
    }
    // 子弹：一直往外打，场上大约 B 发
    const LIFE = 1.4, SPD = 14;
    this.fireAcc += dt * this.B / LIFE;
    while (this.fireAcc >= 1 && this.bulFree.length) {
      this.fireAcc -= 1;
      const a = this.t * 7.3 + this.buls.length * 2.39996;
      const n = this.bulFree.pop()!;
      n.setScale(1, 1);
      this.buls.push({ n, x: this.hx, y: this.hy + 1, vx: Math.cos(a) * SPD, vy: Math.sin(a) * SPD, life: LIFE, last: -1, left: 3 });
    }
    for (let i = this.buls.length - 1; i >= 0; i--) {
      const b = this.buls[i];
      b.x += b.vx * dt; b.y += b.vy * dt; b.life -= dt;
      let hit = -1;
      for (let j = head[this.cell(b.x, b.y)]; j >= 0; j = next[j]) {
        const o = mons[j], ex = b.x - o.x, ey = b.y - o.y - o.r, rr = o.r + 0.35;
        if (j !== b.last && ex * ex + ey * ey < rr * rr) { hit = j; break; }
      }
      if (hit >= 0) {
        const o = mons[hit];
        o.hp--; o.hit = 0.12; this.hits++; b.last = hit; b.left--;
        if (this.NUMS) this.number(o.x, o.y + TYPES[o.t][1], 12 + ((this.hits * 37) % 180));
        if (o.hp <= 0) this.spawn(o, Math.random() * 6.28, 24 + Math.random() * 6);
      }
      if (b.left <= 0 || b.life <= 0) { b.n.setScale(0, 0); this.bulFree.push(b.n); this.buls[i] = this.buls[this.buls.length - 1]; this.buls.pop(); }
    }
    for (let i = this.nums.length - 1; i >= 0; i--) {
      const u = this.nums[i];
      u.life -= dt;
      if (u.life <= 0) { u.n.setScale(0, 0); this.numFree.push(u); this.nums[i] = this.nums[this.nums.length - 1]; this.nums.pop(); }
    }
    const t1 = performance.now();
    this.draw();
    const t2 = performance.now();
    this.simMs.push(t2 - t0);
    if (this.simMs.length > 240) this.simMs.shift();
    this.report(dt, t1 - t0, t2 - t1);
  }

  private number(x: number, y: number, v: number): void {
    let u = this.numFree.pop();
    if (!u) { u = this.nums.shift(); if (!u) return; }
    const s = String(v);
    for (let d = 0; d < 3; d++) {
      const ch = s[d - (3 - s.length)];
      const sp = u.ds[d];
      sp.node.setScale(ch !== undefined ? 1 : 0, ch !== undefined ? 1 : 0);
      if (ch !== undefined) sp.spriteFrame = this.frames['d' + ch];
    }
    u.x = x; u.y = y; u.life = 0.6;
    this.nums.push(u);
  }

  private draw(): void {
    this.world.setPosition(-this.hx * PPU, -this.hy * PPU);
    const mons = this.mons, N = mons.length;
    // 遮挡：每 3 帧按 y 排一次，靠下的后画
    if (this.SORT && this.frame % 3 === 0) this.order.sort((a, b) => mons[b].y - mons[a].y);
    let heroAt = N;
    if (this.SORT) { heroAt = 0; while (heroAt < N && mons[this.order[heroAt]].y > this.hy) heroAt++; }
    for (let k = 0, slot = 0; k <= N; k++) {
      const isHero = k === heroAt;
      const i = isHero ? -1 : this.order[k < heroAt ? k : k - 1];
      const o = this.monNodes[slot];
      const key = isHero ? 'hero_run' : TYPES[mons[i].t][0];
      if (o.key !== key) {
        o.key = key;
        o.s.spriteFrame = this.frames[key];
        const [w, h] = this.size(key, isHero ? HERO_H : TYPES[mons[i].t][1]);
        o.ut.setContentSize(w, h);
        if (this.SHADOW) this.shadows[slot].getComponent(UITransform)!.setContentSize(w * 0.8, w * 0.3);
      }
      const x = isHero ? this.hx : mons[i].x, y = isHero ? this.hy : mons[i].y;
      o.n.setPosition(x * PPU, y * PPU);
      if (this.SHADOW) this.shadows[slot].setPosition(x * PPU, y * PPU);
      if (!isHero) {
        const m = mons[i], b = Math.sin(this.t * 9 + m.ph) * 0.06, sq = m.hit > 0 ? 0.18 : 0;
        o.n.setScale((m.x < this.hx ? 1 : -1) * (1 + sq - b * 0.5), 1 - sq + b);
      } else o.n.setScale(Math.cos(this.t * 0.22) < 0 ? 1 : -1, 1 + Math.sin(this.t * 14) * 0.04);
      slot++;
    }
    for (const b of this.buls) b.n.setPosition(b.x * PPU, b.y * PPU);
    for (const u of this.nums) {
      const k = 1 - u.life / 0.6;
      u.n.setPosition(u.x * PPU, (u.y + k * 1.2) * PPU);
      const s = k < 0.15 ? 0.6 + k / 0.15 * 0.8 : 1.4 - Math.min(0.4, (k - 0.15) * 1.2);
      u.n.setScale(s, s);
    }
  }

  private report(dt: number, sim: number, nodes: number): void {
    this.statT += dt;
    this.statFrames++;
    if (this.statT < 0.5) return;
    const g = [...this.gaps].sort((a, b) => a - b);
    const p95 = g.length ? g[Math.floor(g.length * 0.95)] : 0;
    const worst = g.length ? g[g.length - 1] : 0;
    const avg = g.length ? g.reduce((a, b) => a + b, 0) / g.length : 0;
    const js = this.simMs.reduce((a, b) => a + b, 0) / Math.max(1, this.simMs.length);
    const dc = director.root?.device?.numDrawCalls ?? -1;
    const over = this.gaps.filter((x) => x > 1000 / 45).length;
    const st = {
      fps: Math.round(this.statFrames / this.statT * 10) / 10, avgMs: +avg.toFixed(2), p95Ms: +p95.toFixed(2), worstMs: +worst.toFixed(2), over45: over,
      jsMs: +js.toFixed(2), simMs: +sim.toFixed(2), nodeMs: +nodes.toFixed(2), drawCalls: dc,
      mons: this.mons.length, buls: this.buls.length, nums: this.nums.length, t: Math.round(this.t),
    };
    (globalThis as Record<string, unknown>).hbStress = st;
    if (this.STATS) this.stats.string = `帧率 ${st.fps}  平均 ${st.avgMs} ms  P95 ${st.p95Ms}  最慢 ${st.worstMs}\n慢于 45 帧 ${over}/${g.length}  脚本 ${st.jsMs} ms  绘制次数 ${dc}\n怪 ${st.mons}  弹道 ${st.buls}  数字 ${st.nums}  ${st.t} 秒`;
    this.statT = 0;
    this.statFrames = 0;
  }
}
