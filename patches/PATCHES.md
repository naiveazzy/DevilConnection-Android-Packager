# 数据侧补丁清单（重新解包 app.asar 后需重新应用）

以下所有修改都作用于 `game/` 目录（外部游戏数据），不含 APK。

## 1. index.html
- 移除 `<script src="./electron_latest.js"></script>`（其把 `$.loadText` 覆盖为 `window.api` 实现，安卓无 `window.api` 导致启动黑屏）
- 内联脚本中 `window.api.returnProcess()` 等调用用 try/catch 保护
- 在 `</head>` 前加入 `<script type="text/javascript" src="tyrano_player.js"></script>`

## 2. tyrano_player.js（来自模板，asar 中不存在，需复制补丁版）
- `$.setStorage`/`$.getStorage` → 经 `appJsInterface` 读写（模板原有）
- `$.loadText` → ajax 实现（防 electron_latest.js 覆盖后黑屏）
- `$.openWebFromApp` → window.open
- 媒体元素（video/audio）加载失败 → console.error（写入 log.txt）
- `$.clearStorage` → file 模式经 `appJsInterface.clearStorage(key)`（修复读档时 require('fs-extra') 崩溃）
- 补丁版文件备份在本目录 `patches/tyrano_player.js`

## 3. tyrano/libs/apng.js
- `onmessage`/`loadAPNG`/`loadAPNGForWorker` 增加 `toBufferLike` 归一化：
  安卓 fetch().arrayBuffer() 返回纯 ArrayBuffer（无 .buffer），而 `APNG.load()` 用 `blob.buffer`，
  导致解析失败 `resolve(null)` → `[load_apng]` 无限等待（卡加载界面）

## 4. tyrano/plugins/kag/kag.tag_ext.js（引擎 movie/bgmovie 标签）
- fgmode 分支：`nextOnce`（ended/error/skip/4 秒超时统一走）→ 视频失败自动跳过并移除
- bgmode 分支：加 `error` 监听 → 清理并继续（is_wait_bgmovie 时 nextOrder）

## 5. data/others/plugin/movie_with_bg/movie_with_bg.js
- fgmode 分支：同 kag.tag_ext.js 的 nextOnce 兜底（ended/error/skip/4 秒超时）

## 6. tyrano/plugins/kag/kag.tag.js
- `layermode_movie`：视频 `canplay`/`playing` 后再 fadeIn 显示（修复播放前闪现 WebView 视频占位图标），
  error 时移除并继续，5 秒兜底
- （旧版还补过 is_click_text 相关，见 9）

## 7. data/others/plugin/title_loop/main.js、bg_loop.js
- MediaSource blob 视频 `display:none` 直到 `canplay`/`playing`（修复标题/场景循环背景视频的占位图标闪现）

## 8. tyrano/plugins/kag/kag.menu.js
- 三处（displaySavePage / displayLoadPage / displayLog）把箭头显示条件改为
  `'pc' != $.userenv() && 'android' != $.userenv()`（安卓隐藏存档/读取/历史列表的上下翻页箭头）

## 9. tyrano/plugins/kag/kag.key_mouse.js
- 点击推进处理器加 300ms 防抖（`that.lastClickAt`）：修复同一触点偶发派发两次 click，
  导致“点击推进到下一段”的同时把下一段文本快进一部分
