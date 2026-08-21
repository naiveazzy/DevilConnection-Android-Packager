#!/usr/bin/env bash
# ============================================================
# 一键: 解包 app.asar → 移入游戏数据 → 应用全部补丁
# 用法: ./extract_and_patch.sh [app.asar 路径]
#   默认: ../resources/app.asar(即与游戏目录并排放置时的路径)
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ASAR="${1:-$ROOT/../resources/app.asar}"
GAME="$ROOT/package/game"

[ -f "$ASAR" ] || { echo "错误: 未找到 $ASAR"; exit 1; }
node -e "require('@electron/asar')" 2>/dev/null || { echo "缺少 @electron/asar,请先运行 ./setup.sh"; exit 1; }

echo "==> 解包 $ASAR ..."
rm -rf "$ROOT/extracted"
node "$ROOT/extract_stream.js" "$ASAR" "$ROOT/extracted"

echo "==> 移入游戏数据 ..."
rm -rf "$GAME"
mkdir -p "$GAME"
mv "$ROOT/extracted/data" "$GAME/data"
mv "$ROOT/extracted/tyrano" "$GAME/tyrano"
mv "$ROOT/extracted/index.html" "$GAME/index.html"
mv "$ROOT/extracted/electron_latest.js" "$GAME/electron_latest.js"
rm -rf "$ROOT/extracted"

echo "==> 应用数据补丁 ..."
"$ROOT/apply_patches.sh" "$GAME"

echo ""
echo "==> 完成。游戏数据位于 $GAME,下一步运行 ./build_apk.sh"
