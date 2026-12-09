// 兽潮规则层的入口（纯 TypeScript，不依赖引擎）。界面层用法：
//   const cfg = makeHordeConfig({ mobs, bosses, skills, army, gear, hero, economy });   // 读 resources/config/horde/*.json
//   const run = new Run(cfg, { seed, vw: 25, vh: 44.4 });
//   每帧：run.input.mx/my = 摇杆；按固定 1/60 秒调 run.step(1/60)（run.paused 时停）；for (const e of run.drainEvents()) 画特效、放音效
export * from './config';
export * from './types';
export { Run } from './run';
export type { Driver, RunOpts, Hero } from './run';
export { Bot } from './bot';
export type { BotOpts, BotPlan } from './bot';
export { Rng } from './rng';
