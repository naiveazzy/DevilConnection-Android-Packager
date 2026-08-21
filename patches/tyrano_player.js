const TyranoPlayer = (function () {
  // コンストラクタ
  function TyranoPlayer(storage_url) {
    if (!(this instanceof TyranoPlayer)) {
      return new TyranoPlayer(storage_url)
    }
    this.storage_url = storage_url
  }

  TyranoPlayer.prototype.pauseAllAudio = function () {
    //tyranoのすべてのaudioを停止する。
    const bgm_objs = TYRANO.kag.tmp.map_bgm
    const se_objs = TYRANO.kag.tmp.map_se

    Object.values(bgm_objs).forEach((bgm) => bgm.pause())
    Object.values(se_objs).forEach((se) => se.pause())
  }

  TyranoPlayer.prototype.resumeAllAudio = function () {
    //tyranoのすべてのaudioを再開する。
    const bgm_objs = TYRANO.kag.tmp.map_bgm

    if (!TYRANO.kag.stat.current_bgm) return

    const currentBgm = bgm_objs[TYRANO.kag.stat.current_bgm] || bgm_objs[0]
    if (currentBgm) currentBgm.play()
  }
  return TyranoPlayer
})()

//ティラノプレイヤーの定義
var _tyrano_player = new TyranoPlayer('')

//セーブデータ
$.setStorage = function (key, val) {
  if ('appJsInterface' in window) {
    appJsInterface.setStorage(key, escape(JSON.stringify(val)))
  }
}

$.getStorage = function (key) {
  //とりあえず、データは保存する
  if ('appJsInterface' in window) {
    try {
      const json_str = appJsInterface.getStorage(key)
      if (json_str == '') return null
      return unescape(json_str)
    } catch (e) {
      console.log(e)
    }
  }
}

// ---------------------------------------------------------------
// 安卓 WebView 修复
// ---------------------------------------------------------------

// electron_latest.js 会把 $.loadText 覆盖成依赖 window.api（Electron 专用）的实现，
// 安卓 WebView 没有 window.api，启动时加载 Config.tjs 会抛异常导致黑屏。
// 这里恢复为 ajax 实现（本文件在 index.html 中最后加载，覆盖生效）。
$.loadText = function (file_path, callback) {
  $.ajax({
    url: file_path + '?' + Math.floor(Math.random() * 1000000),
    cache: false,
    success: function (text) {
      callback(text)
    },
    error: function () {
      console.log('file not found:' + file_path)
      callback('')
    },
  })
}

// [web] 标签在安卓下通过 window.open 打开链接
$.openWebFromApp = function (url) {
  window.open(url)
}

// 媒体元素（视频/音频）加载失败时输出到控制台，便于写入 log.txt 排查
document.addEventListener(
  'error',
  function (e) {
    var t = e.target
    if (t && (t.tagName === 'VIDEO' || t.tagName === 'AUDIO')) {
      try {
        console.error(
          'media error on ' + (t.currentSrc || '?') + ' code=' + (t.error ? t.error.code : '?')
        )
      } catch (err) {}
    }
  },
  true
)

// libs.js 原版 $.clearStorage 在 file 模式下依赖 require('fs-extra')（Electron 专用），
// 安卓 WebView 没有 require，读档（loadGameData → clear_autosave）时会崩溃导致无法读档。
// 这里覆盖为通过 appJsInterface 删除存档文件。
$.clearStorage = function (type, key = '') {
  if (type == 'file') {
    if ('appJsInterface' in window && key) {
      appJsInterface.clearStorage(key)
    }
  } else {
    key ? localStorage.removeItem(key) : localStorage.clear()
  }
}

