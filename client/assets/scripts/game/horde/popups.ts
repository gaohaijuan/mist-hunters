// 弹窗（照样机 pickBack / drawPickH / choiceAds / pickRow / drawCards / drawEvo / overBtns / drawOver / drawLoot / drawPause）：
// 升级三选一、装备箱 / 巢穴装备、兵种能力、四星能力、五星终极技能（docs/04 第 8.4 节，竖屏：竖排三张横条卡），
// 暂停菜单、倒下（看广告复活 / 结算）、战利品洗炼页、结算表。广告是假的：点了直接给奖励，飘一行「看了广告」（样机就是这样）。
import type { Card, GearOpt, Popup } from '../../core/horde/index';
import type { HordeGame } from './game';
import { L, VW, clamp, colA, textW } from './kit';
import { SET, saveSet, t } from './env';
import { gainDesc, gainTxt } from './fx';
import { fmtMS, fmtN, subLines, wrapW } from './ui';

interface PickO { col: string; r: number; rar?: string; tag?: string; icon?: (cx: number, cy: number, s: number) => void; name: string; sub?: string; body?: string[]; eff?: string[]; foot?: string }
export interface OverBtn { n: string; sub?: string; ad?: boolean; fn: () => void; idx?: number; pager?: boolean }
interface PauseRow { n?: string; h?: string; fn?: () => void; main?: boolean; warn?: boolean }

/** 压暗 + 背后放射光 + 顶上小标签、大标题、一行说明 */
function pickBack(G: HordeGame, badge: string, title: string, sub: string, col: string): void {
  const O = G.pop, VH = L.VH;
  O.rect(0, 0, VW, VH, 'rgba(8,10,22,0.9)');
  const rs = Math.max(VW, VH) * 2; O.bg.img('rays', VW / 2, VH * 0.52, rs, rs, colA(col, 0.06), G.vtime * 0.04 * 180 / Math.PI);
  if (badge) O.badge(badge, VW / 2, VH * 0.055, 0.62, col);
  O.txt(title, VW / 2, VH * 0.145, Math.min(1.9, (VW - 1.5) / Math.max(1, textW(title, 1))), col);
  if (sub) subLines(sub, VW - 2, 0.7).forEach((ln, i) => O.txt(ln, VW / 2, VH * 0.145 + 1.55 + i * 0.95, Math.min(0.7, (VW - 1) / Math.max(1, textW(ln, 1))), '#c9d2ee'));
}
/** 竖屏三选一：竖排横条卡 */
function cardRect(n: number, i: number): [number, number, number, number] { const VH = L.VH, top = VH * 0.145 + 4.0, h = Math.min(9.2, (VH - top - 9) / n - 0.7); return [0.8, top + i * (h + 0.7), VW - 1.6, h]; }

/** 一张横条卡：左边方图标，中间稀有度、名字、副标题、说明，右边绿色加成，右下一行小字 */
function drawPickH(G: HordeGame, x: number, y: number, w: number, h: number, o: PickO, i: number): void {
  const O = G.pop, col = o.col, hi = o.r >= 3;
  if (hi) O.bg.img('glow', x + w / 2, y + h / 2, w + 3, h + 3, colA(col, o.r === 4 ? 0.5 + 0.15 * Math.sin(G.vtime * 5) : 0.32));
  O.rr(x, y, w, h, 0.55, '#12152a');
  O.bg.img('gradh', x + w * 0.3, y + h / 2, w * 0.6, h - 0.3, colA(col, 0.26));
  O.rrl(x, y, w, h, col, 1, hi);
  const is = Math.min(4.2, h - 2.6), ix = x + 0.9 + is / 2 + 0.3, iy = y + h / 2;
  O.bg.img('glow', ix, iy, is * 2, is * 2, colA(col, 0.45));
  O.rr(ix - is / 2, iy - is / 2, is, is, 0.35, '#0b0d1c'); O.rrl(ix - is / 2, iy - is / 2, is, is, col, 0.9);
  if (o.icon) o.icon(ix, iy, is * 0.36);
  O.disc(x + 0.8, y + 0.8, 0.5, '#0b0d1c'); O.txt(String(i + 1), x + 0.8, y + 0.82, 0.6, '#ffffff');
  if (o.tag) { const tw = textW(o.tag, 0.6) * 1.1 + 0.6; O.rect(x + w - 0.45 - tw, y + 0.45, tw, 0.9, col, 1, true); O.txtF(o.tag, x + w - 0.45 - tw / 2, y + 0.91, 0.6, '#0b0d1c'); }
  const tx = ix + is / 2 + 0.9; let ty = y + 1.1; const effW = Math.max(0, ...(o.eff || []).map(e => textW(e, 1.05))), maxW = x + w - 0.9 - effW - 0.6 - tx;
  if (o.rar) { O.txt(o.rar, tx, ty, 0.68, col, 'left'); ty += 1.2; }
  O.txt(o.name, tx, ty + 0.2, Math.min(1.3, maxW / Math.max(1, textW(o.name, 1))), o.r > 0 ? col : '#ffffff', 'left'); ty += 1.55;
  if (o.sub) { O.txt(o.sub, tx, ty, Math.min(0.7, (x + w - 0.9 - tx) / Math.max(1, textW(o.sub, 1))), '#aab4d6', 'left'); ty += 1.0; }
  for (const ln of (o.body || []).slice(0, 2)) { if (ty > y + h - 0.6) break; O.txt(ln, tx, ty, Math.min(0.72, maxW / Math.max(1, textW(ln, 1))), '#d8def0', 'left'); ty += 0.95; }
  let ey = y + h / 2 - ((o.eff || []).length - 1) * 0.65; for (const e of (o.eff || [])) { O.txt(e, x + w - 0.7, ey, 1.05, '#5fe07a', 'right'); ey += 1.3; }
  if (o.foot) O.txt(o.foot, x + w - 0.7, y + h - 0.65, 0.62, '#aab4d6', 'right');
}
/** 三选一下面一排：刷新（先免费再广告）、屏蔽（广告） */
function choiceAds(G: HordeGame, kr: string, kb: string, y: number, freeN: number, rLeft: number, bLeft: number, mode: boolean): void {
  const O = G.pop, w = 10, gap = 1.4, x0 = VW / 2 - w - gap / 2, h = 2.2;   // 手机上点得准：高 2.2 u
  if (freeN > 0) O.pill(kr, t('ui.refreshFree', { n: freeN }) + O.kh(' · R'), x0, y, w, h); else O.adPill(kr, rLeft > 0 ? t('ui.adRefresh', { n: rLeft }) + O.kh(' · R') : t('ui.refreshOut'), x0, y, w, h, rLeft > 0, 0.8);
  O.adPill(kb, mode ? t('ui.banCancel') + O.kh(' · X') : bLeft > 0 ? t('ui.adBan', { n: bLeft }) + O.kh(' · X') : t('ui.banOut'), x0 + w + gap, y, w, h, bLeft > 0 || mode, 0.8);
  const s = mode ? t('ui.banModeHint') : t('ui.adsHint');
  O.txt(s, VW / 2, y + h + 0.85, Math.min(mode ? 0.75 : 0.6, (VW - 1) / Math.max(1, textW(s, 1))), mode ? '#ff9a8a' : '#8a93b8');
}
/** 底下一排格子：技能栏或装备栏（已有的画图标，空的画空格） */
function pickRow(G: HordeGame, label: string, items: (((cx: number, cy: number, r: number) => void) | null)[]): void {
  const O = G.pop, n = items.length, s = 1.6, gap = 0.3, w = n * s + (n - 1) * gap, x0 = VW / 2 - w / 2 + 1.6, y = L.VH - 2.9;
  O.txt(label, x0 - 0.9, y + s / 2, 0.62, '#aab4d6', 'right');
  items.forEach((it, i) => { const x = x0 + i * (s + gap); O.rr(x, y, s, s, 0.22, 'rgba(11,13,28,0.85)'); O.rrl(x, y, s, s, '#ffffff', it ? 0.45 : 0.15); if (it) it(x + s / 2, y + s / 2, s * 0.32); });
}
function skillIcon(G: HordeGame, el: string): (cx: number, cy: number, r: number) => void { return (cx, cy, r) => G.pop.icon('ic_' + el, cx, cy, r * 2.4); }
function gearIcon(G: HordeGame, slot: string, col: string): (cx: number, cy: number, r: number) => void { return (cx, cy, r) => { G.pop.icon('gear_' + slot + '_band', cx, cy, r * 2.5); G.pop.icon('gear_' + slot + '_gem', cx, cy, r * 2.5, col); }; }
function glyphIcon(G: HordeGame, ch: string, col: string): (cx: number, cy: number, r: number) => void { return (cx, cy, r) => G.pop.txt(ch, cx, cy + 0.05, r * 2.2 / Math.max(1, textW(ch, 1)), col); }
function skillRow(G: HordeGame): void { const own = Object.keys(G.run.P.skills); pickRow(G, t('ui.rowSkills'), [0, 1, 2, 3, 4, 5].map(i => own[i] ? skillIcon(G, G.cfg.skills.skills[own[i]].el) : null)); }

/** 升级三选一 */
export function drawCards(G: HordeGame): void {
  const R = G.run, C = G.cfg, P = R.P, cards = R.cards as Card[], RAR = C.skills.rarity, ads = C.economy.ads;
  pickBack(G, t('ui.lvBadge', { n: P.lv }), t('ui.lvTitle'), t('ui.lvSub'), '#ffd77a');
  const n = cards.length, own = Object.keys(P.skills).length, h = cardRect(n, 0)[3], y0 = cardRect(n, n - 1)[1];
  cards.forEach((c, i) => {
    const r = Math.max(0, c.r), col = RAR[r].c; let o: PickO = { col, r, rar: t('rarity.' + r), name: '' };
    if (c.gold) o = { ...o, icon: (cx, cy) => G.pop.icon('coin', cx, cy, 1.9), name: t('gear.gold'), sub: t('ui.skillsFull'), eff: [t('gear.goldV', { v: C.economy.cardGold })] };
    else if (c.st) { const k = P.st[c.st] || 0; o = { ...o, col: '#7dffb0', r: 1, rar: t('ui.hstatRar'), tag: t('ui.tagStat'), icon: glyphIcon(G, t('hstat.' + c.st + '.icon'), '#7dffb0'), name: t('hstat.' + c.st), sub: t('ui.hstatSub', { n: k + 1, m: C.hero.hstat[c.st].max }), eff: [t('hstat.' + c.st + '.desc')], foot: t('ui.noSlot') }; }
    else if (c.nw) { const D = C.skills.skills[c.id!]; o = { ...o, tag: t('ui.tagNew'), icon: skillIcon(G, D.el), name: t('skill.' + c.id), sub: t('ui.newSkillSub', { s: t('school.' + D.el) }), body: wrapW(t('skill.' + c.id + '.desc'), 12 * 0.72, 0.72), eff: r ? ['+' + Math.round((C.skills.rarityDm[r] - 1) * 100) + '% ' + t('affix.dmg')] : [], foot: t('ui.slotFoot', { n: own + 1, m: C.skills.maxOwn }) }; }
    else { const s = P.skills[c.id!], D = C.skills.skills[c.id!]; o = { ...o, tag: 'Lv ' + (s.lv + 1), icon: skillIcon(G, D.el), name: t('skill.' + c.id), sub: t('school.' + D.el) + ' · Lv ' + s.lv + ' → ' + (s.lv + 1), body: (c.gains || []).map(g => gainDesc(C, g)).filter(Boolean), eff: (c.gains || []).map(g => gainTxt(C, g)), foot: t('ui.ownSkill') }; }
    const [x, y, w] = cardRect(n, i); drawPickH(G, x, y, w, h, o, i); G.btn['c' + i] = [x, y, w, h];
  });
  choiceAds(G, 'cr', 'cb', y0 + h + 0.7, R.skFree, ads.skR - R.RUN.ads.skR, ads.skB - R.RUN.ads.skB, G.banMode === 'sk');
  skillRow(G);
}

export function popTitle(G: HordeGame, E: Popup): { badge: string; title: string; sub: string; col: string } {
  const R = G.run, C = G.cfg;
  if (E.kind === 'gear') return { badge: E.lair ? t('ui.lairBoss') : t('ui.nth', { n: R.chestN }), title: t(E.lair ? 'gear.lair' : 'gear.chest'), sub: E.lair ? t('gear.lair.sub') : t('gear.chest.sub', { p: R.chestP }), col: '#ffd04a' };
  if (E.kind === 'buff') { const list = Object.keys(R.buffs).map(k => t('buff.' + k) + '×' + R.buffs[k]).join(t('ui.listSep')) || t('pop.none'); return { badge: t('ui.badgeBuff'), title: t('pop.buff.' + (E.from || 'boss')), sub: t('pop.buff.sub', { list }), col: '#ffe9a0' }; }
  const a = E.ally!, col = C.army.star.col[a.star - 1], args = { mob: t('mob.' + a.def.id), role: t('role.' + a.role) };
  if (E.kind === 'star5') return { badge: '★★★★★', title: t('pop.star5', args), sub: t('pop.star5.sub'), col };
  return { badge: '★★★★', title: t('pop.star4', args), sub: a.ab.length ? t('pop.star4.sub', { list: a.ab.map(k => t('abil.' + k)).join(t('ui.listSep')) }) : '', col };
}
export function gearTxt(G: HordeGame, st: string, v: number): string { const S = G.cfg.gear.stats.find(q => q.id === st); return S && S.pct ? '+' + Math.round(v * 100) + '%' : '+' + Math.round(v * 10) / 10; }

/** 装备箱、巢穴装备、兵种能力、4 星能力、5 星终极技能 */
export function drawEvo(G: HordeGame): void {
  const R = G.run, C = G.cfg, E = R.evo as Popup, gearK = E.kind === 'gear', RAR = C.skills.rarity, ads = C.economy.ads, T = popTitle(G, E);
  pickBack(G, T.badge, T.title, T.sub, T.col);
  const n = E.opts.length, h = cardRect(n, 0)[3], y0 = cardRect(n, n - 1)[1];
  E.opts.forEach((op, i) => {
    let o: PickO;
    const g = op as GearOpt;
    if (gearK && g.st) {
      const slot = g.slot!, col = RAR[g.q].c, cnt = R.gear[slot as 'ring' | 'amulet'].length, sn = t('gear.slot.' + slot), nm = t('gear.stat.' + g.st);
      o = { col, r: g.q, rar: t('rarity.' + g.q), tag: g.own ? t('ui.tagUp') : t('ui.tagNew'), icon: gearIcon(G, slot, col), name: nm, sub: sn, body: [g.own ? t('gear.own', { v: gearTxt(G, g.st, g.total || 0) }) : t('ui.gearNewSlot')], eff: [gearTxt(G, g.st, g.v || 0) + ' ' + nm], foot: t('ui.gearFoot', { slot: sn, n: g.own ? cnt : cnt + 1, m: C.gear.gear.slots[slot] }) };
    } else if (gearK) o = { col: '#ffd04a', r: 0, icon: (cx, cy) => G.pop.icon('coin', cx, cy, 1.9), name: t('gear.gold'), sub: t('ui.noGearUp'), eff: [t('gear.goldV', { v: g.gold || 0 })] };
    else {
      const A = E.ally, id = (op as { id: string }).id, pre = E.kind === 'buff' ? 'buff.' : E.kind === 'star4' ? 'abil.' : 'ult.';
      const icon = A ? (cx: number, cy: number, r: number) => { const key = 'm_' + A.def.id, fi = G.frameInfo(key), s = r * 4.6 / Math.max(fi.w, fi.h) * 30; G.pop.fg.img(key + '_o', cx, cy, fi.w / 30 * s, fi.h / 30 * s, colA(C.army.star.col[A.star - 1])); G.pop.fg.img(key, cx, cy, fi.w / 30 * s, fi.h / 30 * s, colA('#ffffff')); } : glyphIcon(G, t(pre + id).slice(0, 1), T.col);
      o = { col: T.col, r: 0, icon, name: t(pre + id), body: wrapW(t(pre + id + '.desc'), 12 * 0.72, 0.72), foot: A ? t('mob.' + A.def.id) + '（' + t('role.' + A.role) + '）' : t('ui.buffFoot') };
    }
    const [x, y, w] = cardRect(n, i); drawPickH(G, x, y, w, h, o, i); G.btn['e' + i] = [x, y, w, h];
  });
  if (gearK) {
    choiceAds(G, 'er', 'eb', y0 + h + 0.7, 0, ads.gR - R.RUN.ads.gR, ads.gB - R.RUN.ads.gB, G.banMode === 'g');
    pickRow(G, t('ui.rowGear'), ['ring', 'ring', 'amulet', 'amulet'].map((slot, i) => R.gear[slot as 'ring' | 'amulet'][i % 2] ? gearIcon(G, slot, '#ffe9a0') : null));
  } else skillRow(G);
}

// ---------- 一局的头尾（docs/01 第 9–11 条）
export function overBtns(G: HordeGame): OverBtn[] {
  const R = G.run, O = R.over; if (!O) return [];
  if (!O.won && !O.done) return R.RUN.revived ? [{ n: t('ui.settle'), fn: () => R.settle() }] : [{ n: t('ui.adRevive'), sub: t('ui.adReviveSub'), ad: true, fn: () => { R.reviveAd(); G.adFx(t('ui.adFx.revive')); } }, { n: t('ui.settle'), fn: () => R.settle() }];
  if (R.lootPage) {
    const Pg = lootPager(G), B: OverBtn[] = [];
    for (let i = Pg.pg * Pg.per; i < Math.min(R.RUN.loot.length, (Pg.pg + 1) * Pg.per); i++) B.push({ n: t('ui.adWash'), fn: () => { if (!R.RUN.loot[i].w) { R.wash(i); G.adFx(t('ui.adFx.wash')); } }, idx: i });
    if (Pg.pages > 1) B.push({ n: t('ui.prevPage'), pager: true, fn: () => { G.lootPg = Math.max(0, Pg.pg - 1); } }, { n: t('ui.nextPage'), pager: true, fn: () => { G.lootPg = Math.min(Pg.pages - 1, Pg.pg + 1); } });
    B.push({ n: t('ui.toSettle'), fn: () => R.finishLoot() }); return B;
  }
  const dbl: OverBtn[] = R.RUN.dbl ? [] : [{ n: t('ui.adDouble'), sub: t('ui.adDoubleSub'), ad: true, fn: () => { R.adSettle(); G.adFx(t('ui.adFx.double')); } }];
  return (O.won && !R.RUN.endless ? [{ n: t('ui.endless'), sub: t('ui.endlessSub'), fn: () => R.goEndless() } as OverBtn] : []).concat(dbl, [{ n: t('ui.again'), fn: () => G.restart() }]);
}
function lootPager(G: HordeGame): { per: number; pages: number; pg: number } { const VH = L.VH, y0 = VH * 0.145 + 4.2, per = clamp(Math.floor((VH - y0 - 10) / 4.85), 3, 6), pages = Math.max(1, Math.ceil(G.run.RUN.loot.length / per)); G.lootPg = Math.min(G.lootPg, pages - 1); return { per, pages, pg: G.lootPg }; }

/** 战利品页（竖屏）：每件一行，右边洗炼键 */
function drawLoot(G: HordeGame, B: OverBtn[]): void {
  const R = G.run, C = G.cfg, O = G.pop, VH = L.VH, Pg = lootPager(G), items = B.filter(b => b.idx != null), n = items.length, RAR = C.skills.rarity;
  pickBack(G, t('ui.lootBadge'), t('ui.lootTitle'), t('ui.lootSub'), '#ffd77a');
  const h = 4.3, gap = 0.55, x = 0.8, w = VW - 1.6, y0 = VH * 0.145 + 4.2;
  items.forEach((b, i) => {
    const it = R.RUN.loot[b.idx!], y = y0 + i * (h + gap), col = RAR[it.q].c;
    O.rr(x, y, w, h, 0.5, '#12152a'); O.rrl(x, y, w, h, col);
    O.txt(t('ui.lootQ', { q: t('rarity.' + it.q) }), x + 0.8, y + 0.95, 0.62, col, 'left'); O.txt(t('loot.slot.' + it.slot), x + 0.8, y + 2.6, 1.3, '#ffffff', 'left');
    const ax = x + 6.2;
    if (it.aff.length) it.aff.slice(0, 2).forEach((a, k) => O.txt(t('loot.sub.' + a), ax, y + 1.0 + k * 0.95, 0.68, '#7dffb0', 'left')); else O.txt(t('ui.noSub'), ax, y + 1.0, 0.64, '#6a7398', 'left');
    if (it.res) { const r = it.res, s = r.k === 'up' ? t('wash.up', { q: t('rarity.' + r.q) }) : r.k === 'aff' ? t('wash.aff', { sub: t('loot.sub.' + r.sub) }) : t('wash.miss', { n: r.stones || 0 }); O.txt(s, ax, y + h - 0.8, 0.66, r.k === 'miss' ? '#c9d2ee' : '#ffd77a', 'left'); }
    const bw = 6.2, bx = x + w - bw - 0.5, byy = y + (h - 1.6) / 2;
    if (it.w) { O.rr(bx, byy, bw, 1.6, 0.8, 'rgba(40,46,70,0.6)'); O.txt(t('ui.washed'), bx + bw / 2, byy + 0.8, 0.72, '#8a8fa8'); }
    else O.adPill('o' + B.indexOf(b), t('ui.adWash') + O.kh(' · ' + (i + 1)), bx, byy, bw, 1.6, true, 0.76);
  });
  let sy = y0 + n * (h + gap) + 0.4;
  if (Pg.pages > 1) {
    const left = R.RUN.loot.filter(it => !it.w).length;
    B.forEach((b, k) => { if (!b.pager) return; const prev = b.n === t('ui.prevPage'), bw2 = 6.4, bx2 = prev ? 0.8 : VW - 0.8 - bw2, on = prev ? Pg.pg > 0 : Pg.pg < Pg.pages - 1; O.pill('o' + k, b.n, bx2, sy, bw2, 2.0); if (!on) O.rr(bx2, sy, bw2, 2.0, 1.0, 'rgba(8,10,22,0.55)', 1, true); });
    O.txt(t('ui.page', { p: Pg.pg + 1, n: Pg.pages, all: R.RUN.loot.length }) + (left ? t('ui.pageLeft', { n: left }) : ''), VW / 2, sy + 1.0, 0.64, '#c9d2ee'); sy += 2.6;
  }
  sy += 0.5; O.txt(t('ui.stones', { n: R.RUN.stones }), VW / 2, sy, 0.78, '#bfe0ff');
  const bw = 15, bx = VW / 2 - bw / 2, by = Math.max(sy + 2, VH - 6); O.rr(bx, by, bw, 2.2, 0.6, '#ffd77a'); O.txtF(t('ui.toSettle') + O.kh(t('ui.enterKey')), VW / 2, by + 1.1, 0.88, '#1a1408'); G.btn['o' + (B.length - 1)] = [bx, by, bw, 2.2];
}

export function drawOver(G: HordeGame): void {
  const R = G.run, O = R.over!, P = R.P, W = G.pop, VH = L.VH, B = overBtns(G);
  if (R.lootPage) { drawLoot(G, B); return; }
  const down = !O.won && !O.done, col = O.won ? '#ffd77a' : '#ff8a7a', gold2 = '#ffd77a';
  pickBack(G, down ? t('ui.downBadge') : t('ui.settleBadge'), down ? t('ui.downTitle') : O.won ? t('ui.wonTitle') : R.RUN.endless ? t('ui.endlessOver') : O.quit ? t('ui.quitTitle') : t('ui.downTitle'), down ? (R.RUN.revived ? t('ui.reviveUsed') : t('ui.reviveHint')) : '', col);
  const lh = Math.min(1.5, (VH * 0.855 - 15.5) / 14);
  if (!down) {
    const RN = R.RUN, A = RN.ads, sp = t('ui.listSep');
    const L0: [string, string][] = [
      [t('ui.st.alive'), fmtMS(R.t) + (RN.wonAt ? t('ui.st.wonAt', { t: fmtMS(RN.wonAt) }) : '')], [t('ui.st.lv'), 'Lv ' + P.lv],
      [t('ui.st.kills'), t('ui.st.killsV', { n: fmtN(R.kills), e: RN.kE, b: RN.kB })], [t('ui.st.taken'), fmtN(RN.taken)],
      [t('ui.st.dmgHero'), fmtN(RN.dmgHero)], [t('ui.st.dmgAlly'), fmtN(RN.dmgAlly)],
      [t('ui.st.gold'), t('ui.st.goldV', { a: Math.round(R.goldIn), b: R.spent, c: R.spentG })], [t('ui.st.gear'), t('ui.st.gearV', { a: R.chestN, b: RN.kL })],
      [t('ui.st.army'), t('ui.st.armyV', { a: R.buys, b: R.merges })], [t('ui.st.best'), t('ui.st.bestV', { n: R.best })],
      [t('ui.st.deaths'), t('ui.st.deathsV', { a: R.deaths, r: RN.revived ? t('ui.st.revived') : '', b: R.lostA })], [t('ui.st.loot'), t('ui.st.lootV', { a: RN.loot.length, b: RN.stones })],
      [t('ui.st.talent'), '+' + R.talentXp() + '（' + R.talentParts().filter(q => q.v).map(q => t('talent.' + q.k) + ' ' + q.v).join(' · ') + (RN.dbl ? ' · ×2' : '') + '）'],
      [t('ui.st.ads'), t('ui.st.adsV', { n: Object.values(A).reduce((a, b) => a + b, 0) })]];
    const x0 = 1.8, y0 = VH * 0.145 + 3.2; W.rr(0.8, y0 - 1.0, VW - 1.6, L0.length * lh + 2.8, 0.5, 'rgba(18,21,42,0.92)');
    L0.forEach((r, i) => { const y = y0 + i * lh; W.txt(r[0], x0, y, 0.76, '#aab4d6', 'left'); W.txt(r[1], x0 + 5.0, y, Math.min(0.8, (VW - 1.2 - x0 - 5) / Math.max(1, textW(r[1], 1))), '#ffffff', 'left'); });
    const ay = y0 + L0.length * lh + 0.1, s1 = t('ui.st.ads1', { a: A.skR, b: A.skB, c: A.gR, d: A.gB }), s2 = t('ui.st.ads2', { a: A.pair, b: A.wash, c: A.revive, d: A.settle });
    W.txt(s1, VW / 2, ay, Math.min(0.62, (VW - 1.4) / textW(s1, 1)), '#7dffb0'); W.txt(s2, VW / 2, ay + 0.9, Math.min(0.62, (VW - 1.4) / textW(s2, 1)), '#7dffb0'); void sp;
  }
  const bw = 16, x = VW / 2 - bw / 2, by0 = down ? VH * 0.36 : VH * 0.145 + 3.2 + 14 * lh + 2.8;   // 竖屏：按钮竖着排
  B.forEach((b, i) => {
    const by = by0 + i * 2.9, main = i === 0;
    W.rr(x, by, bw, 2.3, 0.6, main ? gold2 : b.ad ? 'rgba(46,160,96,0.95)' : 'rgba(40,46,80,0.95)');
    (main ? W.txtF.bind(W) : W.txt.bind(W))(b.n, x + bw / 2, by + (b.sub ? 0.85 : 1.15), 0.95, main ? '#1a1408' : '#ffffff');
    if (b.sub) (main ? W.txtF.bind(W) : W.txt.bind(W))(b.sub, x + bw / 2, by + 1.72, 0.55, main ? '#5a4318' : '#aab4d6');
    if (!G.touch) (main ? W.txtF.bind(W) : W.txt.bind(W))(String(i + 1), x + 0.6, by + 0.5, 0.5, main ? '#5a4318' : '#aab4d6');
    G.btn['o' + i] = [x, by, bw, 2.3];
  });
}

export function pauseRows(G: HordeGame): PauseRow[] {
  const S = SET, onOff = (v: boolean) => v ? t('ui.on') : t('ui.off');
  return [
    { n: t('ui.resume'), fn: () => { G.pause = false; }, main: true },
    { h: t('ui.settings') },
    { n: t('ui.setInstant') + (S.instant ? t('ui.on') : t('ui.instantOff')), fn: () => { S.instant = !S.instant; G.run.instant = S.instant; saveSet(); } },
    { n: t('ui.setSound') + onOff(S.sound), fn: () => { S.sound = !S.sound; saveSet(); } },
    { n: t('ui.setVib') + onOff(S.vib), fn: () => { S.vib = !S.vib; saveSet(); } },
    { n: t('ui.setFx') + (S.reduce ? t('ui.fxLow') : t('ui.fxFull')), fn: () => { S.reduce = !S.reduce; saveSet(); } },
    { n: t('ui.quit'), fn: () => { G.pause = false; G.run.quit(); }, warn: true },
  ];
}
/** 暂停菜单：继续、设置、退出本局 */
export function drawPause(G: HordeGame): void {
  const O = G.pop; pickBack(G, t('ui.pauseBadge'), t('ui.pauseTitle'), t('ui.pauseSub'), '#9fe3ff');
  let y = L.VH * 0.145 + 3.6, k = 0; const x = 2, w = VW - 4;
  for (const r of pauseRows(G)) {
    if (r.h) { O.txt(r.h, x, y + 0.6, 0.66, '#8a93b8', 'left'); y += 1.3; continue; }
    const h = r.main ? 2.6 : 2.1; O.rr(x, y, w, h, 0.6, r.main ? '#ffd77a' : r.warn ? 'rgba(120,40,40,0.85)' : 'rgba(30,36,64,0.95)');
    (r.main ? O.txtF.bind(O) : O.txt.bind(O))(r.n!, VW / 2, y + h / 2 + 0.03, r.main ? 1.0 : Math.min(0.76, (w - 0.8) / Math.max(1, textW(r.n!, 1))), r.main ? '#1a1408' : '#ffffff');
    G.btn['p' + k] = [x, y, w, h]; k++; y += h + 0.5;
  }
}
