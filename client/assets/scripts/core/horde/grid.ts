// 空间网格：每帧开头按怪的位置重建，查「某点 r 以内的怪」用（照样机 buildGrid / near / nearest）
import type { Mob } from './types';

const CELL = 3;

export class Grid {
  private map = new Map<number, Mob[]>();
  private pool: Mob[][] = [];

  build(ents: Mob[]): void {
    for (const a of this.map.values()) { a.length = 0; this.pool.push(a); }
    this.map.clear();
    for (let i = 0; i < ents.length; i++) {
      const e = ents[i]; if (e.dead) continue;
      const k = (Math.floor(e.x / CELL) + 2048) * 4096 + Math.floor(e.y / CELL) + 2048;
      let a = this.map.get(k); if (!a) { a = this.pool.pop() || []; this.map.set(k, a); } a.push(e);
    }
  }

  /** 对 (x, y) 半径 r 内（加上怪自己的半径）每只活着的怪调 fn(e, dx, dy)，dx/dy = 怪 - 点 */
  near(x: number, y: number, r: number, fn: (e: Mob, dx: number, dy: number) => void): void {
    const x0 = Math.floor((x - r - 3.4) / CELL), x1 = Math.floor((x + r + 3.4) / CELL), y0 = Math.floor((y - r - 3.4) / CELL), y1 = Math.floor((y + r + 3.4) / CELL);
    for (let cx = x0; cx <= x1; cx++) for (let cy = y0; cy <= y1; cy++) {
      const a = this.map.get((cx + 2048) * 4096 + cy + 2048); if (!a) continue;
      for (let i = 0; i < a.length; i++) {
        const e = a[i]; if (e.dead) continue;
        const dx = e.x - x, dy = e.y - y, q = r + e.r;
        if (dx * dx + dy * dy <= q * q) fn(e, dx, dy);
      }
    }
  }
}

/** 最近的活怪（R 以内），skip 里的跳过 */
export function nearest(ents: Mob[], x: number, y: number, R: number, skip?: Mob[] | null): Mob | null {
  let b: Mob | null = null, bd = R * R;
  for (let i = 0; i < ents.length; i++) {
    const e = ents[i]; if (e.dead || (skip && skip.indexOf(e) >= 0)) continue;
    const dx = e.x - x, dy = e.y - y, d = dx * dx + dy * dy;
    if (d < bd) { bd = d; b = e; }
  }
  return b;
}
