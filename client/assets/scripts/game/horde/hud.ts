// 局内界面（照样机 hud() / drawShop() / drawLairs() / edgeArrow() / arrowPos() / roundBtn()）：
// 顶栏（经验条、暂停键、等级、计时、下个首领、击杀、连杀、首领血条、技能图标行）、横幅、灯爆和冲刺圆钮、摇杆、
// 底部兽栏（3 张卡、刷新、招几星、装备箱、凑对、金币）、屏外箭头（巢穴首领、符文、磁铁）、存着的升级、受伤红边和白闪。
import type { HordeGame } from './game';
import { L, VW, clamp, colA, hyp, outBack, textW } from './kit';
import { t } from './env';
import { fmtMS, fmtTime } from './ui';
import { pickCol, runeIcon } from './world';

export function drawHud(G: HordeGame): void {
  const R = G.run, P = R.P, fx = G.fx, H = G.hud, t0 = R.t, VH = L.VH, C = G.cfg;
  const POP = !!(R.cards || R.evo || R.over);
  // 挨打泛红 + 低血时红边一跳一跳；白闪
  const hr = P.hp / P.max, low = hr < 0.3 ? (1 - hr / 0.3 * 0.5) * (0.3 + 0.22 * Math.sin(t0 * 6.3)) : 0, va = Math.min(1, fx.hurtA + low);
  if (va > 0.01) H.bg.img('vignette', VW / 2, VH / 2, VW, VH, colA('#ff1e28', 0.75 * va));
  if (fx.whiteFlash > 0) H.rect(0, 0, VW, VH, '#fffae1', 0.65 * clamp(fx.whiteFlash / 0.22, 0, 1));
  // 经验条
  H.rect(0, 0, VW, 0.6, 'rgba(20,24,44,0.7)'); H.rect(0, 0, VW * clamp(P.xp / R.need(P.lv), 0, 1), 0.6, '#7dffb0');
  if (!POP) H.txt(fmtTime(t0), VW / 2, 1.9, 1.6, '#fff');
  const BS = C.bosses.bosses;
  if (R.bossIdx < BS.length && !R.boss && !POP) H.txt(t('ui.bossIn', { t: fmtMS(Math.max(0, BS[R.bossIdx].at * 60 - t0)) }), VW / 2, 3.35, 0.78, '#ffd9a0');
  // 左上角暂停键
  { const px = 0.5, py = 0.95, ps = 1.8; H.rr(px, py, ps, ps, 0.4, 'rgba(20,24,44,0.7)'); H.rect(px + 0.55, py + 0.45, 0.24, 0.9, '#ffffff', 1, true); H.rect(px + 1.01, py + 0.45, 0.24, 0.9, '#ffffff', 1, true); G.btn.pz = [px - 0.3, py - 0.3, ps + 0.6, ps + 0.6]; }
  H.txt('Lv ' + P.lv, 2.7, 1.85, 1.1, '#7dffb0', 'left'); H.txt(t('ui.kills', { n: R.kills }), VW - 0.8, 1.8, 1.0, '#fff', 'right');
  if (fx.combo >= 10) H.txt(t('ui.combo', { n: fx.combo }), VW - 0.8, 4.3, 0.88 * (1 + 0.35 * fx.comboPop), '#ffe14d', 'right', 1, 0.88);
  if (R.boss) { const b = R.boss, v = fx.mv.get(b), w = VW - 4, bx = (VW - w) / 2, by = 3.05; H.rect(bx - 0.1, by - 0.1, w + 0.2, 0.82, 'rgba(18,16,30,0.85)'); H.rect(bx, by, w * (v ? v.lag : 1), 0.62, '#ffe9c2'); H.rect(bx, by, w * clamp(b.hp / b.max, 0, 1), 0.62, '#ff4646'); }   // 首领血条带残影
  if (!POP && !G.pause) {                                              // 已学的技能一排小图标（右下角是等级），后面是局内装备件数
    const y = 5.6; let x = 1.1;
    for (const id in P.skills) { const s = P.skills[id]; H.rr(x - 0.7, y - 0.7, 1.4, 1.4, 0.25, 'rgba(11,13,28,0.7)'); H.icon('ic_' + C.skills.skills[id].el, x, y - 0.1, 0.96); H.txt(String(s.lv), x + 0.5, y + 0.45, 0.5, '#ffffff', 'right'); x += 1.6; }
    const gn = R.gear.ring.length + R.gear.amulet.length; if (gn) H.txt(t('ui.gearN', { n: gn }), x - 0.4, y, 0.6, '#ffd04a', 'left');
  }
  if (fx.banner) { const k = t0 - fx.banner.t0; if (k > 1.6 || k < 0) fx.banner = null; else { const sc = k < 0.25 ? outBack(k / 0.25, 2.2) : 1, s = fx.banner.txt; const bs = Math.min(2.3, (VW - 2) / Math.max(1, textW(s, 1))); H.txt(s, VW / 2, VH * 0.25, bs * sc, '#ffe9a0', 'center', k > 1.3 ? (1.6 - k) / 0.3 : 1, bs); } }
  { const need = R.burstNeed(), k = clamp(R.charge / need, 0, 1); roundBtn(G, 'burst', t('ui.burst'), VW - 3.0, VH - 17.6, 1.9, k, k >= 1, '#ffe9a0'); }   // 右侧中下方，兽栏上面
  { const dm = C.hero.dash.cd * (P.skills.haste ? P.skills.haste.cdm : 1), k = 1 - clamp(P.dashCd / dm, 0, 1); roundBtn(G, 'dash', t('ui.dash'), VW - 3.3, VH - 12.6, 2.4, k, k >= 1, '#9fe3ff'); }
  const J = G.input.joy;
  if (J) { H.disc(J.x, J.y, 3, '#ffffff', 0.28); H.disc(J.x + G.input.mx * 2.2, J.y + G.input.my * 2.2, 1.3, '#ffffff', 0.6); }
  else if (!G.auto) { H.bg.img('ring', VW / 2 - 3, VH - 15, 6, 6, colA('#ffffff', 0.14)); H.txt(t('ui.joyHint'), VW / 2 - 3, VH - 15, 0.55, 'rgba(255,255,255,0.35)'); }   // 摇杆跟手，这里只是提示位置
  if (!POP) {
    const c = { tank: 0, heal: 0, dps: 0 }; for (const a of R.allies) c[a.role === 'tank' ? 'tank' : a.role === 'heal' ? 'heal' : 'dps']++;
    const tri = c.tank > 0 && c.heal > 0 && c.dps > 0;
    const down = R.downed.length ? t('ui.armyDown', { n: R.downed.length, s: Math.ceil(Math.min(...R.downed.map(D => D.at - t0))) }) : '';
    const s = t('ui.army', { n: R.armyN(), cap: R.capN(), tank: c.tank, heal: c.heal, dps: c.dps, down }) + (tri ? t('ui.tri') : '');
    H.txt(s, VW / 2, VH - 9.1, Math.min(0.72, (VW - 1) / Math.max(1, textW(s, 1))), tri ? '#7dffb0' : '#ffd04a');
    drawShop(G);
  }
  if (P.skills.loop && !POP) H.txt(t('ui.loops', { n: R.loops }) + (R.loops ? t('ui.loopsAvg', { a: (R.capSum / R.loops).toFixed(1), m: R.capMax }) : ''), VW / 2, VH - 10.1, 0.6, '#ffe9a0');
  drawLairs(G);
  { let bx = VW / 2 - 3; for (const K of C.economy.rune.kinds) { const left = (P.buff[K.k] || 0) - t0; if (left <= 0) continue; H.txt(t('rune.' + K.k) + ' ' + Math.ceil(left) + 's', bx, VH - 20.3, 0.72, K.c); bx += 6; } }   // 符文增益倒计时
  if (R.pend > 0 && !R.cards && !G.settings.instant && !(R.evo || R.over || G.pause)) H.adPill('lvb', t('ui.saved', { n: R.pend }), VW - 6.8, VH - 21.6, 6.2, 1.8, true, 0.85);   // 存着的升级：放在灯爆上方
  if (!R.started && !G.auto && !(POP || G.pause)) H.txt(t('ui.dragStart'), VW / 2, VH * 0.6, 1.6, '#ffffff');
  if (!(POP || G.pause)) { let n = 0; for (const e of R.ents) if (!e.dead) n++; H.txt(t('ui.perf', { n, ms: G.perf.toFixed(1) }) + (R.deaths ? t('ui.perfDeaths', { n: R.deaths }) : ''), 0.6, 4.15, 0.5, 'rgba(255,255,255,0.7)', 'left'); }
}

/** 右下角的圆按钮：一圈进度，好了就发光 */
function roundBtn(G: HordeGame, key: string, label: string, bx: number, by: number, r: number, k: number, rdy: boolean, col: string): void {
  const H = G.hud, rs = r * (rdy ? 1 + 0.05 * Math.sin(G.run.t * 8) : 1);
  if (rdy && key === 'burst') H.bg.img('glow', bx, by, rs * 3, rs * 3, colA('#ffd98a', 0.8));
  H.disc(bx, by, rs, 'rgba(20,24,44,0.62)');
  const d = (rs - 0.25) * 2 * 128 / 112; H.bg.fill('ringfill', bx, by, d, d, colA(rdy ? col : 'rgba(255,255,255,0.45)'), k);
  H.txt(label, bx, by, r * 0.42, rdy ? '#fff' : 'rgba(255,255,255,0.55)'); G.btn[key] = [bx - r - 0.4, by - r - 0.4, 2 * r + 0.8, 2 * r + 0.8];
}

/** 兽栏（竖屏）：屏幕下方 3 张卡一排，点买、长按剔除；上面一排小键：刷新、招几星、装备箱、凑对 */
function drawShop(G: HordeGame): void {
  const R = G.run, C = G.cfg, H = G.hud, VH = L.VH;
  const gap = 0.4, w = (VW - 1.0 - 2 * gap) / 3, h = 4.0, y = VH - h - 0.5, by = y - 2.05, bw = (VW - 1.0 - 3 * 0.35) / 4;
  H.icon('coin', VW - 0.95, by - 0.95, 0.85);
  H.txt(t('ui.gold', { n: Math.floor(R.gold) }), VW - 1.55, by - 0.95, 0.9, '#ffd04a', 'right');
  H.txt(t('ui.banLeft', { n: R.banLeft }) + (G.banArm ? t('ui.banArm') : '') + t('ui.banHow'), 0.6, by - 0.95, 0.6, G.banArm ? '#ff8a7a' : R.banLeft ? '#c9d2ee' : '#ff8a7a', 'left');
  H.pill('sr', t('ui.reroll', { n: R.rerollCost() }), 0.5, by, bw);
  if (R.tierMax() > 0) H.pill('st', t('ui.tier', { n: R.tier + 1 }), 0.5 + (bw + 0.35), by, bw);
  H.pill('gb', t('ui.chest', { n: R.chestP }), 0.5 + 2 * (bw + 0.35), by, bw);
  if (R.allies.length) { const left = C.economy.ads.pair - R.RUN.ads.pair; H.adPill('adp', t('ui.adPair', { n: left }), 0.5 + 3 * (bw + 0.35), by, bw, 1.5, left > 0); }
  const now = Date.now();
  for (let i = 0; i < 3; i++) {
    const c = R.shop[i], x = 0.5 + i * (w + gap); if (!c) continue;
    const d = C.mobs.defs[c.di], col = C.army.star.col[c.star - 1], cost = R.price(c.star), ok = R.gold >= cost, pr = G.press && G.press.i === i ? clamp((now - G.press.t0) / 450, 0, 1) : 0;
    H.rr(x, y, w, h, 0.5, ok ? 'rgba(24,28,51,0.9)' : 'rgba(24,28,51,0.62)'); H.rrl(x, y, w, h, col, 1, true);
    { const key = 'm_' + d.id, fi = G.frameInfo(key), s = Math.min(2.9 / (fi.w / 30), 2.9 / (fi.h / 30)); H.fg.img(key, x + 1.55, y + h / 2, fi.w / 30 * s, fi.h / 30 * s, colA('#ffffff', ok ? 1 : 0.55)); }
    const role = d.role, cx = x + w * 0.64, nm = t('mob.' + d.id);
    H.txt(nm, cx, y + 0.9, Math.min(0.74, (w * 0.7) / Math.max(1, textW(nm, 1))), '#ffffff');
    const rn = t('role.' + role), rw = textW(rn, 0.64); H.icon('role_' + role, cx - rw / 2 - 0.35, y + 2.0, 0.75); H.txt(rn, cx + 0.2, y + 2.0, 0.64, C.army.roles[role].c);
    { const sw = 0.5, n = c.star, cs = String(cost), tw0 = n * sw + 0.2 + textW(cs, 0.66), sx = cx - tw0 / 2; for (let k = 0; k < n; k++) H.icon('star', sx + sw * k + sw / 2, y + 3.15, 0.55, col, ok ? 1 : 0.6); H.txt(cs, sx + n * sw + 0.2, y + 3.15, 0.66, ok ? '#ffd04a' : '#8a8fa8', 'left'); }
    H.txt(String(i + 1), x + 0.45, y + 0.55, 0.5, 'rgba(255,255,255,0.5)');
    if (R.allies.some(a => a.di === c.di && a.star === c.star)) { H.rr(x + w / 2 - 1.6, y - 0.45, 3.2, 0.8, 0.3, '#ffe14d', 1); H.txtF(t('ui.canMerge'), x + w / 2, y - 0.05, 0.5, '#1a1408'); }
    if (pr > 0) H.rect(x, y + h - 0.3, w * pr, 0.3, '#ff4a3a', 0.5, true);
    G.btn['s' + i] = [x, y, w, h];
  }
}

// ---------- 屏外的东西：屏幕边上一个箭头 + 名字和距离（docs/01 第 2 节）
function arrowPos(G: HordeGame, dx: number, dy: number): [number, number, number] {   // 贴屏幕边，不压顶栏、兽栏、灯爆和冲刺；和别的箭头挤在一起就往屏幕中间排
  const VH = L.VH, a = Math.atan2(dy, dx), k = Math.min((VW / 2 - 2.2) / Math.abs(Math.cos(a) || 1e-6), (VH / 2 - 2.2) / Math.abs(Math.sin(a) || 1e-6));
  const top = 7.6, bot = VH - 11.5; let ax = clamp(VW / 2 + Math.cos(a) * k, 1.6, VW - 1.6), ay = clamp(VH / 2 + Math.sin(a) * k, top, bot);
  const zone = () => { if (ax > VW - 7.6 && ay > VH - 20.3) ax = VW - 7.9; };   // 右下是灯爆和冲刺两个圆钮，箭头挪到它们左边
  zone(); const dir = ay < VH / 2 ? 1 : -1;
  for (let i = 0; i < 10 && G.arrows.some(q => Math.abs(q[0] - ax) < 3.4 && Math.abs(q[1] - ay) < 1.3); i++) { ay = clamp(ay + dir * 1.3, top, bot); zone(); }
  G.arrows.push([ax, ay]); return [a, ax, ay];
}
function edgeArrow(G: HordeGame, dx: number, dy: number, label: string, col: string): void {
  const H = G.hud, [a, ax, ay] = arrowPos(G, dx, dy);
  H.icon('arrow', ax, ay, 1.3, col, 1, a * 180 / Math.PI);
  H.txt(label + ' ' + Math.round(hyp(dx, dy)) + 'm', ax - Math.cos(a) * 1.6, ay - Math.sin(a) * 1.1, 0.55, col);
}
function drawLairs(G: HordeGame): void {   // 巢穴首领、符文、磁铁：屏幕里写名字，屏幕外画边上的箭头
  const R = G.run, H = G.hud, cam = G.fx.cam, VH = L.VH; G.arrows.length = 0;
  if (R.evo || R.cards || R.over || G.pause) return;
  const off = (dx: number, dy: number) => !(Math.abs(dx) < VW / 2 - 1 && Math.abs(dy) < VH / 2 - 1);
  for (const Lr of R.lairs) {
    const dx = Lr.x - cam.x, dy = Lr.y - cam.y;
    if (!off(dx, dy)) { if (Lr.e) H.txt(t('ui.lairBoss'), VW / 2 + Lr.e.x - cam.x, VH / 2 + Lr.e.y - cam.y - Lr.e.r * 2.9, 0.7, '#ffb46a'); else if (R.t < Lr.next && R.t >= G.cfg.bosses.lair.at) H.txt(t('ui.lairRespawn', { s: Math.ceil(Lr.next - R.t) }), VW / 2 + dx, VH / 2 + dy, 0.6, '#c9a27a'); continue; }
    if (Lr.e) edgeArrow(G, dx, dy, t('ui.lair'), '#ff9a3a');
  }
  for (const q of R.pickups) { const dx = q.x - cam.x, dy = q.y - cam.y; if (off(dx, dy)) edgeArrow(G, dx, dy, q.mag ? t('ui.magnet') : t('rune.' + q.rune), pickCol(G, q.rune, q.mag)); }
  void runeIcon;
}
