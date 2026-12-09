// 无头跑自动局：npm run sim -- --seeds=77,20261207,1,2,3,4 --until=1060 --plan=army [--lair=hunt|stay] [--ads=1] [--json]
// 每个种子一局（机器人、dt = 1/60），打印一行：通关时间、倒下次数、等级、五个定时首领各打了几秒、巢穴首领击杀、战利品、炼星石、兵的最高星、每步耗时
import { performance } from 'node:perf_hooks';
import { Run } from '../../assets/scripts/core/horde/run';
import { Bot, type BotPlan } from '../../assets/scripts/core/horde/bot';
import type { HordeConfig } from '../../assets/scripts/core/horde/config';
import { loadHordeConfig } from './load';

export interface SimResult {
  seed: number; wonAt: number; deaths: number; lv: number; bossSec: number[]; lairK: number; loot: number; stones: number; best: number;
  kills: number; gold: number; allies: number; stepMs: number; t: number;
}

export function simulate(cfg: HordeConfig, seed: number, until: number, plan: BotPlan = 'army', lairHunt = true, ads = false): SimResult {
  const run = new Run(cfg, { seed, driver: new Bot({ plan, lairHunt, ads }) });
  const n = Math.round(until * 60), a = performance.now();
  for (let i = 0; i < n; i++) { run.step(1 / 60); run.drainEvents(); }
  const ms = (performance.now() - a) / n;
  return {
    seed, wonAt: Math.round(run.RUN.wonAt), deaths: run.deaths, lv: run.P.lv, bossSec: run.bossLog.map(b => b.sec), lairK: run.lairK,
    loot: run.RUN.loot.length, stones: run.RUN.stones, best: run.best, kills: run.kills, gold: Math.floor(run.gold), allies: run.allies.length,
    stepMs: +ms.toFixed(3), t: Math.round(run.t),
  };
}

function main(): void {
  const arg = (k: string, d: string) => { const p = process.argv.find(s => s.startsWith('--' + k + '=')); return p ? p.slice(k.length + 3) : d; };
  const seeds = arg('seeds', '77,20261207,1,2,3,4').split(',').map(s => parseInt(s, 10));
  const until = parseFloat(arg('until', '1060')), plan = arg('plan', 'army') as BotPlan, lair = arg('lair', 'hunt') !== 'stay', ads = arg('ads', '0') === '1', json = process.argv.includes('--json');
  const cfg = loadHordeConfig();
  const fmt = (s: number) => s ? Math.floor(s / 60) + ':' + String(s % 60).padStart(2, '0') : '—';
  let won = 0;
  for (const seed of seeds) {
    const r = simulate(cfg, seed, until, plan, lair, ads); if (r.wonAt) won++;
    if (json) { console.log(JSON.stringify(r)); continue; }
    console.log(`seed=${r.seed} wonAt=${r.wonAt} (${fmt(r.wonAt)}) deaths=${r.deaths} lv=${r.lv} boss=[${r.bossSec.join(',')}]s lairK=${r.lairK} loot=${r.loot} stones=${r.stones} bestStar=${r.best} kills=${r.kills} stepMs=${r.stepMs}`);
  }
  if (!json) console.log(`通关 ${won}/${seeds.length}（plan=${plan}，until=${until}s，lair=${lair ? 'hunt' : 'stay'}）`);
}

if (require.main === module) main();
