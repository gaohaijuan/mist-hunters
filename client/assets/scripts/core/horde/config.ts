// 规则层的数值表：由调用方读 resources/config/horde/*.json 传进来（Node 工具用 fs，Cocos 用 resources.load），这里只定类型和检查。
// 表的含义见各 JSON 的 _doc 字段；数值照样机 prototypes/hook-army/index.html。

export type El = 'none' | 'light' | 'fire' | 'frost' | 'storm';
export type Role = 'tank' | 'heal' | 'melee' | 'range';

export interface MobDef {
  id: string; t0: number; hp: number; dmg: number; iv: number; spd: number; xp: number; cost: number; r: number; role: Role;
  elite?: number; boss?: number; ranged?: number; shots?: number; lunge?: number; kr?: number;
  shape?: string; body?: string; dark?: string; eye?: string; cap?: string;
}
export interface MobsCfg {
  density: number; zc: number; aura: number; mobSpd: number; nk: number; bossDi: number;
  curves: { pm: number[]; pe: number[]; qm: number[] };
  defs: MobDef[];
}
export interface BossDef { at: number; hp: number; dmg: number; spd: number; sk: string[]; cd: number; wm?: number; dbl?: number }
export interface BossesCfg {
  bosses: BossDef[];
  bossK: { hpBase: number; hpX: number[]; ally: number; rage: number; spd: number; dmg: number; cd: number; w: number; dbl: number; endlessHp: number; endlessEvery: number; firstCast: number };
  bossSkills: Record<string, { w: number; p: number }>;
  lair: { at: number; re: number; leash: number; pos: number[][]; hpK: number; dmgK: number; size: number; grow: number; gold0: number; goldK: number };
  loot: { p: number; slots: string[]; last: string; stoneP: number; lastStones: number; up: number; aff: number; keep: number; subs: string[] };
}
export interface SkillDef { el: string; cd: number; dmg: number; tc: number; af: string[] }
export interface AffixDef { k: 'pct' | 'cd' | 'area' | 'dur' | 'cdmg' | 'cnt' | 'on' | 'lpct' | 'bpct'; max?: number; mul?: number }
export interface SkillsCfg {
  start: string; maxOwn: number;
  schools: Record<string, { c: string }>;
  skills: Record<string, SkillDef>;
  affixes: Record<string, AffixDef>;
  rarity: { c: string }[];
  rarityDm: number[];
  mag: { pct: number[]; cd: number[]; area: number[]; dur: number[]; cdmg: number[]; cnt: number[]; on0: number[]; on: number[] };
  tiers: [number, string | null][];
  loop: { t: number; step: number; minA: number; snap: number; cap: number; capMax: number };
  burst: { base: number; inc: number };
}
export interface ArmyCfg {
  army: { cap0: number; engage: number; leash: number; taken: number; hpK: number; revive: number[]; coin: number; coinElite: number; coinBoss: number; price0: number; priceMin: number; tierX: number[]; tierAt: number[]; reroll: number; chest: number; bans: number };
  star: { col: string[]; sc: number[]; P: number[]; H: number[]; taunt: number[]; hiv: number[]; heal: number[]; hn: number[] };
  roles: Record<Role, { c: string; hp: number; dmg: number }>;
  abil: string[]; ult: string[]; buffs: string[];
}
export interface GearStat { id: string; ring?: number; amulet?: number; pct?: number; stack: 'div' | 'cap' | 'soft'; atk?: number; cap?: number }
export interface GearCfg {
  gear: { pow: number; chest0: number; mul: number; add: number; slots: Record<string, number>; Q: number[]; goldMin: number };
  stats: GearStat[];
  prio: Record<string, number>;
}
export interface HeroCfg {
  spd: number; hp0: number; hpLv: number; lvHeal: number; regen0: number; regenLv: number; dmgLv: number; dmgMin: number; crit: number; critDmg: number;
  dash: { dist: number; time: number; inv: number; cd: number };
  hstat: Record<string, { max: number; v: number }>;
  xp: { n0: number; k: number; ally: number; maxLv: number };
  revive: { adHp: number; adInv: number; autoInv: number; clearR: number };
  talent: { perMin: number; perKill: number; perBoss: number; win: number };
}
export interface EconomyCfg {
  ads: { skR: number; skB: number; gR: number; gB: number; pair: number };
  skFree: number; cardGold: number;
  rune: { at: number; every: number; max: number; near: number; far: number; dur: number; spd: number; dmg: number; heal: number; pick: number; kinds: { k: string; c: string }[] };
  magnet: { at: number[]; near: number; far: number };
}

/** 一局用到的全部数值表（每个字段对应 resources/config/horde/ 下的一个 JSON） */
export interface HordeConfig {
  mobs: MobsCfg; bosses: BossesCfg; skills: SkillsCfg; army: ArmyCfg; gear: GearCfg; hero: HeroCfg; economy: EconomyCfg;
}

/** 表文件名（不带 .json），调用方按这个列表去读 */
export const HORDE_CONFIG_FILES = ['mobs', 'bosses', 'skills', 'army', 'gear', 'hero', 'economy'] as const;

// 必需字段：路径用点分隔，[] 表示数组里每一项都要有
const REQUIRED: Record<string, string[]> = {
  mobs: ['density', 'zc', 'aura', 'mobSpd', 'nk', 'bossDi', 'curves.pm', 'curves.pe', 'curves.qm', 'defs[].id', 'defs[].hp', 'defs[].dmg', 'defs[].iv', 'defs[].spd', 'defs[].xp', 'defs[].cost', 'defs[].r', 'defs[].role', 'defs[].t0'],
  bosses: ['bosses[].at', 'bosses[].hp', 'bosses[].dmg', 'bosses[].spd', 'bosses[].sk', 'bosses[].cd', 'bossK.hpBase', 'bossK.hpX', 'bossK.ally', 'bossK.rage', 'bossK.spd', 'bossK.dmg', 'bossK.cd', 'bossK.w', 'bossK.dbl', 'bossK.endlessHp', 'bossK.endlessEvery', 'bossK.firstCast',
    'bossSkills.slam.w', 'bossSkills.meteor.w', 'bossSkills.charge.w', 'bossSkills.quake.w', 'bossSkills.breath.w', 'lair.at', 'lair.re', 'lair.leash', 'lair.pos', 'lair.hpK', 'lair.dmgK', 'lair.size', 'lair.grow', 'lair.gold0', 'lair.goldK',
    'loot.p', 'loot.slots', 'loot.last', 'loot.stoneP', 'loot.lastStones', 'loot.up', 'loot.aff', 'loot.keep', 'loot.subs'],
  skills: ['start', 'maxOwn', 'skills', 'affixes', 'rarity', 'rarityDm', 'mag.pct', 'mag.cd', 'mag.area', 'mag.dur', 'mag.cdmg', 'mag.cnt', 'mag.on0', 'mag.on', 'tiers', 'loop.t', 'loop.step', 'loop.minA', 'loop.snap', 'loop.cap', 'loop.capMax', 'burst.base', 'burst.inc'],
  army: ['army.cap0', 'army.engage', 'army.leash', 'army.taken', 'army.hpK', 'army.revive', 'army.coin', 'army.coinElite', 'army.coinBoss', 'army.price0', 'army.priceMin', 'army.tierX', 'army.tierAt', 'army.reroll', 'army.chest', 'army.bans',
    'star.col', 'star.sc', 'star.P', 'star.H', 'star.taunt', 'star.hiv', 'star.heal', 'star.hn', 'roles.tank.hp', 'roles.heal.hp', 'roles.melee.hp', 'roles.range.hp', 'abil', 'ult', 'buffs'],
  gear: ['gear.pow', 'gear.chest0', 'gear.mul', 'gear.add', 'gear.slots', 'gear.Q', 'gear.goldMin', 'stats[].id', 'stats[].stack', 'prio'],
  hero: ['spd', 'hp0', 'hpLv', 'lvHeal', 'regen0', 'regenLv', 'dmgLv', 'dmgMin', 'crit', 'critDmg', 'dash.dist', 'dash.time', 'dash.inv', 'dash.cd', 'hstat', 'xp.n0', 'xp.k', 'xp.ally', 'xp.maxLv', 'revive.adHp', 'revive.adInv', 'revive.autoInv', 'revive.clearR', 'talent.perMin', 'talent.perKill', 'talent.perBoss', 'talent.win'],
  economy: ['ads.skR', 'ads.skB', 'ads.gR', 'ads.gB', 'ads.pair', 'skFree', 'cardGold', 'rune.at', 'rune.every', 'rune.max', 'rune.near', 'rune.far', 'rune.dur', 'rune.spd', 'rune.dmg', 'rune.heal', 'rune.pick', 'rune.kinds', 'magnet.at', 'magnet.near', 'magnet.far'],
};

function missing(obj: unknown, path: string): string[] {
  const parts = path.split('.'); let cur: unknown[] = [obj]; const out: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const arr = parts[i].endsWith('[]'), key = arr ? parts[i].slice(0, -2) : parts[i], next: unknown[] = [];
    for (const c of cur) {
      const v = c != null && typeof c === 'object' ? (c as Record<string, unknown>)[key] : undefined;
      if (v === undefined || v === null) { out.push(path); continue; }
      if (arr) { if (!Array.isArray(v)) { out.push(path); continue; } next.push(...v); } else next.push(v);
    }
    cur = next;
  }
  return out;
}

/** 检查读进来的表，缺字段就抛错；返回同一个对象（带类型） */
export function makeHordeConfig(files: Record<string, unknown>): HordeConfig {
  const bad: string[] = [];
  for (const f of HORDE_CONFIG_FILES) {
    if (!files[f]) { bad.push(f + '.json'); continue; }
    for (const p of REQUIRED[f]) for (const m of missing(files[f], p)) bad.push(f + '.json: ' + m);
  }
  const cfg = files as unknown as HordeConfig;
  if (!bad.length) {
    for (const id in cfg.skills.skills) for (const a of cfg.skills.skills[id].af) if (!cfg.skills.affixes[a]) bad.push('skills.json: skills.' + id + '.af 里的 ' + a + ' 不在 affixes');
    for (const b of cfg.bosses.bosses) for (const k of b.sk) if (!cfg.bosses.bossSkills[k]) bad.push('bosses.json: 技能 ' + k + ' 不在 bossSkills');
    if (cfg.mobs.defs.length !== cfg.mobs.bossDi + 1) bad.push('mobs.json: defs 的最后一项要是首领（bossDi）');
  }
  if (bad.length) throw new Error('兽潮规则表不完整：\n' + Array.from(new Set(bad)).join('\n'));
  return cfg;
}
