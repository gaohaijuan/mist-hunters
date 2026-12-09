#!/usr/bin/env bash
# art_gen.sh — 在 252（Linux）上用 Codex 画一张图，和 tools/art_gen.ps1 同一套约定（用户 2026-12-09：不用 Windows 的 Codex，用 252 上的）。
# 用法（在仓库根目录）：
#   tools/art_gen.sh <提示词名> [参考图1,参考图2,...] [输出名]
#   提示词：art/prompts/<提示词名>.prompt.txt（英文）；参考图是相对仓库根目录的路径或绝对路径，只附自己游戏的图
#   输出：art/raw/<输出名>.png（原图，不进仓库）和 .log；输出名不写就等于提示词名。同一份提示词要画几次就给不同的输出名。
# 模型 gpt-6-luna、推理档 low，写死（gpt-6.2-luna 用 ChatGPT 账号登录时不支持）。
# Codex 的登录目录用环境变量 HB_CODEX_HOME 指定；不指定就用本会话所在的 Orca（环境变量 ORCA_USER_DATA）当前管理的那个账号（codex-runtime-home 里记的 accountId），再不行用 ~/.codex。
# 12-09 实测：~/.codex 用量到上限，~/.codex-2 没有画图工具，Orca 管理的账号能画。同时最多跑 2 条。
set -u
name="${1:?用法: tools/art_gen.sh <提示词名> [参考图,...] [输出名]}"; refs="${2:-}"; out="${3:-$name}"
root="$(cd "$(dirname "$0")/.." && pwd)"; cd "$root"
if [ -z "${HB_CODEX_HOME:-}" ] && [ -n "${ORCA_USER_DATA:-}" ]; then
  id=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1])).get('accountId') or '')" "$ORCA_USER_DATA/codex-runtime-home/shared-runtime-auth-provenance.json" 2>/dev/null)
  [ -n "$id" ] && [ -d "$ORCA_USER_DATA/codex-accounts/$id/home" ] && HB_CODEX_HOME="$ORCA_USER_DATA/codex-accounts/$id/home"
fi
export CODEX_HOME="${HB_CODEX_HOME:-$HOME/.codex}"
pf="art/prompts/$name.prompt.txt"; mkdir -p art/raw
png="art/raw/$out.png"; log="art/raw/$out.log"; last="art/raw/$out.last.txt"
[ -f "$pf" ] || { echo "ART_GEN FAIL no prompt file: $pf"; exit 2; }
args=(exec -m gpt-6-luna -c model_reasoning_effort=low --skip-git-repo-check --sandbox workspace-write -o "$last")
IFS=',' read -ra R <<< "$refs"
for r in "${R[@]}"; do [ -z "$r" ] && continue; [ -f "$r" ] || { echo "ART_GEN FAIL no reference image: $r"; exit 2; }; args+=(--image "$r"); done
rm -f "$last"; t0=$(date +%s)
# 固定结尾：只画一张、不自查不后处理（否则会为小事反复重画）
{ cat "$pf"; printf '\n\nGenerate exactly one image (no drafts, no variations). Use your image generation tool. Do not inspect, verify, re-generate or post-process the image afterwards. Reply in Simplified Chinese (简体中文): give only the saved file path; if it failed, say why in Chinese.\n'; } | codex "${args[@]}" - > "$log" 2>&1
code=$?
# 找图：先看最后一条回复里的路径，再按会话号找这次会话出的图（取最后一张）
img=""
[ -f "$last" ] && img=$(grep -o '/[^ "`)<>|]*generated_images/[^ "`)<>|]*\.png' "$last" | tail -1)
if [ -z "$img" ] || [ ! -f "$img" ]; then
  sid=$(grep -o 'session id: *[0-9a-f-]\{20,\}' "$log" | head -1 | sed 's/.*: *//')
  [ -n "$sid" ] && img=$(ls -t "$CODEX_HOME/generated_images/$sid"/*.png 2>/dev/null | head -1)
fi
if [ -z "$img" ] || [ ! -f "$img" ]; then echo "ART_GEN FAIL no image (codex exit $code): $(grep -m1 '^ERROR' "$log" | cut -c1-160) see $log"; exit 1; fi
cp "$img" "$png"; rm -f "$last"
size=$(python3 -c "import struct,sys;d=open(sys.argv[1],'rb').read(24);print('%dx%d'%struct.unpack('>II',d[16:24]))" "$png")
echo "ART_GEN OK $png $size $(( $(date +%s) - t0 ))s"
