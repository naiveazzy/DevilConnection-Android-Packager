#!/usr/bin/env bash
# ============================================================
# 自动下载并配置全部构建工具链
# 用法: ./setup.sh
# 架构: 自动识别 aarch64 / x86_64(Linux),并自动适配 Termux(Android)
# 幂等: 已下载/已配置的部分会自动跳过,可重复执行。
# 所有工具的版本与手动下载地址见 README.md「工具链与版本」章节。
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$ROOT/tyrano2android-main"
ARCH="$(uname -m)"
case "$ARCH" in
  aarch64|arm64)  ARCH_JDK="aarch64"; ARCH_DEB="arm64" ;;
  x86_64|amd64)   ARCH_JDK="x64";    ARCH_DEB="" ;;
  *) echo "不支持的架构: $ARCH (仅支持 Linux aarch64 / x86_64)"; exit 1 ;;
esac
echo "==> 架构: $ARCH"

# Termux(Android)检测: Termux 使用 bionic libc,无法执行 glibc 版 Temurin JDK,需改用 Termux 官方 openjdk-21
IS_TERMUX=0
if [ -n "${TERMUX_VERSION:-}" ] || [ -n "${PREFIX:-}" ] || [ "$(uname -o 2>/dev/null)" = "Android" ]; then
  IS_TERMUX=1
  echo "==> 检测到 Termux/Android 环境"
fi

need_cmd() { command -v "$1" >/dev/null 2>&1 || { echo "缺少命令: $1 (请先安装)"; exit 1; }; }
need_cmd curl; need_cmd unzip; need_cmd tar; need_cmd node; need_cmd python3

# ---------- 0. npm 依赖: @electron/asar(解包 app.asar 用) ----------
echo "==> [0/5] @electron/asar"
if node -e "require('@electron/asar')" 2>/dev/null; then
  echo "  已安装,跳过"
else
  mkdir -p "$ROOT/npm-cache"
  npm install --no-save --no-audit --no-fund --cache "$ROOT/npm-cache" @electron/asar
fi

# ---------- 1. JDK 21(含 javac) ----------
echo "==> [1/5] JDK 21"
if [ "$IS_TERMUX" = "1" ]; then
  # Termux 下不能运行 glibc 版 Temurin JDK,必须使用 Termux 官方 openjdk-21
  TERMUX_JDK_DIR="${PREFIX:-/data/data/com.termux/files/usr}/lib/jvm/java-21-openjdk"
  echo "==> Termux 环境: 使用 Termux OpenJDK 21"
  if [ -x "$TERMUX_JDK_DIR/bin/javac" ]; then
    echo "  已安装,跳过"
  else
    echo "  安装 openjdk-21 ..."
    need_cmd pkg
    pkg install -y openjdk-21
  fi
  [ -x "$TERMUX_JDK_DIR/bin/javac" ] || { echo "Termux OpenJDK 21 安装异常"; exit 1; }
  JDK_DIR="$TERMUX_JDK_DIR"
  echo "  使用 JDK: $JDK_DIR"
else
  JDK_DIR="$ROOT/jdk-21.0.12+8"
  echo "==> JDK 21 (Temurin $ARCH_JDK)"
  if [ -x "$JDK_DIR/bin/javac" ]; then
    echo "  已存在,跳过"
  else
    # 固定版本 URL;若失效可改用 latest: https://api.adoptium.net/v3/binary/latest/21/ga/linux/<arch>/jdk/hotspot/normal/eclipse
    JDK_URL="https://api.adoptium.net/v3/binary/version/jdk-21.0.12%2B8/linux/${ARCH_JDK}/jdk/hotspot/normal/eclipse"
    echo "  下载 $JDK_URL ..."
    curl -fL --retry 3 -o "$ROOT/jdk21.tar.gz" "$JDK_URL"
    mkdir -p "$ROOT/_jdk_tmp"
    tar xzf "$ROOT/jdk21.tar.gz" -C "$ROOT/_jdk_tmp"
    rm -f "$ROOT/jdk21.tar.gz"
    # 解包目录名可能带版本号,统一为 jdk-21.0.12+8
    mv "$ROOT/_jdk_tmp"/jdk-21* "$JDK_DIR"
    rm -rf "$ROOT/_jdk_tmp"
    [ -x "$JDK_DIR/bin/javac" ] || { echo "JDK 解包异常"; exit 1; }
  fi
fi
export JAVA_HOME="$JDK_DIR"

# ---------- 2. Android SDK(cmdline-tools + platform/build-tools) ----------
SDK_DIR="$ROOT/android-sdk"
echo "==> [2/5] Android SDK"
if [ -d "$SDK_DIR/platforms/android-34" ] && [ -d "$SDK_DIR/build-tools/36.0.0" ]; then
  echo "  已存在,跳过"
else
  mkdir -p "$SDK_DIR/cmdline-tools"
  # cmdline-tools 版本 11076708(latest);手动下载: https://developer.android.com/studio#command-line-tools-only
  curl -fL --retry 3 -o "$ROOT/cmdline-tools.zip" \
    "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
  unzip -q "$ROOT/cmdline-tools.zip" -d "$ROOT/_ct_tmp"
  rm -f "$ROOT/cmdline-tools.zip"
  rm -rf "$SDK_DIR/cmdline-tools/latest"
  mv "$ROOT/_ct_tmp/cmdline-tools" "$SDK_DIR/cmdline-tools/latest"
  rm -rf "$ROOT/_ct_tmp"
  SDKMANAGER="$SDK_DIR/cmdline-tools/latest/bin/sdkmanager"
  export ANDROID_USER_HOME="$ROOT/android-user-home"
  mkdir -p "$ANDROID_USER_HOME"
  echo "  接受许可证..."
  yes | "$SDKMANAGER" --sdk_root="$SDK_DIR" --licenses >/dev/null 2>&1 || true
  echo "  安装 platforms;android-34 / build-tools;36.0.0 / platform-tools ..."
  "$SDKMANAGER" --sdk_root="$SDK_DIR" \
    "platforms;android-34" "build-tools;36.0.0" "platform-tools"
fi

# ---------- 3. aapt2(aarch64 专用:Google 无 aarch64 版;Termux 使用官方包,普通 Linux 使用 Debian 构建) ----------
if [ "$ARCH_DEB" != "" ]; then
  if [ "$IS_TERMUX" = "1" ]; then
    echo "==> [3/5] aapt2 (Termux 原生 aarch64)"
    # Termux/Android 使用 bionic libc,不能执行 glibc 版 Debian aapt2;
    # Termux 官方 aapt2 依赖新版 abseil-cpp,需一并安装/升级。
    if command -v aapt2 >/dev/null 2>&1 && aapt2 version >/dev/null 2>&1; then
      echo "  已安装且可用,跳过"
    else
      echo "  安装/升级 aapt2 与依赖 ..."
      need_cmd pkg
      pkg install -y aapt2 abseil-cpp
    fi
    command -v aapt2 >/dev/null 2>&1 || { echo "aapt2 安装异常"; exit 1; }
    aapt2 version >/dev/null || { echo "aapt2 不可执行,请先运行 pkg upgrade 或 pkg install -y aapt2 abseil-cpp"; exit 1; }
  else
    echo "==> [3/5] aapt2 (Debian aarch64) + 依赖库"
    AAPT_DIR="$ROOT/aapt-trixie"
    LIBS_DIR="$ROOT/libs-extract"
    if [ -x "$AAPT_DIR/usr/lib/android-sdk/build-tools/debian/aapt2" ]; then
      echo "  已存在,跳过"
    else
      mkdir -p "$AAPT_DIR" "$LIBS_DIR"
      fetch_deb() { # $1=URL  $2=目标目录
        local url="$1" dest="$2" tmp
        tmp="$(mktemp -d)"
        echo "  下载 $(basename "$url")"
        curl -fL --retry 3 -o "$tmp/pkg.deb" "$url"
        (cd "$tmp" && ar x pkg.deb && tar xf data.tar.*)
        mkdir -p "$dest"
        cp -r "$tmp/usr" "$dest/"
        rm -rf "$tmp"
      }
      DEB="https://deb.debian.org/debian/pool/main"
      SEC="https://security.debian.org/debian-security/pool/updates/main"
      # aapt2 本体 + 同源库
      fetch_deb "$DEB/a/android-platform-frameworks-base/aapt_14~beta1-3_${ARCH_DEB}.deb"        "$AAPT_DIR"
      fetch_deb "$DEB/a/android-platform-frameworks-base/android-libaapt_14~beta1-3_${ARCH_DEB}.deb" "$LIBS_DIR/trixie-android-libaapt_14~beta1-3_arm64"
      fetch_deb "$DEB/a/android-platform-frameworks-base/android-libandroidfw_14~beta1-3_${ARCH_DEB}.deb" "$LIBS_DIR/trixie-android-libandroidfw_14~beta1-3_arm64"
      # android-platform-tools 库
      for lib in base utils log ziparchive backtrace cutils; do
        fetch_deb "$DEB/a/android-platform-tools/android-lib${lib}_34.0.5-12_${ARCH_DEB}.deb" "$LIBS_DIR/trixie-android-lib${lib}_34.0.5-12_arm64"
      done
      # protobuf + 7z
      fetch_deb "$DEB/p/protobuf/libprotobuf32t64_3.21.12-11+deb13u1_${ARCH_DEB}.deb" "$LIBS_DIR/trixie-libprotobuf32t64"
      fetch_deb "$SEC/p/p7zip/p7zip-full_16.02+really26.02+dfsg-0+deb12u1_${ARCH_DEB}.deb" "$LIBS_DIR/p7zip-full"
      [ -x "$AAPT_DIR/usr/lib/android-sdk/build-tools/debian/aapt2" ] || { echo "aapt2 安装异常"; exit 1; }
    fi
  fi
else
  echo "==> [3/5] aapt2: x86_64 无需额外下载(使用 AGP 自带 aapt2),跳过"
fi

# ---------- 4. 签名密钥(不存在则生成) ----------
echo "==> [4/5] 签名密钥"
if [ -f "$PROJECT/devilconnection.keystore" ]; then
  echo "  已存在,跳过"
else
  "$JDK_DIR/bin/keytool" -genkeypair -v \
    -keystore "$PROJECT/devilconnection.keystore" \
    -alias devilconnection -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass devilconnection123 -keypass devilconnection123 \
    -dname "CN=DevilConnection, OU=Android, O=DevilConnection, L=Unknown, ST=Unknown, C=CN"
  echo "  已生成 (store/key 密码: devilconnection123)"
fi

echo ""
echo "==> 全部就绪。下一步:"
echo "  1. 将游戏解包:    ./extract_and_patch.sh [app.asar 路径]"
echo "  2. 构建 APK:      ./build_apk.sh"
echo "  详细流程见 README.md"
