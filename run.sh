#!/usr/bin/env bash
# HordeBurst 常用命令(docs/05-开发规范.md 第 3、4 节)。
#   ./run.sh check    语法检查(gdparse) + Godot 无头测试;和 CI 相同。没有 Godot 时只跑语法检查并明说。
#   ./run.sh parse    只跑语法检查(252 上没有 Godot,平时用这个)
#   check 还会跑 client/ 的规则层:TypeScript 类型检查 + 单测(要 node)
# Godot 用环境变量 GODOT 指定(默认找 PATH 里的 godot)。
set -u
cd "$(dirname "$0")"
cmd="${1:-check}"

parse() {
  local files; files=$(git ls-files '*.gd')
  if command -v gdparse >/dev/null 2>&1; then gdparse $files
  else uvx --from "gdtoolkit==4.*" gdparse $files; fi
}

godot_tests() {
  local g="${GODOT:-godot}" fail=0 out
  "$g" --headless --path . --import >/tmp/hb_import.log 2>&1 || true
  for t in check smoke menu_check i18n_check ads_check; do
    out=$("$g" --headless --path . --script "res://tests/$t.gd" 2>&1); code=$?
    echo "$out" | tail -3
    if [ $code -ne 0 ] || echo "$out" | grep -qE "SCRIPT ERROR|Parse Error|^BAD |failures=[1-9]"; then
      echo "FAIL $t (exit $code)"; echo "$out" | grep -E "SCRIPT ERROR|Parse Error|^BAD |ERROR" | head -20; fail=1
    else echo "PASS $t"; fi
  done
  return $fail
}

client_check() {
  [ -d client ] || return 0
  if ! command -v node >/dev/null 2>&1; then echo "未跑规则层检查:没有 node"; return 0; fi
  ( cd client && { [ -d node_modules ] || npm ci --silent --no-audit --no-fund; } && npm run -s typecheck && npm test 2>&1 | tail -8 )
}

case "$cmd" in
  parse) parse && echo "PARSE OK" ;;
  check)
    parse || { echo "PARSE FAIL"; exit 1; }
    echo "PARSE OK"
    client_check || { echo "CLIENT FAIL"; exit 1; }
    [ -d client ] && echo "CLIENT OK"
    if command -v "${GODOT:-godot}" >/dev/null 2>&1; then godot_tests || exit 1; echo "CHECK OK"
    else echo "未跑 Godot 无头测试:这台机器没有 Godot(CI 和 Windows 上会跑)"; fi ;;
  *) echo "用法: ./run.sh check | parse"; exit 2 ;;
esac
