# DevilConnection — Android 打包说明

基于 [tyrano2android](https://github.com/Yunbierdika/tyrano2android) 模板打包的安卓版本。

## 文件说明

| 文件/目录 | 说明 |
|---|---|
| `DevilConnection-v1.0-release.apk` | 安卓应用安装包（约 227KB，仅含引擎与启动器） |
| `game/` | 游戏数据目录（约 6.3GB），含 `data/`、`tyrano/`、`index.html` 等 |

> **为什么不是单个 APK？** 游戏数据约 6.3GB（其中 5.4GB 为 PNG/APNG 动画资源）。
> Google 的安卓打包工具链硬性限制单个 APK 不能超过 4GB（zip32 格式），且 APNG 动画无法无损转码压缩，
> 因此采用「小 APK + 外部数据目录」的标准方案（安卓上大型游戏通常采用类似方案）。

## 安装步骤

### 1. 安装 APK

直接安装 `DevilConnection-v1.0-release.apk` 即可（需允许"安装未知来源应用"）。

### 2. 导入游戏数据（二选一）

**方式一：应用内导入（推荐，Android 11+ 必用）**

1. 将 `game` 文件夹传到手机（例如 `Download/` 目录，可用数据线或网盘）。
2. 打开 DevilConnection 应用，在"游戏数据未安装"页面点击 **「选择游戏数据文件夹并导入」**。
3. 在系统文件选择器中选中 `game` 文件夹，等待复制完成（约 6.3GB，需几分钟到十几分钟）。
4. 复制完成后会自动进入游戏。

**方式二：手动复制（USB 数据线，Android 10 及以下）**

1. 手机连接电脑（文件传输模式）。
2. 将 `game` 文件夹整体复制到手机的 `Android/data/game.devilconnection/files/` 目录下，
   最终路径应为 `Android/data/game.devilconnection/files/game/index.html`。
3. 打开应用，点击「我已放入数据，重新检测」。

## 游戏数据路径

- 游戏数据：`Android/data/game.devilconnection/files/game/`
- 存档目录：`Android/data/game.devilconnection/files/save/`（与 PC 版存档互通，可直接拷入/拷出）
- 错误日志：`Android/data/game.devilconnection/files/log.txt`

## 应用信息

- 包名：`game.devilconnection`
- 最低系统：Android 8.0（API 26）
- 目标系统：Android 14（API 34）
- 屏幕方向：横屏
- 存档：点游戏中保存按钮后写入 `files/save/`，无需任何权限

## 常见问题

- **安装失败"应用未安装"**：确认系统 ≥ Android 8.0，且未与包名冲突。
- **导入后仍提示数据未安装**：确认选择的是 `game` 文件夹本身（内含 `index.html`）。
- **声音/视频无法播放**：确认 `game/` 目录完整（不要只拷部分文件）。
- **打开提示"加载失败"**：查看 `files/log.txt` 日志。

## 黑屏问题修复（v1.0 更新说明）

> **症状**：导入数据后打开应用，黑屏无反应。
> **原因**：原游戏自带的 `electron_latest.js`（Electron 专用）把引擎的 `$.loadText` 覆盖成依赖
> `window.api` 的实现，而安卓 WebView 没有 `window.api`，游戏启动加载 `Config.tjs` 时抛异常，引擎初始化中断。
> **修复**：
> 1. `game/index.html` 不再加载 `electron_latest.js`（原版引擎自身已含等价的初始化逻辑）。
> 2. `game/tyrano_player.js` 增加防御性 `$.loadText`（ajax 实现）与 `$.openWebFromApp` 覆盖，
>    即使旧版 `index.html` 仍加载 `electron_latest.js` 也能正常启动。
> 3. 新版 APK 的导入改为**增量同步**：已存在且大小相同的文件自动跳过，只复制变更的文件，
>    重复导入只需几秒。

**已装过旧数据包的用户，按下面任一种方式更新（只需更新两个小文件）：**

- **方式 A（推荐）**：安装新版 APK，打开应用 → 帮助页点「选择游戏数据文件夹并导入」→
  重新选择同一 `game` 文件夹 → 应用会自动只更新 `index.html` 和 `tyrano_player.js`（几秒完成）。
- **方式 B（Android 10 及以下，USB）**：用电脑直接覆盖
  `Android/data/game.devilconnection/files/game/` 下的 `index.html` 和 `tyrano_player.js` 两个文件即可。

**如果仍然黑屏**：打开 `Android/data/game.devilconnection/files/log.txt`，
新版应用会把 JS 控制台错误也写入该日志；把日志内容发给我以便进一步排查。

## 卡在加载界面（v1.2 更新说明 — 已定位根因）

> **症状**：能进入加载界面，但一直无法进入主菜单。
> **根因（已从 log.txt 确认）**：游戏启动时会通过 `system/apng.ks` 注册并预加载 **61 个 APNG 动画**
> （`[load_apng]` 等待全部加载完成才继续）。加载依赖 `tyrano/libs/apng.js` 里的 Web Worker 解析 APNG，
> 而该库用 `new Uint8Array(blob.buffer)` 读取数据——PC 版传入的是 Node Buffer（有 `.buffer` 属性），
> 安卓版 `fetch().arrayBuffer()` 返回的是纯 ArrayBuffer（**没有 `.buffer`**），导致所有图片解析失败返回
> `null`，`[load_apng]` 的完成计数永远达不到，场景无限等待 → 卡在加载界面。
> **修复（数据侧，无需重装 APK）**：已修补 `game/tyrano/libs/apng.js`，把传入数据统一归一化为
> `{ buffer }` 形式，经本地验证可正确解析出全部 24 帧动画。同时顺带修复了主线程 `loadAPNG`
> （存档菜单背景图）的同类问题。
> **附带改进（新版 APK）**：`_tyrano_player` 接口改为页面加载完成后再调用，不再在启动日志中报错。

**更新步骤**：打开应用 → 帮助页点「选择游戏数据文件夹并导入」→ 重新选择同一个 `game` 文件夹
（增量同步会自动更新 `tyrano/libs/apng.js` 等变更文件）。**建议同时安装新版 APK**（含上述附带改进）。
若仍异常，请把 `log.txt` 发给我。

## 视频黑屏/不自动关闭（v1.3 更新说明 — 已从 log.txt 定位）

> **症状**：部分场景应播放视频处黑屏但有声音；应自动关闭的视频在播完后残留不消失。
> **根因（log.txt 显示 `net::ERR_FAILED` 反复重试）**：之前为媒体文件实现的 HTTP Range/206 分块响应
> 与 WebView 的 `shouldInterceptRequest` 媒体管线不兼容——WebView 对拦截的媒体不支持 206，
> 导致视频流加载失败（黑屏、`ended` 事件不触发、视频不关闭）。
> **修复**：
> 1. **新版 APK（必须更新）**：`/game/` 文件一律返回 200 完整内容（与官方 WebViewAssetLoader
>    行为一致），不再返回 206；manifest 显式开启硬件加速。
> 2. **数据侧**：引擎 `movie` 标签（`tyrano/plugins/kag/kag.tag_ext.js`）与 `movie_with_bg` 插件
>    均增加错误回退——视频加载失败时自动清理并继续剧情，不会卡死或残留。

**更新步骤（这次必须同时更新 APK 和数据）**：
1. 安装新版 `DevilConnection-v1.0-release.apk`。
2. 打开应用 → 「选择游戏数据文件夹并导入」→ 重新选择 `game` 文件夹（增量同步会更新
   `tyrano/plugins/kag/kag.tag_ext.js`）。
若仍有问题，把新的 `log.txt` 发给我。

## 无法读档（v1.5 更新说明 — 已从 log.txt 定位）

> **症状**：可以存档，但读档失败。
> **根因（log.txt 显示 `require is not defined (libs.js:840)`）**：读档流程（`loadGameData`）会调用
> `[clear_autosave]` → `$.clearStorage('file', key)`，而 `libs.js` 原版 `$.clearStorage` 的 file 分支
> 依赖 `require('fs-extra')`（Electron 专用），安卓 WebView 没有 `require` → 读档直接崩溃。
> 存档流程不调用它，所以「能存不能读」。
> **修复**：
> 1. **新版 APK（必须更新）**：`appJsInterface` 新增 `clearStorage(fileName)`（真正删除存档文件），
>    与存档读写同路径（`files/save/`）。
> 2. **数据侧**：`tyrano_player.js` 覆盖 `$.clearStorage`——file 模式经 `appJsInterface` 删除，
>    localStorage 模式保持原逻辑。

**更新步骤（APK 和数据都要更新）**：
1. 安装新版 `DevilConnection-v1.0-release.apk`。
2. 打开应用 → 「选择游戏数据文件夹并导入」→ 重新选择 `game` 文件夹（增量同步更新 `tyrano_player.js`）。

## 视频播放前闪现"破损图案"（v1.6 更新说明 — 已定位）

> **症状**：播放视频（如 `e.mp4`、标题循环背景、场景循环背景）前会短暂闪现一个
> 类似破损图片的图标，随后视频才显示。
> **根因（你的判断正确）**：那不是破损图片，而是 **WebView 在视频可播放前绘制的
> 播放占位图标**（深色框 + 播放三角）。三个视频标签都在视频数据就绪前就把元素显示出来：
> - `[layermode_movie]`（`kag.tag.js`）：`time=0` 时 `fadeIn(0)` 立即显示；
> - `[title_loop]` / `[bg_loop]`（title_loop 插件）：MediaSource blob 视频直接显示。
> 请求日志证实所有资源请求均成功（无失败、无缺失），与资源无关。
> **修复（数据侧）**：三个标签均改为**视频可播放（canplay/playing）后再显示**，
> 播放前保持隐藏，占位图标不再闪现；加载失败自动清理并继续剧情（含 5 秒兜底防卡死）。

**更新步骤**：打开应用 → 「选择游戏数据文件夹并导入」→ 重新选择 `game` 文件夹
（增量同步更新 `kag.tag.js`、`title_loop/main.js`、`title_loop/bg_loop.js`）。
APK 已精简请求日志（仅保留错误级），建议一并安装。

## 点击对话偶发“下一段被快进一部分”（v1.7 更新说明）

> **症状**：打字中点一下→当前对话立即显示完（正常）；但有时在当前对话显示完后点一下，
> 会推进到下一段且下一段文本被直接输出了一部分（随机发生）。
> **根因**：安卓 WebView 偶发把**同一次触点派发两次 click 事件**——第一次推进到下一段对话，
> 第二次（几乎同时）落在新文本打字中，把快进标记置位，导致新文本被快进一部分。
> **修复（数据侧）**：`kag.key_mouse.js` 的点击推进处理器加 **300ms 防抖**
> （与游戏自带的 350ms 双击缩放防护同思路），同一时刻的重复 click 只处理一次。

**更新步骤**：打开应用 → 「选择游戏数据文件夹并导入」→ 重新选择 `game` 文件夹
（增量同步更新 `tyrano/plugins/kag/kag.key_mouse.js`）。

## 重新打包（开发者）

见 `build_apk.sh` 与源码目录 `tyrano2android-main/`。

## 汉化版数据（v1.4）

数据包已替换为「恶魔连结 - 古今狐白日语社 - 简体中文 Ver1.01」汉化版（重新解包汉化 app.asar 并重新应用全部修复）。

**更新到设备**：安装（或保留）现有 APK，打开应用 → 重新导入 `game` 文件夹（增量同步会自动更新大量汉化变更文件）。

> 提示：若旧存档（`files/save/`）与新汉化版不兼容导致读取异常，可删除 `files/save/` 目录后重新开始。
