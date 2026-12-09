#!/usr/bin/env node
// 去掉 Cocos 引擎自带的启动画面（黑底 COCOS 图标，约 2 秒）：用户 12-08「把 cocos 的启动动画去掉」，开屏只放公司动画（docs/10 第 10 节）。
// 引擎（cocos/game/splash-screen.ts）在 splashScreen.totalTime <= 0 时直接跳过启动画面；编辑器面板里最少只能设 500 毫秒，
// 所以在 Cocos 导出完、打包之前，把导出目录里所有 settings*.json 的 splashScreen.totalTime 改成 0。
// 用法：node tools/native/no_splash.mjs <Cocos 导出目录>（client/build/web-mobile、client/build/android、client/build/ios）
// 找不到任何 settings 文件时退出码 1（打包脚本据此停下，免得悄悄带着 Cocos 启动画面出包）
import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const root = process.argv[2];
if (!root) {
  console.error('用法：node tools/native/no_splash.mjs <Cocos 导出目录>');
  process.exit(2);
}
const found = [];
const walk = (dir, depth) => {
  if (depth > 6) return;
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    const st = statSync(p);
    if (st.isDirectory()) {
      // 原生工程里 Gradle / Xcode 的中间目录很深，和 settings 无关
      if (!['node_modules', '.gradle', 'build', 'intermediates', 'Pods'].includes(name) || depth === 0) walk(p, depth + 1);
    } else if (/^settings(\.[0-9a-f]+)?\.json$/.test(name)) {
      found.push(p);
    }
  }
};
walk(root, 0);
let changed = 0;
for (const f of found) {
  const j = JSON.parse(readFileSync(f, 'utf8'));
  if (!j.splashScreen) continue;
  j.splashScreen.totalTime = 0;
  writeFileSync(f, JSON.stringify(j));
  changed++;
  console.log(`NO_SPLASH ${f}`);
}
if (!changed) {
  console.error(`没找到带 splashScreen 的 settings.json：${root}`);
  process.exit(1);
}
