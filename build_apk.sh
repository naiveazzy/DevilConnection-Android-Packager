#!/usr/bin/env bash
# ============================================================
# 构建 release APK
# 用法: ./build_apk.sh
# 前置: 先运行 ./setup.sh 下载工具链;数据已就绪(./extract_and_patch.sh 或手动)。
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$ROOT/tyrano2android-main"
ARCH="$(uname -m)"

# ---------- 工具链路径(由 setup.sh 下载) ----------
JAVA_HOME="${JAVA_HOME:-$ROOT/jdk-21.0.12+8}"
GRADLE_USER_HOME="${GRADLE_USER_HOME:-$ROOT/gradle-home}"
ANDROID_USER_HOME="${ANDROID_USER_HOME:-$ROOT/android-user-home}"
SDK_DIR="$ROOT/android-sdk"
export TMPDIR="${TMPDIR:-$ROOT/tmp}"
mkdir -p "$TMPDIR" "$GRADLE_USER_HOME" "$ANDROID_USER_HOME"

# ---------- 工具链检查 ----------
[ -x "$JAVA_HOME/bin/javac" ] || { echo "错误: 缺少 JDK,请先运行 ./setup.sh"; exit 1; }
[ -d "$SDK_DIR/platforms/android-34" ] || { echo "错误: 缺少 Android SDK,请先运行 ./setup.sh"; exit 1; }

# ---------- aapt2 选择 ----------
AAPT2=""
if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then
  AAPT2="$ROOT/aapt-trixie/usr/lib/android-sdk/build-tools/debian/aapt2"
  [ -x "$AAPT2" ] || { echo "错误: 缺少 aarch64 aapt2,请先运行 ./setup.sh"; exit 1; }
  # aapt2 依赖的共享库搜索路径(自动收集 libs-extract/aapt-trixie 下的库目录)
  LD_LIBRARY_PATH=""
  while IFS= read -r d; do LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$d"; done < <(
    find "$ROOT/libs-extract" -type d \( \
      -path "*trixie-*/usr/lib/aarch64-linux-gnu" -o \
      -path "*trixie-*/usr/lib/aarch64-linux-gnu/android" -o \
      -path "*p7zip-full/usr/lib/p7zip" \) 2>/dev/null
  )
  export LD_LIBRARY_PATH="${LD_LIBRARY_PATH#:}"
  echo "==> 使用 aapt2 (Debian aarch64): $AAPT2"
  "$AAPT2" version
else
  echo "==> x86_64: 使用 AGP 自带 aapt2"
fi

# ---------- 生成项目路径配置(local.properties / gradle.properties) ----------
echo "==> 生成路径配置 ..."
printf 'sdk.dir=%s\n' "$SDK_DIR" > "$PROJECT/local.properties"
GP="$PROJECT/gradle.properties"
if [ -n "$AAPT2" ]; then
  if grep -q "^android.aapt2FromMavenOverride=" "$GP"; then
    sed -i "s|^android.aapt2FromMavenOverride=.*|android.aapt2FromMavenOverride=$AAPT2|" "$GP"
  else
    printf '\nandroid.aapt2FromMavenOverride=%s\n' "$AAPT2" >> "$GP"
  fi
else
  # x86_64 不需要 override
  sed -i "/^android.aapt2FromMavenOverride=/d" "$GP" || true
fi

cd "$PROJECT"
export JAVA_HOME GRADLE_USER_HOME ANDROID_USER_HOME

echo "==> 构建 release APK ..."
./gradlew :app:assembleRelease

APK="$PROJECT/app/build/outputs/apk/release/app-release.apk"
echo "==> 构建完成: $APK"
ls -la "$APK"

mkdir -p "$ROOT/package"
cp "$APK" "$ROOT/package/DevilConnection-v1.0-release.apk"
echo "==> 安装包已复制到: $ROOT/package/DevilConnection-v1.0-release.apk"
echo "==> 提示: 游戏数据在 package/game/,安装 APK 后通过应用内导入或手动复制到设备。"
