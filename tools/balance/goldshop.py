# 金币招募（自走棋式）：常驻 3 格商店，金币够就买（平均每 iv 秒买得起 1 只）；挑能配对的那张；不叛变；
# 队伍上限 cap，满了就卖掉一只配不上对的 1 星腾位置（卖了不算）；两只同名同星 → 高一星随机种类
import random, statistics
def run(K, iv, cap, T=960, runs=4000, seed=5, start=20):
    rng = random.Random(seed); got = {k: 0 for k in range(2, 6)}; first = {k: [] for k in range(2, 6)}
    for _ in range(runs):
        army = []; best = {}; shop = rng.sample(range(K), 3); t = start
        while t <= T:
            have1 = {u[0] for u in army if u[1] == 1}
            idx = next((i for i, k in enumerate(shop) if k in have1), None)
            if idx is None and len(army) >= cap:                         # 满了又没有能配的：卖一只 1 星，换一张新的
                ones = [u for u in army if u[1] == 1]
                if ones: army.remove(ones[0]); idx = 0
                else: t += iv; continue
            if idx is None: idx = 0
            k = shop[idx]; army.append([k, 1]); shop[idx] = rng.randrange(K)
            changed = True
            while changed:
                changed = False
                for s in range(1, 5):
                    seen = {}
                    for i, u in enumerate(army):
                        if u[1] != s: continue
                        if u[0] in seen:
                            a, b = army[seen[u[0]]], army[i]; army[:] = [x for x in army if x is not a and x is not b]
                            army.append([rng.randrange(K), s + 1]); best.setdefault(s + 1, t); changed = True; break
                        seen[u[0]] = i
                    if changed: break
            t += iv
        for s in range(2, 6):
            if s in best: got[s] += 1; first[s].append(best[s])
    f = lambda s: f'{got[s]/runs:6.1%}' + (f'（中位 {int(statistics.median(first[s])//60)}:{int(statistics.median(first[s])%60):02d}）' if first[s] else '            ')
    return f(3), f(4), f(5)
for iv, cap in ((15, 8), (20, 8), (25, 8), (20, 6)):
    print(f'\n== 金币商店：平均每 {iv} 秒买 1 只（一局约 {int(940/iv)} 只），队伍上限 {cap}，不叛变')
    for K, lab in ((10, '不剔除'), (8, '剔除 2 种'), (7, '剔除 3 种')):
        a, b, c = run(K, iv, cap); print(f'K={K:2d} {lab:5s}  3星 {a}  4星 {b}  5星 {c}')
