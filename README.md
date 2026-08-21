# DevilConnection Android 打包器
## 该项目由我和dsh合作进行，如果你了解这一点则可以继续阅读
**你需要提前准备好游戏本体（汉化补丁需要在winlator上打好），之后便可根据这个项目编译出可在安卓上游玩的APK**
目前经过测试能够运行的环境如下：
- archlinux x86_64
- termux aarch64
- archlinuxarm with droidspaces aarch64


将 Tyrano 游戏《恶魔连结》的游戏资源(`resources/app.asar`,汉化版需自己安装)**在本地编译为安卓 APK** 的项目。
基于 [tyrano2android](https://github.com/Yunbierdika/tyrano2android)(MIT)模板改造,支持 Linux **aarch64 与 x86_64**。

> ⚠️ 本项目**不包含任何游戏数据**。你需要自己拥有游戏的 `app.asar`(游戏资源包),用本项目解包、打补丁、构建。
> 游戏本体与资源的版权归原作者所有,请仅用于个人用途。

## 特性

- **一键自动下载全部工具链**(`./setup.sh`),无需手动安装 JDK / Android SDK / aapt2
- 支持 **ARM64(aarch64)与 x86_64** Linux 主机(aarch64 自动改用 Debian 原生 aapt2)
- 解决了一系列 Tyrano 游戏在安卓 WebView 下的兼容问题(见[数据补丁](#数据补丁清单))
- 游戏数据 6.3GB 超过 APK 4GB(zip32)硬限制 → 采用「小 APK + 外部数据目录」方案,
  存档保存在 `Android/data/game.devilconnection/files/save/`,与 PC 版互通

## 目录结构

```
├── setup.sh               ← 自动下载全部工具链(JDK/SDK/aapt2/npm 依赖/签名密钥)
├── extract_and_patch.sh   ← 一键:解包 app.asar → 移入数据 → 应用全部补丁
├── build_apk.sh           ← 构建 release APK
├── apply_patches.sh       ← 单独应用数据补丁(幂等,可重复执行)
├── extract_stream.js      ← app.asar 流式解包器(支持 >2GB 归档)
├── tyrano2android-main/   ← 安卓工程源码(全部改动已包含)
├── patches/               ← 数据补丁说明 + 补丁版 tyrano_player.js
└── package/               ← 输出目录(APK 与游戏数据,gitignored)
```

## 环境要求

| 项 | 要求 |
|---|---|
| 操作系统 | Linux(aarch64 或 x86_64);macOS/Windows 未测试 |
| 命令 | `bash` `curl` `unzip` `tar` `ar` `python3` `node`(≥18)`npm` |
| 磁盘 | ≥ 12GB(工具链约 3GB + 游戏数据约 6.3GB + 构建缓存) |
| 游戏 | 你拥有的 `resources/app.asar`(游戏资源包) |

## 快速开始

```bash
# 1. 下载本项目,并进入目录
git clone <本仓库地址> && cd DevilConnection-Android

# 2. 自动下载全部工具链(JDK 21 / Android SDK / aapt2 / npm 依赖 / 生成签名密钥)
./setup.sh

# 3. 解包游戏资源并应用补丁(参数为 app.asar 路径;默认 ../resources/app.asar)
#    例如游戏目录与本项目平级: /path/to/Game/resources/app.asar
./extract_and_patch.sh /path/to/Game/resources/app.asar

# 4. 构建 APK
./build_apk.sh
# 产物: package/DevilConnection-v1.0-release.apk

# 5. 安装到设备
#    ① 安装 APK;② 将 package/game 文件夹传到手机;
#    ③ 打开应用 → 「选择游戏数据文件夹并导入」→ 选择 game 文件夹。
#    (Android 10 及以下也可直接复制到 Android/data/game.devilconnection/files/ 下)
```

游戏更新(`app.asar` 变化)时,只需重跑 `./extract_and_patch.sh` + `./build_apk.sh`。

## 工具链与版本

以下工具**全部由 `setup.sh` 自动下载**;若自动下载失败(网络/失效),可按表手动下载并放置到对应目录,
`setup.sh` 检测到已存在会跳过。

### 自动下载清单

| 工具 | 版本 | 用途 | 落盘目录 |
|---|---|---|---|
| Temurin JDK | 21.0.12+8 | 编译(需要含 javac 的完整 JDK) | `jdk-21.0.12+8/` |
| Android cmdline-tools | 11076708 (latest) | sdkmanager | `android-sdk/cmdline-tools/latest/` |
| Android platform | android-34 | compileSdk | `android-sdk/platforms/android-34/` |
| Android build-tools | 36.0.0 | 打包工具 | `android-sdk/build-tools/36.0.0/` |
| Android platform-tools | latest | adb 等(可选) | `android-sdk/platform-tools/` |
| aapt2(aarch64 专用) | 14~beta1-3(Debian 构建) | 资源编译器(Google 无 aarch64 版) | `aapt-trixie/` + `libs-extract/` |
| @electron/asar | latest | 解包 app.asar | `node_modules/` |
| Gradle | 9.3.0 | 构建(由 wrapper 自动下载) | `gradle-home/` |
| Android Gradle Plugin | 9.0.1 | AGP(由 Gradle 自动拉取) | `gradle-home/` |
| androidx activity-ktx / webkit / documentfile | 1.9.3 / 1.11.0 / 1.0.1 | 应用依赖(由 Gradle 自动拉取) | `gradle-home/` |

### 手动下载地址(自动下载失败时)

| 工具 | 手动地址 |
|---|---|
| Temurin JDK 21 (aarch64) | https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.12%2B8/OpenJDK21U-jdk_aarch64_linux_hotspot_21.0.12_8.tar.gz |
| Temurin JDK 21 (x64) | https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.12%2B8/OpenJDK21U-jdk_x64_linux_hotspot_21.0.12_8.tar.gz |
| Temurin JDK 21 (API,自动选最新) | https://api.adoptium.net/v3/binary/latest/21/ga/linux/\<aarch64\|x64\>/jdk/hotspot/normal/eclipse |
| Android cmdline-tools | https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip |
| Android SDK 各包 | 用 `sdkmanager "platforms;android-34" "build-tools;36.0.0" "platform-tools"`;包清单见 https://dl.google.com/android/repository/repository2-3.xml |
| Gradle 9.3.0 | https://services.gradle.org/distributions/gradle-9.3.0-bin.zip(wrapper 会自动下载,无需手动) |
| @electron/asar | `npm install @electron/asar` |

### aarch64 专用:Debian aapt2 依赖(由 setup.sh 下载,共 11 个 .deb)

> 背景:Google 官方 aapt2 只有 x86-64;ARM64 Linux 上需使用 Debian 打包的原生 aapt2
> (由 Android 14 源码构建,故 compileSdk 上限为 34,androidx 依赖相应降级)。

| 包 | 版本 | 来源池 |
|---|---|---|
| aapt | 14~beta1-3 | android-platform-frameworks-base |
| android-libandroidfw | 14~beta1-3 | android-platform-frameworks-base |
| android-libaapt | 14~beta1-3 | android-platform-frameworks-base |
| android-libbase | 34.0.5-12 | android-platform-tools |
| android-libutils | 34.0.5-12 | android-platform-tools |
| android-liblog | 34.0.5-12 | android-platform-tools |
| android-libziparchive | 34.0.5-12 | android-platform-tools |
| android-libbacktrace | 34.0.5-12 | android-platform-tools |
| android-libcutils | 34.0.5-12 | android-platform-tools |
| libprotobuf32t64 | 3.21.12-11+deb13u1 | protobuf |
| p7zip-full | 16.02+really26.02+dfsg-0+deb12u1 | p7zip(security 更新) |

统一下载地址格式:`https://deb.debian.org/debian/pool/main/<池>/<目录>/<包>_<版本>_arm64.deb`
(p7zip-full 在 `https://security.debian.org/debian-security/pool/updates/main/p/p7zip/`)。
下载后解包:每个 .deb 用 `ar x` 解出 `data.tar.*`,再 `tar xf` 释放到
`aapt-trixie/`(aapt 包)或 `libs-extract/<包名>/`(其余),保持 `usr/` 目录结构。

## 工作原理与关键决策

1. **为什么不是单个大 APK?** 游戏数据约 6.3GB(其中 5.4GB 为 PNG/APNG 动画),
   超过 Google 工具链的 APK 4GB(zip32)硬限制,且 APNG 无法无损压缩。
   → 采用「小 APK(仅引擎+启动器,约 227KB)+ 外部数据目录 `files/game/`」方案,
     应用内提供 SAF 文件夹选择导入,Android 11+ 也能使用。
2. **为什么 compileSdk=34?** aarch64 的 Debian aapt2 只能解析 API≤34 的 android.jar。
3. **为什么关闭资源优化?** 旧 aapt2 下 AGP 的 `optimizeReleaseResources` 输出为空,
   通过 `android.enableResourceOptimizations=false` 关闭。
4. **存档/读档/视频等兼容修复** 全部是数据侧补丁,见下节。

## 数据补丁清单

详见 [`patches/PATCHES.md`](patches/PATCHES.md)。摘要:

| # | 文件 | 修复 |
|---|---|---|
| 1 | index.html | 移除 electron_latest.js(其 `$.loadText` 依赖 `window.api`,安卓无此接口会导致启动黑屏);保护 `window.api` 调用;加载 tyrano_player.js |
| 2 | tyrano_player.js | ajax `$.loadText` / `$.openWebFromApp` / `$.clearStorage`(经 appJsInterface)/ 媒体错误日志 |
| 3 | tyrano/libs/apng.js | ArrayBuffer 归一化(修复 `[load_apng]` 等待 61 个 APNG 加载时无限卡死) |
| 4 | kag.tag_ext.js | 视频 fgmode/bgmode 加载失败自动跳过,避免卡死 |
| 5 | movie_with_bg.js | 视频自动跳过兜底 |
| 6 | kag.tag.js | `layermode_movie` 可播放后再显示(修复视频播放前闪现占位图标) |
| 7 | title_loop / bg_loop | MediaSource 视频可播放后再显示 |
| 8 | kag.menu.js | 安卓隐藏存档/读取/历史列表翻页箭头(与 PC 版观感一致) |
| 9 | kag.key_mouse.js | 点击推进 300ms 防抖(修复偶发"下一段对话被快进一部分") |

## 常见问题

- **setup.sh 下载失败/超时**:手动按上表下载并放置;`setup.sh` 检测到已存在会跳过。
- **构建报错 "SDK location not found"**:确认已运行 `./setup.sh`;`build_apk.sh` 会自动生成 `local.properties`。
- **构建报错 aapt2**:aarch64 主机请确认 `aapt-trixie/usr/lib/android-sdk/build-tools/debian/aapt2` 存在(运行 `./setup.sh`)。
- **安装后提示数据未安装**:按「快速开始」第 5 步导入 `package/game` 文件夹。
- **游戏黑屏/卡加载/无法读档/视频异常**:确认数据补丁已应用(`./apply_patches.sh`),旧数据请重新执行 `./extract_and_patch.sh`。
- **更换签名**:修改 `tyrano2android-main/gradle.properties` 中的 keystore 配置,或重新生成密钥。
- **想改包名/应用名**:改 `tyrano2android-main/app/build.gradle.kts` 的 `applicationId` 与 `res/values/strings.xml`。

## 许可与致谢

- 本项目:MIT(见 LICENSE)
- [tyrano2android](https://github.com/Yunbierdika/tyrano2android)(MIT)——安卓打包模板
- [TyranoScript/TyranoBuilder](https://tyrano.jp/)——游戏引擎
- Debian 项目——aarch64 aapt2 及依赖库
- 游戏《DevilConnection》及其资源版权归原作者所有,本项目不包含任何游戏数据
