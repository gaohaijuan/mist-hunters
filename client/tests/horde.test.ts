// 兽潮规则层的测试：确定性、规则层源码干净、机器人能通关、数值表和文案表齐全、对外接口能用
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { Run } from '../assets/scripts/core/horde/run';
import { Bot } from '../assets/scripts/core/horde/bot';
import { makeHordeConfig, HORDE_CONFIG_FILES } from '../assets/scripts/core/horde/config';
import { loadHordeConfig, readConfigFiles, CLIENT_DIR } from '../tools/horde/load';

const cfg = loadHordeConfig();
const CORE = join(CLIENT_DIR, 'assets', 'scripts', 'core', 'horde');

function botRun(seed: number, until: number): Run {
  const run = new Run(cfg, { seed, driver: new Bot({ plan: 'army' }) });
  const n = Math.round(until * 60); for (let i = 0; i < n; i++) { run.step(1 / 60); run.drainEvents(); }
  return run;
}
function fingerprint(r: Run): string {
  let sx = 0, sy = 0; for (const e of r.ents) { sx += e.x; sy += e.y; }
  return JSON.stringify({ t: r.t, kills: r.kills, deaths: r.deaths, lv: r.P.lv, x: r.P.x, y: r.P.y, hp: r.P.hp, gold: r.gold, ents: r.ents.length, sx, sy, allies: r.allies.map(a => a.di + '_' + a.star), boss: r.bossLog, lair: r.lairK, loot: r.RUN.loot, stones: r.RUN.stones, wonAt: r.RUN.wonAt });
}

test('机器人用种子 77 在 1100 秒内通关，而且同一种子跑两次结果完全一样', () => {
  const a = botRun(77, 1100), b = botRun(77, 1100);
  assert.ok(a.RUN.wonAt > 0 && a.RUN.wonAt < 1100, '没通关：wonAt=' + a.RUN.wonAt);
  assert.equal(a.bossLog.length, cfg.bosses.bosses.length);
  assert.equal(fingerprint(a), fingerprint(b));
});

test('不同种子结果不同', () => {
  assert.notEqual(fingerprint(botRun(1, 120)), fingerprint(botRun(2, 120)));
});

test('规则层源码不碰引擎、系统时间、Math.random', () => {
  const files = readdirSync(CORE).filter(f => f.endsWith('.ts'));
  assert.ok(files.length >= 8);
  for (const f of files) {
    const src = readFileSync(join(CORE, f), 'utf8').replace(/\/\/.*$/gm, '');   // 注释里提到不算
    for (const bad of [/Math\.random/, /\bDate\b/, /\bperformance\b/, /from\s+['"]cc['"]/, /require\(\s*['"]cc['"]\s*\)/, /\bprocess\./, /\bwindow\./, /\bdocument\./]) assert.ok(!bad.test(src), f + ' 里有 ' + bad);
  }
});

test('JSON 表都能读、必需字段都在；缺字段会报错', () => {
  const files = readConfigFiles();
  for (const f of HORDE_CONFIG_FILES) assert.ok(files[f], f + '.json');
  assert.doesNotThrow(() => makeHordeConfig(files));
  const broken = JSON.parse(JSON.stringify(files)); delete broken.hero.dash.cd; delete broken.mobs.defs[3].hp;
  assert.throws(() => makeHordeConfig(broken), /hero\.json: dash\.cd/); assert.throws(() => makeHordeConfig(broken), /mobs\.json: defs\[\]\.hp/);
  assert.equal(cfg.mobs.defs[cfg.mobs.bossDi].boss, 1);
  assert.equal(cfg.bosses.bosses.length, 5);
});

test('中英文案键一致，规则层用到的 id 都有名字', () => {
  const zh = JSON.parse(readFileSync(join(CLIENT_DIR, 'assets/resources/i18n/zh.json'), 'utf8')) as Record<string, string>;
  const en = JSON.parse(readFileSync(join(CLIENT_DIR, 'assets/resources/i18n/en.json'), 'utf8')) as Record<string, string>;
  assert.deepEqual(Object.keys(zh).sort(), Object.keys(en).sort());
  const need: string[] = [];
  for (const d of cfg.mobs.defs) need.push('mob.' + d.id);
  for (const id in cfg.skills.skills) { need.push('skill.' + id, 'skill.' + id + '.desc'); for (const a of cfg.skills.skills[id].af) need.push('affix.' + a, 'affix.' + a + '.desc'); }
  for (const r of Object.keys(cfg.army.roles)) need.push('role.' + r);
  for (const k of cfg.army.abil) need.push('abil.' + k, 'abil.' + k + '.desc');
  for (const k of cfg.army.ult) need.push('ult.' + k, 'ult.' + k + '.desc');
  for (const k of cfg.army.buffs) need.push('buff.' + k, 'buff.' + k + '.desc');
  for (const s of cfg.gear.stats) need.push('gear.stat.' + s.id);
  for (const s of Object.keys(cfg.gear.gear.slots)) need.push('gear.slot.' + s);
  for (const k of Object.keys(cfg.bosses.bossSkills)) need.push('bossSkill.' + k);
  for (const s of cfg.bosses.loot.slots.concat(cfg.bosses.loot.last)) need.push('loot.slot.' + s);
  for (const s of cfg.bosses.loot.subs) need.push('loot.sub.' + s);
  for (const k of cfg.economy.rune.kinds) need.push('rune.' + k.k, 'banner.rune.' + k.k);
  for (const k of Object.keys(cfg.hero.hstat)) need.push('hstat.' + k, 'hstat.' + k + '.desc');
  cfg.skills.rarity.forEach((_, i) => need.push('rarity.' + i));
  for (const k of need) assert.ok(zh[k] && en[k], '缺文案 ' + k);
  // 规则层发出的 banner / text / deny 键都有文案
  const src = readdirSync(CORE).map(f => readFileSync(join(CORE, f), 'utf8')).join('\n');
  for (const m of src.matchAll(/banner\('([\w.]+)'[,)]/g)) assert.ok(zh['banner.' + m[1]], '缺文案 banner.' + m[1]);
  for (const m of src.matchAll(/key: '(text\.[\w.]+)'[,}]/g)) assert.ok(zh[m[1]], '缺文案 ' + m[1]);
  for (const m of src.matchAll(/k: 'deny', key: '(\w+)'/g)) assert.ok(zh['deny.' + m[1]], '缺文案 deny.' + m[1]);
});

test('手动局：不走不计时；升级弹卡并暂停；选卡、兽栏、弹窗、倒下复活的接口能用', () => {
  const run = new Run(cfg, { seed: 5 });
  for (let i = 0; i < 60; i++) run.step(1 / 60);
  assert.equal(run.t, 0, '原地不动不计时');
  assert.equal(run.shop.filter(Boolean).length, 3);
  let guard = 0;
  while (!run.over && run.t < 300 && guard++ < 1e6) {
    const w = run.t * 0.4; run.input.mx = Math.cos(w); run.input.my = Math.sin(w);
    run.step(1 / 60);
    if (run.cards) { const before = run.P.lv; assert.ok(run.paused); const t0: number = run.t; run.step(1 / 60); assert.equal(run.t, t0, '选卡时不走'); run.choose(0); assert.equal(run.P.lv, before); }
    if (run.evo) run.popPick(0);
    if (run.gold >= run.price(1)) run.buy(0);
    run.drainEvents();
  }
  assert.ok(run.P.lv > 3, '5 分钟内应该升过几级');
  assert.ok(run.allies.length + run.downed.length > 0, '应该招到兵');
  // 倒下：没有机器人时弹倒下，看广告复活一次
  run.P.inv = 0; run.P.sh = 0; run.cards = null; run.evo = null; run.P.hp = 1;
  const ev = run.drainEvents(); void ev;
  for (let i = 0; i < 6000 && !run.over; i++) { run.P.hp = 0.5; run.P.inv = 0; run.input.mx = 0; run.input.my = 0; run.step(1 / 60); if (run.cards) run.choose(0); if (run.evo) run.popPick(0); }
  assert.ok(run.over && !run.over.won, '应该倒下');
  run.reviveAd(); assert.equal(run.over, null); assert.ok(run.P.hp > 0); assert.equal(run.RUN.ads.revive, 1);
});

test('激励位：刷新、屏蔽升级卡和装备，凑对，洗炼', () => {
  const run = new Run(cfg, { seed: 9, instant: false });
  // 关了「立即选卡」：升级存着，openSaved 才发一手
  run.pend = 1; run.openSaved(); assert.ok(run.cards && run.cards.length > 0);
  for (let i = 0; i < 4; i++) run.skRefresh();
  assert.equal(run.skFree, 0); assert.equal(run.RUN.ads.skR, 1);
  const c0 = run.cards![0]; run.skBan(0); assert.equal(run.RUN.ads.skB, 1);
  if (c0.nw) assert.ok(run.banSk.has('sk:' + c0.id));
  run.cards = null; run.pend = 0;
  // 装备箱
  run.gold = 1000; run.buyChest(); assert.ok(run.evo && run.evo.kind === 'gear'); assert.equal(run.chestN, 1);
  run.gRefresh(); assert.equal(run.RUN.ads.gR, 1);
  run.gBan(0); assert.equal(run.RUN.ads.gB, 1); assert.equal(run.banG.size, 1);
  run.popPick(0); assert.equal(run.evo, null);
  // 凑对：场上有兵才行
  run.buy(0); assert.equal(run.allies.length, 1); run.adPair(); assert.equal(run.RUN.ads.pair, 1);
  assert.ok(run.shop.every(s => s && s.di === run.allies[0].di && s.star === run.allies[0].star));
  // 洗炼
  run.RUN.loot.push({ slot: 'hood', q: 0, aff: [] }); run.wash(0); assert.equal(run.RUN.ads.wash, 1); assert.ok(run.RUN.loot[0].res);
  run.wash(0); assert.equal(run.RUN.ads.wash, 1, '一件只能洗一次');
});
