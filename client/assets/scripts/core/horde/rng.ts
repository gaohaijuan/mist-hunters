// 种子随机数：照样机的 rnd() / lrnd()（mulberry32）。一局两条流：
//   rnd  —— 规则（刷怪、暴击、选卡、兽栏、合成……）
//   lrnd —— 战利品、洗炼、符文种类（种子 ^ 0x5bd1e995），不打乱原来的局
export class Rng {
  s: number;
  constructor(seed: number) { this.s = seed | 0; }
  /** [0, 1) */
  next(): number {
    this.s = (this.s + 0x6D2B79F5) | 0;
    let x = Math.imul(this.s ^ (this.s >>> 15), 1 | this.s);
    x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x;
    return ((x ^ (x >>> 14)) >>> 0) / 4294967296;
  }
  /** [a, b) */
  range(a: number, b: number): number { return a + (b - a) * this.next(); }
  /** 0..n-1 */
  int(n: number): number { return (this.next() * n) | 0; }
}

export function lootSeed(seed: number): number { return (seed ^ 0x5bd1e995) | 0; }
