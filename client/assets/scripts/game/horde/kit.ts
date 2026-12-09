// 画面工具：坐标换算、颜色、图集、三种「立即模式」图层（精灵、文字、矢量）。
// 每帧 begin() → 按画的顺序取池子里的下一个节点 → end() 把没用到的藏起来。
// 合批要点（照压力样机 prototypes/stress-cocos）：所有精灵一张图集；池子里的节点不开关 active（会打断合批），用缩放 0 藏；
// 同一层里节点顺序不变，第 i 次调用永远画在第 i 个节点上（只换图、换位置）。
import { Color, Director, Graphics, Label, Layers, Node, Rect, Size, Sprite, SpriteFrame, Texture2D, UIOpacity, UITransform, Vec2, director } from 'cc';

/** 竖屏一屏宽 25 u = 设计宽 750 像素（docs/04 第 3.1 节） */
export const PPU = 30;
export const VW = 25;
/** 屏高（u），随屏幕比例（9:16 到 9:21），Boot 里算 */
export const L = { VH: 44.4 };
export const UI_LAYER = Layers.Enum.UI_2D;
export const TAU = Math.PI * 2;
export const clamp = (v: number, a: number, b: number): number => v < a ? a : v > b ? b : v;
export const hyp = Math.hypot;
export const outCubic = (x: number): number => 1 - Math.pow(1 - x, 3);
export const outBack = (x: number, s = 1.7): number => 1 + (s + 1) * Math.pow(x - 1, 3) + s * Math.pow(x - 1, 2);

export function mkNode(parent: Node, name: string): Node {
  const n = new Node(name); n.layer = UI_LAYER; n.addComponent(UITransform); parent.addChild(n); return n;
}

// ---------- 颜色：'#rgb' / '#rrggbb' / 'rgba(r,g,b,a)'，解析结果缓存
const CC: Record<string, Color> = {};
export function hex(h: string): Color {
  let c = CC[h]; if (c) return c;
  c = new Color(255, 255, 255, 255);
  if (h[0] === '#') {
    const s = h.length === 4 ? h[1] + h[1] + h[2] + h[2] + h[3] + h[3] : h.slice(1, 7);
    c.set(parseInt(s.slice(0, 2), 16), parseInt(s.slice(2, 4), 16), parseInt(s.slice(4, 6), 16), 255);
  } else { const m = h.match(/[\d.]+/g); if (m) c.set(+m[0], +m[1], +m[2], Math.round(255 * (m[3] !== undefined ? +m[3] : 1))); }
  return CC[h] = c;
}
const TMP = new Color();
/** 颜色 × 透明度（返回共用的临时对象，赋给组件时会被拷走） */
export function colA(h: string, a = 1): Color { const c = hex(h); TMP.set(c.r, c.g, c.b, Math.round(c.a * clamp(a, 0, 1))); return TMP; }

// ---------- 图集
export interface FrameInfo { x: number; y: number; w: number; h: number; inset?: number; pb?: number; ch?: number }
export const F: Record<string, SpriteFrame> = {};
export const FI: Record<string, FrameInfo> = {};
export function loadFrames(tex: Texture2D, frames: Record<string, FrameInfo>): void {
  for (const k in frames) {
    const f = frames[k], sf = new SpriteFrame();
    sf.texture = tex; sf.rect = new Rect(f.x, f.y, f.w, f.h); sf.originalSize = new Size(f.w, f.h); sf.offset = new Vec2(0, 0);
    if (f.inset) { sf.insetLeft = sf.insetRight = sf.insetTop = sf.insetBottom = f.inset; }
    F[k] = sf; FI[k] = f;
  }
}

// ---------- 坐标：世界层用 u（y 朝下，原点是地图原点）；界面层用 u（左上角是原点）
function px(ui: boolean, x: number): number { return ui ? (x - VW / 2) * PPU : x * PPU; }
function py(ui: boolean, y: number): number { return ui ? (L.VH / 2 - y) * PPU : -y * PPU; }

// ---------- 精灵层
const enum M { SIMPLE = 0, SLICED = 1, FILLED = 2 }
interface SI { n: Node; s: Sprite; ut: UITransform; key: string; mode: number; vis: boolean; ax: number; ay: number }
export class SpriteLayer {
  readonly node: Node;
  private it: SI[] = [];
  private k = 0;
  constructor(parent: Node, name: string, private ui: boolean) { this.node = mkNode(parent, name); }
  begin(): void { this.k = 0; }
  end(): void { for (let i = this.k; i < this.it.length; i++) { const o = this.it[i]; if (o.vis) { o.n.setScale(0, 0, 1); o.vis = false; } } }
  get count(): number { return this.k; }
  private next(key: string, mode: number, ax: number, ay: number): SI {
    let o = this.it[this.k++];
    if (!o) {
      const n = new Node('s'); n.layer = UI_LAYER; const s = n.addComponent(Sprite); s.sizeMode = Sprite.SizeMode.CUSTOM; s.trim = false;
      o = { n, s, ut: n.getComponent(UITransform)!, key: '', mode: -1, vis: true, ax: 0.5, ay: 0.5 }; this.node.addChild(n); this.it.push(o);
    }
    if (o.mode !== mode) {
      o.mode = mode; o.s.type = mode === M.SLICED ? Sprite.Type.SLICED : mode === M.FILLED ? Sprite.Type.FILLED : Sprite.Type.SIMPLE;
      if (mode === M.FILLED) { o.s.fillType = Sprite.FillType.RADIAL; o.s.fillCenter = new Vec2(0.5, 0.5); }
      o.key = '';
    }
    if (o.key !== key) { o.key = key; o.s.spriteFrame = F[key] || F.white; if (mode !== M.SLICED) { const f = FI[key] || FI.white; o.ut.setContentSize(f.w, f.h); } }
    if (o.ax !== ax || o.ay !== ay) { o.ax = ax; o.ay = ay; o.ut.setAnchorPoint(ax, ay); }
    o.vis = true; return o;
  }
  /** 画一张图：(x, y) 是锚点位置，w / h 是显示大小（u，负数 = 翻转），ang 顺时针角度（度） */
  img(key: string, x: number, y: number, w: number, h: number, col: Color, ang = 0, ax = 0.5, ay = 0.5): void {
    const o = this.next(key, M.SIMPLE, ax, ay), f = FI[key] || FI.white;
    o.n.setPosition(px(this.ui, x), py(this.ui, y)); o.n.setScale(w * PPU / f.w, h * PPU / f.h, 1); o.n.angle = -ang; o.s.color = col;
  }
  /** 九宫格：左上角 (x, y)，大小 w × h（u） */
  slice(key: string, x: number, y: number, w: number, h: number, col: Color): void {
    const o = this.next(key, M.SLICED, 0, 1);
    o.ut.setContentSize(Math.max(1, w * PPU), Math.max(1, h * PPU)); o.n.setPosition(px(this.ui, x), py(this.ui, y)); o.n.setScale(1, 1, 1); o.n.angle = 0; o.s.color = col;
  }
  /** 扇形填充（圆钮上的进度圈）：从正上方顺时针填 k */
  fill(key: string, x: number, y: number, w: number, h: number, col: Color, k: number): void {
    const o = this.next(key, M.FILLED, 0.5, 0.5), f = FI[key] || FI.white;
    o.s.fillStart = 0.25; o.s.fillRange = -clamp(k, 0, 1);
    o.n.setPosition(px(this.ui, x), py(this.ui, y)); o.n.setScale(w * PPU / f.w, h * PPU / f.h, 1); o.n.angle = 0; o.s.color = col;
  }
  /** 矩形（白图着色），左上角 (x, y) */
  rect(x: number, y: number, w: number, h: number, col: Color): void { this.img('white', x + w / 2, y + h / 2, w, h, col); }
}

// ---------- 文字层。字号量化到几档（CHAR 缓存按字号 + 颜色 + 描边记字形，档位少才不会把 1024 的共享图塞满），精确大小靠缩放
const QS = [14, 16, 18, 20, 22, 24, 27, 30, 34, 39, 45, 52, 60, 69];
const FONT = 'system-ui, "PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC", "Noto Sans SC", sans-serif';
const OUT = new Color(20, 16, 40, 217);
interface LI { n: Node; l: Label; op: UIOpacity; ut: UITransform; vis: boolean; al: number; q: number; ow: number; bold: boolean; gk: string }
export type Align = 'left' | 'center' | 'right';
/** CHAR 缓存的共享字形图（引擎里 1024×1024，满了不会自己清，新字就画不出来——15 分钟的局后期商店卡上缺字）。
 *  这里照引擎的货架排法估算用了多少，到 85% 就清一次：引擎只在切场景时清（监听 director 的切场景事件），
 *  我们发同一个事件让它清，再让所有 CHAR 字重取字形图。估算按偏大算（西文按 0.62 个字号宽），宁可早清。 */
const GLYPH = { keys: new Set<string>(), x: 0, y: 0, nextY: 0, resets: 0, want: false, at: 0 };
const CHAR_LAYERS: LabelLayer[] = [];
function glyphNote(s: string, q: number, ow: number, col: string): void {
  for (const ch of s) {
    const key = ch + '|' + q + '|' + col + '|' + ow; if (GLYPH.keys.has(key)) continue; GLYPH.keys.add(key);
    const c = ch.charCodeAt(0), w = Math.ceil((c > 0x2e80 || (c >= 0x2190 && c < 0x2c00) ? 1 : 0.62) * q) + 2 * ow + 2, h = Math.ceil(1.26 * q) + 2 * ow + 2;
    if (GLYPH.x + w > 1024) { GLYPH.x = 0; GLYPH.y = GLYPH.nextY; }
    if (GLYPH.y + h > GLYPH.nextY) GLYPH.nextY = GLYPH.y + h;
    GLYPH.x += w;
  }
  if (GLYPH.nextY > 1024 * 0.85) GLYPH.want = true;
}
/** 字形图估算用量（0–1）和清过几次，给 hbGame 看 */
export function glyphStat(): { fill: number; resets: number } { return { fill: Math.round(GLYPH.nextY / 1024 * 100) / 100, resets: GLYPH.resets }; }
/** 需要时清字形图（每帧画完调一次；force：暂停弹窗打开这类时机提前清） */
export function glyphMaybeReset(force = false): void {
  const now = Date.now(); if (!(GLYPH.want && now - GLYPH.at > 1000) && !(force && GLYPH.nextY > 1024 * 0.5)) return; GLYPH.at = now;
  director.emit(Director.EVENT_BEFORE_SCENE_LAUNCH, director.getScene());
  GLYPH.keys.clear(); GLYPH.x = GLYPH.y = GLYPH.nextY = 0; GLYPH.want = false; GLYPH.resets++;
  for (const L of CHAR_LAYERS) L.refresh();
}
export class LabelLayer {
  readonly node: Node;
  private it: LI[] = [];
  private k = 0;
  /** char：CHAR 缓存（同层的字能合成一次绘制，局内用）；否则每个字一张图（弹窗用，局内暂停时才出现） */
  constructor(parent: Node, name: string, private ui: boolean, private char: boolean) { this.node = mkNode(parent, name); if (char) CHAR_LAYERS.push(this); }
  /** 字形图清过以后：所有字重排一次，换到新的字形图上 */
  refresh(): void { for (const o of this.it) { o.gk = ''; o.l.updateRenderData(true); if (o.vis) { const s = o.l.string; o.l.string = ''; o.l.string = s; } } }
  begin(): void { this.k = 0; }
  end(): void { for (let i = this.k; i < this.it.length; i++) { const o = this.it[i]; if (o.vis) { o.n.setScale(0, 0, 1); o.vis = false; } } }
  get count(): number { return this.k; }
  /** 一行字：(x, y) 是这行的竖直中线（照样机 textBaseline middle），size 字号（u），stroke 深色描边；
   *  base：动画里缩放的字传不缩放时的字号，按它挑档位、只靠缩放变大小（不然弹一下要在字形图里画好几档） */
  text(s: string, x: number, y: number, size: number, col: string, align: Align = 'center', stroke = true, alpha = 1, bold = true, base = 0): void {
    if (!s) return;
    let o = this.it[this.k++];
    if (!o) {
      const n = new Node('t'); n.layer = UI_LAYER; this.node.addChild(n);
      const l = n.addComponent(Label); l.useSystemFont = true; l.fontFamily = FONT; l.overflow = Label.Overflow.NONE; l.verticalAlign = Label.VerticalAlign.CENTER;
      l.cacheMode = this.char ? Label.CacheMode.CHAR : Label.CacheMode.NONE; l.outlineColor = OUT;
      o = { n, l, op: n.addComponent(UIOpacity), ut: n.getComponent(UITransform)!, vis: true, al: -1, q: 0, ow: -1, bold: false, gk: '' }; this.it.push(o);
    }
    const p = size * PPU, pb = (base || size) * PPU; let q = QS[QS.length - 1]; for (const v of QS) if (v >= pb * 0.94) { q = v; break; }
    if (o.q !== q) { o.q = q; o.l.fontSize = q; o.l.lineHeight = Math.round(q * 1.25); }
    const ow = stroke ? Math.max(2, Math.round(q * 0.11)) : 0;
    if (o.ow !== ow) { o.ow = ow; o.l.enableOutline = ow > 0; if (ow) o.l.outlineWidth = ow; if (this.char) o.l.spacingX = -2 * ow; }   // CHAR 缓存的字宽含两边描边，字距补回来
    if (!this.char && o.bold !== bold) { o.bold = bold; o.l.isBold = bold; }
    const al = align === 'left' ? 0 : align === 'right' ? 2 : 1;
    if (o.al !== al) { o.al = al; o.l.horizontalAlign = al === 0 ? Label.HorizontalAlign.LEFT : al === 2 ? Label.HorizontalAlign.RIGHT : Label.HorizontalAlign.CENTER; o.ut.setAnchorPoint(al / 2, 0.5); }
    const c = hex(col); TMP.set(c.r, c.g, c.b, 255); o.l.color = TMP; if (this.char) { const gk = s + '|' + q + '|' + col + '|' + ow; if (o.gk !== gk) { o.gk = gk; glyphNote(s, q, ow, col); } } o.l.string = s;   // 透明度走 UIOpacity（CHAR 缓存的字形按颜色记，不带透明度）
    const a = Math.round(255 * clamp(alpha * c.a / 255, 0, 1)); if (o.op.opacity !== a) o.op.opacity = a;
    const k = p / q; o.n.setPosition(px(this.ui, x), py(this.ui, y)); o.n.setScale(k, k, 1); o.vis = true;
  }
}
/** 估算一行字多宽（u）：中日韩字按一个字号，其余按 0.56 个 */
export function textW(s: string, size: number): number { let w = 0; for (const ch of s) { const c = ch.charCodeAt(0); w += c > 0x2e80 || (c >= 0x2190 && c < 0x2c00) ? 1 : 0.56; } return w * size; }   // 箭头、★、▶ 这类符号在中文字体里是全宽

// ---------- 矢量层（首领预警区、光痕、电光、扩散环……）：每帧清空重画；一个 Graphics 一次绘制
export class GfxLayer {
  readonly node: Node;
  readonly g: Graphics;
  constructor(parent: Node, name: string, private ui: boolean) { this.node = mkNode(parent, name); this.g = this.node.addComponent(Graphics); this.g.lineJoin = Graphics.LineJoin.ROUND; this.g.lineCap = Graphics.LineCap.ROUND; }
  clear(): void { this.g.clear(); }
  X(x: number): number { return px(this.ui, x); }
  Y(y: number): number { return py(this.ui, y); }
  stroke(col: string, a: number, lw: number): void { this.g.strokeColor = colA(col, a); this.g.lineWidth = Math.max(1, lw * PPU); this.g.stroke(); }
  fill(col: string, a: number): void { this.g.fillColor = colA(col, a); this.g.fill(); }
  circle(x: number, y: number, r: number): void { this.g.circle(this.X(x), this.Y(y), Math.max(0.5, r * PPU)); }
  ellipse(x: number, y: number, rx: number, ry: number): void { this.g.ellipse(this.X(x), this.Y(y), Math.max(0.5, rx * PPU), Math.max(0.5, ry * PPU)); }
  moveTo(x: number, y: number): void { this.g.moveTo(this.X(x), this.Y(y)); }
  lineTo(x: number, y: number): void { this.g.lineTo(this.X(x), this.Y(y)); }
  close(): void { this.g.close(); }
  /** 圆弧（角度按 y 朝下的弧度，顺时针为正，和样机一致）。自己拆成折线：引擎的 arc 第一点总是新起一条路径（画不成扇形），
   *  方向参数也容易反（反了会画成几乎一整圈，虚线圆一次能堆出十万个顶点）。join：从当前点连过去（照 canvas 的 arc） */
  arc(x: number, y: number, r: number, a0: number, a1: number, join = false): void {
    const n = clamp(Math.ceil(Math.abs(a1 - a0) * r * PPU / 6), 2, 96);
    for (let i = 0; i <= n; i++) { const a = a0 + (a1 - a0) * i / n, X = x + Math.cos(a) * r, Y = y + Math.sin(a) * r; if (i || join) this.lineTo(X, Y); else this.moveTo(X, Y); }
  }
  /** 粗圆环（环形预警区）：Graphics 填充不支持挖洞，改成一条粗描边。用多边形 + 尖角连接——圆角连接在线很粗时
   *  每个拐点要拆几十个三角，大圈一次能超过一块缓冲的 65535 个顶点（392×766 下首领的环形区实测报错） */
  thickRing(x: number, y: number, r: number, lw: number, col: string, a: number): void {
    const n = clamp(Math.ceil(r * PPU / 6), 24, 160);
    for (let i = 0; i <= n; i++) { const t = i / n * TAU, X = x + Math.cos(t) * r, Y = y + Math.sin(t) * r; if (i) this.lineTo(X, Y); else this.moveTo(X, Y); }
    this.close(); this.g.lineJoin = Graphics.LineJoin.MITER; this.g.lineCap = Graphics.LineCap.BUTT;
    this.stroke(col, a, lw); this.g.lineJoin = Graphics.LineJoin.ROUND; this.g.lineCap = Graphics.LineCap.ROUND;
  }
  /** 虚线圆 */
  dashCircle(x: number, y: number, r: number, dash: number, gap: number): void {
    const n = Math.max(6, Math.floor(TAU * r / (dash + gap))), da = TAU / n, k = dash / (dash + gap);
    for (let i = 0; i < n; i++) { const a = i * da; this.arc(x, y, r, a, a + da * k); }
  }
}
