"""兽潮爆发 一局节奏的粗模拟（docs/02-数值.md v4，照对标公式，16 分钟一章）。

用法：python3 tools/balance/pace_sim.py [--chapter 1|2|3] [--catchup 1.3]

模型很粗，只用来定初值：假设玩家把刷出来的怪都清掉（击杀比刷出晚 6 秒），
首领出场 30 秒后被打死，不买宝箱以外的东西，不模拟战斗。
真正的平衡要等规则层写好后用无头整局模拟（docs/05）。
公式和常量必须和 docs/02 一致；改数值时两边一起改。
"""
import argparse
import math

# ---- docs/02 第 2–5 节的常量 ----
SPAWN_K = 0.6                      # 刷怪预算系数
XP_A, XP_B, XP_C = 5, 4, 0.35      # 升到下一级要 round((A + B·n + C·n²) × (1 + K·max(0, n − N0)))，n = 等级 − 1
XP_N0, XP_K = 12, 0.08             # 用户 12-08：12 级以后每级多要 8%（对标没有这一项）
XP_MUL = 1.65                      # 小怪经验 = 表经验 × 1.65
GOLD_CHANCE, GOLD_AVG = 0.165, 3   # 小怪掉金币概率和平均面值
CHEST_START, CHEST_MUL, CHEST_ADD = 20, 1.3, 5
ELITE_GOLD, ELITE_XP = 15, 25
BOSS_SLOW, FINAL_SLOW = 0.45, 0.30
# 小怪种类：(出场分钟, 刷怪花费, 经验)
KINDS = [(0, 1, 1), (0.5, 1, 1), (1.2, 1, 1), (2, 2, 2), (3, 1.5, 2), (4.5, 3, 4), (6, 1.5, 2), (7.5, 2, 3), (9, 3, 4)]
CHAPTERS = {c: dict(length=16.0, bosses=(3.0, 6.0, 9.0, 12.0, 16.0), elite_first=4.0) for c in (1, 2, 3)}


def spawn_rate(m):
    """基础刷怪速率，花费点 / 秒（m = 局内分钟）。"""
    return SPAWN_K * (0.9 + 0.32 * m + 0.025 * m * m)


def elite_interval(m):
    return max(55 - 2.5 * m, 25)


def xp_need(level):
    n = level - 1
    return round((XP_A + XP_B * n + XP_C * n * n) * (1 + XP_K * max(0, n - XP_N0)))


def boss_gold(n):
    return 40 + 20 * n


def kind_mix(m):
    """按刷怪权重 min(1 + 0.5·解锁后分钟, 4) / 花费，求每只怪的期望花费和期望经验。"""
    rows = [(min(1 + 0.5 * max(0.0, m - t0), 4) / cost, cost, xp) for t0, cost, xp in KINDS if t0 <= m]
    total = sum(w for w, _, _ in rows)
    return sum(w * c for w, c, _ in rows) / total, sum(w * x for w, _, x in rows) / total


def simulate(chapter=2, catchup=1.3, dt=0.5):
    cfg = CHAPTERS[chapter]
    t, level, xp, kills, gold = 0.0, 1, 0.0, 0, 0.0
    price, bought, free_chests, budget = CHEST_START, 0, 0, 3.0
    next_elite, boss_i, pending, rows = cfg["elite_first"] * 60, 0, [], []
    bosses = cfg["bosses"]
    while t <= cfg["length"] * 60 + 1e-9:
        m = t / 60
        fighting = boss_i < len(bosses) and bosses[boss_i] * 60 <= t < bosses[boss_i] * 60 + 30
        slow = (FINAL_SLOW if boss_i == len(bosses) - 1 else BOSS_SLOW) if fighting else 1.0
        cost, kxp = kind_mix(m)
        budget += dt * spawn_rate(m) * slow * catchup
        n = int(budget // cost)
        budget -= n * cost
        pending += [(t + 6, kxp * XP_MUL, GOLD_CHANCE * GOLD_AVG)] * n
        if t >= next_elite:
            pending.append((t + 10, ELITE_XP, ELITE_GOLD))
            free_chests += 1  # 精英掉的宝箱（对标里仍要花金币买，这里只计数）
            next_elite = t + elite_interval(m) * 1.0
        if boss_i < len(bosses) and t >= bosses[boss_i] * 60 + 30:
            boss_i += 1
            xp += 60 + 20 * boss_i       # 首领经验
            gold += boss_gold(boss_i)
        pending.sort()
        while pending and pending[0][0] <= t:
            _, x, g = pending.pop(0)
            xp += x
            gold += g
            kills += 1
        while xp >= xp_need(level):
            xp -= xp_need(level)
            level += 1
        while gold >= price:
            gold -= price
            price = math.floor(price * CHEST_MUL + CHEST_ADD)
            bought += 1
        if round(t * 2) % 120 == 0:
            rows.append((round(t), level, kills, bought, free_chests, spawn_rate(m) * catchup))
        t += dt
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--chapter", type=int, default=1, choices=(1, 2, 3))
    ap.add_argument("--catchup", type=float, default=1.3, help="追杀系数的平均值（1–3）")
    a = ap.parse_args()
    print("时间   等级  击杀  买的宝箱  免费宝箱  刷怪点/秒")
    for s, lv, k, b, f, r in simulate(a.chapter, a.catchup):
        print("%2d:%02d  %3d  %5d  %6d  %8d  %8.2f" % (s // 60, s % 60, lv, k, b, f, r))


if __name__ == "__main__":
    main()
