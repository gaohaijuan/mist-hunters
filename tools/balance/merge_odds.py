# 两只同名同星合成高一星（结果随机种类）的概率。K = 兵池里的种类数（10 种，剔除 2 种 = 8，剔除 3 种 = 7）
import random, math, statistics, sys
from math import factorial

def first_dup(K):
    """从 K 种里均匀抽，抽到第一次出现重复时一共抽了几只的期望（生日问题）"""
    return sum(factorial(K) / (factorial(K - n) * K ** n) for n in range(0, K + 1))

def pair_prob(K, n):
    """手里同一星级有 n 只（种类随机），至少有一对同名的概率"""
    if n > K: return 1.0
    p = 1.0
    for i in range(n): p *= (K - i) / K
    return 1 - p

def sim(K, cap, cd, timers, T=960, runs=4000, seed=1, start=20):
    """一局 T 秒；从 start 秒起每 cd 秒俘获 1 只（种类在兵池里均匀随机）；同名同星两只自动合成高一星（随机种类）；
    兵数上限 cap，满了且新抓的配不上对就作废；1–3 星到点叛变（timers 秒），4 星以上永久。返回各星级「一局至少合出一次」的概率和首次时间中位数"""
    rng = random.Random(seed); got = {k: 0 for k in range(2, 6)}; first = {k: [] for k in range(2, 6)}; wasted = []
    for _ in range(runs):
        army = []   # [kind, star, expire]
        best_t = {}; w = 0; t = start
        while t <= T:
            army = [u for u in army if u[2] > t]                          # 叛变的走掉
            k = rng.randrange(K); new = [k, 1, t + timers[0]]
            if len(army) >= cap and not any(u[0] == k and u[1] == 1 for u in army): w += 1; t += cd; continue
            army.append(new)
            changed = True
            while changed:                                                 # 连锁合成
                changed = False
                for s in range(1, 5):
                    seen = {}
                    for i, u in enumerate(army):
                        if u[1] != s: continue
                        if u[0] in seen:
                            j = seen[u[0]]; a, b = army[j], army[i]
                            army = [x for x in army if x is not a and x is not b]
                            ns = s + 1; army.append([rng.randrange(K), ns, t + timers[ns - 1] if ns <= 3 else 1e18])
                            if ns not in best_t: best_t[ns] = t
                            changed = True; break
                        seen[u[0]] = i
                    if changed: break
            t += cd
        for s in range(2, 6):
            if s in best_t: got[s] += 1; first[s].append(best_t[s])
        wasted.append(w)
    return {s: (got[s] / runs, statistics.median(first[s]) if first[s] else None) for s in range(2, 6)}, statistics.mean(wasted)

if __name__ == '__main__':
    print('== 公式：不限兵数、不叛变时')
    for K in (10, 9, 8, 7, 6):
        print(f'K={K:2d}  抽到第一对平均要 {first_dup(K):.2f} 只；手里 3 只有一对 {pair_prob(K,3):.0%}，5 只 {pair_prob(K,5):.0%}')
    print('\n== 模拟：一局 16 分钟，第 20 秒起每 cd 秒抓 1 只；叛变 1/2/3 星 秒数；兵数上限 cap')
    for cd, timers in ((10, (60, 90, 120)), (10, (35, 60, 90)), (8, (60, 90, 120))):
        for cap in (10, 15):
            print(f'\n-- 俘获冷却 {cd} 秒，叛变 {timers}，兵数上限 {cap}')
            for K, lab in ((10, '不剔除'), (8, '剔除 2 种'), (7, '剔除 3 种'), (6, '剔除 4 种')):
                r, w = sim(K, cap, cd, timers)
                def f(s):
                    p, m = r[s]; return f'{p:6.1%}' + (f'（中位 {int(m//60)}:{int(m%60):02d}）' if m else '            ')
                print(f'K={K:2d} {lab:5s} 至少一只 3星 {f(3)}  4星 {f(4)}  5星 {f(5)}  抓了作废平均 {w:.0f} 只')
