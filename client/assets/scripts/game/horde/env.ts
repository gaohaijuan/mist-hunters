// 网址参数、文案、设置（存在本机）。玩家看得见的字一律走 t()（文案在 resources/i18n/zh.json、en.json）。
const W = globalThis as unknown as { location?: { search: string }; localStorage?: { getItem(k: string): string | null; setItem(k: string, v: string): void } };

let QS: URLSearchParams | null = null;
function qsObj(): URLSearchParams { if (!QS) { try { QS = new URLSearchParams(W.location?.search ?? ''); } catch { QS = new URLSearchParams(''); } } return QS; }
/** 网址参数（没有就 null） */
export function qs(name: string): string | null { return qsObj().get(name); }
export function qn(name: string, def: number): number { const v = qs(name); return v === null || v === '' || isNaN(Number(v)) ? def : Number(v); }

// ---------- 文案
let DICT: Record<string, string> = {};
export function setDict(d: Record<string, string>): void { DICT = d; }
/** 文案：{名字} 换成参数；找不到就原样返回 key（开发期一眼看出漏了哪条） */
export function t(key: string, args?: Record<string, string | number>): string {
  let s = DICT[key]; if (s === undefined) return key;
  if (args) for (const k in args) s = s.split('{' + k + '}').join(String(args[k]));
  return s;
}
export function has(key: string): boolean { return DICT[key] !== undefined; }

// ---------- 设置（docs/01 第 2 节：升级时立即选卡、音效、震动、特效）
export interface Settings { instant: boolean; sound: boolean; vib: boolean; reduce: boolean }
export const SET: Settings = (() => {
  const d: Settings = { instant: true, sound: true, vib: true, reduce: false };
  try { const s = W.localStorage?.getItem('hb_set'); if (s) Object.assign(d, JSON.parse(s)); } catch { /* 隐私模式读不出来就用默认 */ }
  if (qs('fx') === 'low') d.reduce = true;
  return d;
})();
export function saveSet(): void { try { W.localStorage?.setItem('hb_set', JSON.stringify(SET)); } catch { /* 存不了就算了 */ } }
