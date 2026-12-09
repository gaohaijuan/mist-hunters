// 一局里的实体和事件。坐标照样机：单位 u，y 朝下；主角出生在 (0, 0)。
import type { BossDef, El, MobDef, Role } from './config';

export interface Lair { x: number; y: number; k: number; next: number; e: Mob | null; idx: number }

/** 怪（小怪、精英、首领、巢穴首领） */
export interface Mob {
  id: number; di: number; def: MobDef; x: number; y: number; r: number;
  hp: number; max: number; dmg: number; spd: number; iv: number; atk: number; cast: number;
  kx: number; ky: number; flash: number;
  frz: number; burn: number; bt: number; bdps: number; ch: number; cht: number; shk: number; rcd: number;
  /** >0：正在死（倒计时 0.1 秒后移除、掉经验） */
  dead: number; ph: number; aura: boolean;
  fa: number; fc: number; ft: number;
  chg: number; cvx: number; cvy: number; dx: number; dy: number;
  el: El; lw: number; lrest: number; lax: number; lay: number;
  byA: boolean; ramT: number;
  // 首领
  bi: number; bw: number; bcd: number; blast: string; casts: number; lct: number; rage: boolean; t0: number;
  lair: Lair | null;
}

/** 兵 */
export interface Ally {
  id: number; di: number; def: MobDef; role: Role; star: number; ab: string[]; ult: string | null;
  x: number; y: number; kx: number; ky: number; atk: number; ph: number; flash: number; born: number; face: number;
  tgt: Mob | null; slot: number; lunge: number; pop: number; reveal: number; rf: number;
  hp: number; max: number; dmg: number; r: number; sc: number; spd: number; iv: number; ranged: boolean;
  taunt: number; hiv: number; hcd: number; gcd: number; downAt: number;
}

/** 弹道。ty：0 火球、2 怪的弹、3 闪电箭、4 冰箭、5 远程兵的弹 */
export interface Shot {
  ty: number; x: number; y: number; vx: number; vy: number; life: number; dmg: number;
  split?: number; cdb?: number; pierce?: number; hits?: Mob[]; chill?: number;
  child?: number; skip?: Mob; el?: El; spl?: boolean; heal?: boolean;
}

export interface Fall { x: number; y: number; at: number; dur: number }
export interface Pool { x: number; y: number; r: number; end: number; next: number }
/** 火雨一波 / 烈焰圈留下的燃烧地面 */
export interface Zone { x: number; y: number; r: number; br: number; dmg: number; falls: Fall[]; pools: Pool[]; hits: Map<Mob, number>; molten: number; end: number }

/** 首领地板技能的预警区。sh：c 圆、o 环、l 长条（冲锋）、v 扇形（喷吐） */
export interface Tele {
  k: string; t0: number; w: number; p: number; sh: 'c' | 'o' | 'l' | 'v'; x: number; y: number;
  r?: number; r1?: number; r2?: number; ux?: number; uy?: number; len?: number; wid?: number; ang?: number; half?: number; boss?: Mob;
}

export interface Orb { x: number; y: number; vx: number; vy: number; v: number; mag: boolean; sp: number }
/** 符文（rune = spd / rage / heal）或磁铁 */
export interface Pickup { x: number; y: number; rune: string | null; mag: boolean; t0: number }
export interface Chest { x: number; y: number; t0: number }
export interface TrailPt { x: number; y: number; t: number }

export interface SkillState {
  id: string; lv: number; dm: number; cdm: number; am: number; du: number; cdb: number; bm: number; lm: number;
  n: Record<string, number>; on: Record<string, number>; up: Record<string, number>; cd: number;
}

/** 一条词条加成（界面拿 affix id 和 v 拼字：k=cnt 时 v 是个数，on 首次开启 v=0 且 opened，其余 v 是比例） */
export interface AffixGain { a: string; v: number; opened?: boolean }
/** 升级卡：新技能 nw / 已有技能的词条 afs / 保命属性 st / 没得选时给金币 gold */
export interface Card { id?: string; nw?: number; st?: string; gold?: number; r: number; afs?: string[]; gains?: AffixGain[] }

export interface ShopSlot { di: number; star: number }

/** 装备三选一的一项（gold 有值 = 凑数的金币） */
export interface GearOpt { id: string; q: number; slot?: string; st?: string; v?: number; own?: boolean; total?: number; gold?: number; sc: number }
/** 弹窗选项：装备、兵种能力（id 是 buff id）、四星能力（abil id）、五星终极（ult id） */
export type PopOpt = GearOpt | { id: string };
export interface Popup {
  kind: 'gear' | 'buff' | 'star4' | 'star5';
  /** gear：巢穴首领给的（不花钱）；buff：from = boss / chest */
  lair?: boolean; from?: 'boss' | 'chest';
  ally?: Ally;
  opts: PopOpt[];
  pick: (o: PopOpt) => void;
}

export interface LootItem { slot: string; q: number; aff: string[]; w?: boolean; res?: { k: 'up' | 'aff' | 'miss'; q?: number; sub?: string; stones?: number } }

export interface RunOver { won: boolean; done?: boolean; lootDone?: boolean; quit?: boolean }

export interface RunStats {
  picks: number; ads: { skR: number; skB: number; gR: number; gB: number; pair: number; wash: number; revive: number; settle: number };
  dbl: boolean; loot: LootItem[]; stones: number; kL: number; revived: boolean; wonAt: number;
  endless: boolean; endNext: number; endK: number; endBi: number; dmgHero: number; dmgAlly: number; taken: number; kE: number; kB: number;
}

export type { BossDef };

/**
 * 画面事件：规则层不画东西，把要表现的事推进队列，界面层每帧 run.drainEvents() 取走。
 * 文字类事件只给 key（i18n 键在 resources/i18n/*.json 的 banner.* / text.*）和参数。
 */
export type HordeEvent =
  | { k: 'hit'; x: number; y: number; el: El; ux: number; uy: number; heavy: boolean; mob: Mob }
  | { k: 'num'; x: number; y: number; v: number; crit: boolean; big: boolean }
  | { k: 'kill'; mob: Mob; x: number; y: number; dx: number; dy: number; byA: boolean }
  | { k: 'gone'; mob: Mob }
  | { k: 'react'; kind: 'steam' | 'shatter' | 'blaze'; x: number; y: number }
  | { k: 'fx'; kind: string; x: number; y: number; r?: number; n?: number; col?: string; el?: string; star?: number; ang?: number; pts?: number[] }
  | { k: 'arc'; pts: number[]; col: string; life: number }
  | { k: 'loop'; pts: number[][]; n: number; col: string }
  | { k: 'decal'; x: number; y: number; r: number; el: string }
  | { k: 'shake'; a: number }
  | { k: 'stop'; s: number }
  | { k: 'zoom'; a: number }
  | { k: 'slow'; s: number; d: number }
  | { k: 'flash'; a: number }
  | { k: 'sfx'; id: string; a?: number | string }
  | { k: 'vib'; ms: number }
  | { k: 'banner'; key: string; args?: Record<string, string | number> }
  | { k: 'text'; key: string; x: number; y: number; args?: Record<string, string | number>; col?: string; size?: number }
  | { k: 'hurt'; d: number; big: boolean; acc: number }
  | { k: 'heal'; x: number; y: number; v: number }
  | { k: 'shot'; shot: Shot }
  | { k: 'levelUp'; lv: number }
  | { k: 'card'; card: Card }
  | { k: 'recruit'; ally: Ally }
  | { k: 'merge'; ally: Ally; chain: number; lucky: boolean }
  | { k: 'reveal'; ally: Ally }
  | { k: 'allyDown'; ally: Ally; rv: number }
  | { k: 'allyBack'; ally: Ally }
  | { k: 'sell'; ally: Ally; gold: number }
  | { k: 'popup'; pop: Popup }
  | { k: 'tele'; tele: Tele }
  | { k: 'teleBoom'; tele: Tele; x: number; y: number }
  | { k: 'deny'; key: string };
