// 唯一挂在场景里的脚本（照底座和压力样机的做法：画布、相机、所有节点都由代码生成）。
// 读图集、规则表（resources/config/horde/*.json）、画面参数（config/view/horde_view.json）、文案（i18n/zh.json，?lang=en 用英文），然后开一局。
// 竖屏：宽固定 25 u（750 设计像素），高随屏幕比例，限制在 9:16 到 9:21；更宽的窗口（平板、电脑）左右留边（docs/04 第 3.1 节）。
import { _decorator, Camera, Canvas, Color, Component, JsonAsset, Label, Node, ResolutionPolicy, Texture2D, UITransform, Widget, game, profiler, resources, view } from 'cc';
import { HORDE_CONFIG_FILES, makeHordeConfig } from './core/horde/index';
import { HordeGame } from './game/horde/game';
import { L, PPU, UI_LAYER, VW, loadFrames, type FrameInfo } from './game/horde/kit';
import { qs, setDict } from './game/horde/env';
import type { ViewCfg } from './game/horde/fx';
const { ccclass } = _decorator;

function loadJson(path: string): Promise<unknown> {
  return new Promise((ok, bad) => resources.load(path, JsonAsset, (err, js) => err || !js ? bad(new Error(path + '：' + (err?.message ?? '读不出来'))) : ok(js.json)));
}
function loadTex(path: string): Promise<Texture2D> {
  return new Promise((ok, bad) => resources.load(path, Texture2D, (err, tex) => err || !tex ? bad(new Error(path + '：' + (err?.message ?? '读不出来'))) : ok(tex)));
}

@ccclass('Boot')
export class Boot extends Component {
  private game: HordeGame | null = null;
  private canvas!: Node;

  protected override onLoad(): void {
    profiler.hideStats();
    game.frameRate = 60;
    this.fit();
    view.setResizeCallback(() => this.fit());
    this.canvas = this.createCanvas();
    void this.start2();
  }

  /** 设计分辨率：宽 750，高按屏幕比例（9:16–9:21） */
  private fit(): void {
    const W = globalThis as any, w = W.innerWidth || 405, h = W.innerHeight || 880;
    const ratio = Math.min(21 / 9, Math.max(16 / 9, h / w)), H = Math.round(VW * PPU * ratio);
    view.setDesignResolutionSize(VW * PPU, H, ResolutionPolicy.SHOW_ALL);
    L.VH = H / PPU;
  }

  private async start2(): Promise<void> {
    try {
      const lang = qs('lang') === 'en' ? 'en' : 'zh';
      const [tex, frames, view0, dict] = await Promise.all([loadTex('atlas/horde/texture'), loadJson('atlas/horde_frames'), loadJson('config/view/horde_view'), loadJson('i18n/' + lang)]);
      const files: Record<string, unknown> = {};
      await Promise.all(HORDE_CONFIG_FILES.map(async f => { files[f] = await loadJson('config/horde/' + f); }));
      loadFrames(tex, (frames as { frames: Record<string, FrameInfo> }).frames);
      setDict(dict as Record<string, string>);
      this.game = new HordeGame(this.canvas, makeHordeConfig(files), view0 as ViewCfg);
    } catch (e) {
      const msg = String((e as Error)?.message || e);
      (globalThis as Record<string, unknown>).hbGame = { error: msg };
      const n = new Node('err'); n.layer = UI_LAYER; this.canvas.addChild(n); n.addComponent(UITransform).setContentSize(700, 400);
      const l = n.addComponent(Label); l.string = msg; l.fontSize = 24; l.color = new Color(255, 60, 60, 255); l.overflow = Label.Overflow.CLAMP;
      console.error('启动失败', msg);
    }
  }

  private createCanvas(): Node {
    const canvasNode = new Node('Canvas');
    canvasNode.layer = UI_LAYER;
    canvasNode.addComponent(UITransform);
    this.node.scene.addChild(canvasNode);
    const cameraNode = new Node('Camera');
    cameraNode.layer = UI_LAYER;
    cameraNode.setPosition(0, 0, 1000);
    canvasNode.addChild(cameraNode);
    const camera = cameraNode.addComponent(Camera);
    camera.projection = Camera.ProjectionType.ORTHO;
    camera.visibility = UI_LAYER;
    camera.clearFlags = Camera.ClearFlag.SOLID_COLOR;
    camera.clearColor = new Color(127, 214, 127, 255);   // 草地底色 #7fd67f（和地面图一致）
    camera.near = 1;
    camera.far = 2000;
    const canvas = canvasNode.addComponent(Canvas);
    canvas.cameraComponent = camera;
    const w = canvasNode.addComponent(Widget);
    w.isAlignTop = w.isAlignBottom = w.isAlignLeft = w.isAlignRight = true;
    w.top = w.bottom = w.left = w.right = 0;
    return canvasNode;
  }

  protected override update(dt: number): void {
    if (this.game) this.game.update(dt);
  }
}
