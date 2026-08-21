#!/usr/bin/env bash
# ============================================================
# 数据侧补丁应用脚本
# 用法: ./apply_patches.sh [游戏数据目录]
#   默认目标: ./package/game
# 功能: 将本项目的全部数据侧修复应用到(重新解包后的)游戏数据目录。
# 幂等: 已打补丁的文件会自动跳过。
# ============================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GAME="${1:-$ROOT/package/game}"
PATCHED_TP="$ROOT/patches/tyrano_player.js"

[ -f "$GAME/index.html" ] || { echo "错误: 未找到 $GAME/index.html"; exit 1; }
echo "==> 补丁目标: $GAME"

# ---------- 1. index.html ----------
echo "==> [1/9] index.html"
python3 - "$GAME/index.html" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "tyrano_player.js" in s and "Android WebView には" in s:
    print("  已打过补丁,跳过"); sys.exit(0)
old1 = """      window.process = window.api.returnProcess()
      window.__dirname = window.api.returnDirName()"""
new1 = """      // Android WebView には window.api が存在しないため、例外を握りつぶす
      try {
        window.process = window.api.returnProcess()
        window.__dirname = window.api.returnDirName()
      } catch (e) {}"""
assert old1 in s, "index.html inline script not found"
s = s.replace(old1, new1)
old2 = """    <!-- Electron対応 -->
    <script src="./electron_latest.js"></script>
  </head>"""
new2 = """    <!-- 注: electron_latest.js 依赖 window.api(Electron 专用), 安卓 WebView 无此接口,
         会覆盖 $.loadText 导致游戏启动黑屏, 故此处不加载 -->

    <!-- Android プレイヤー -->
    <script type="text/javascript" src="tyrano_player.js"></script>
  </head>"""
assert old2 in s, "index.html electron_latest block not found"
s = s.replace(old2, new2)
open(p, "w", encoding="utf-8").write(s)
print("  已应用")
PYEOF

# ---------- 2. tyrano_player.js (模板文件, 直接复制补丁版) ----------
echo "==> [2/9] tyrano_player.js"
if [ -f "$GAME/tyrano_player.js" ] && grep -q "clearStorage = function" "$GAME/tyrano_player.js"; then
  echo "  已打过补丁,跳过"
else
  cp "$PATCHED_TP" "$GAME/tyrano_player.js"
  echo "  已复制补丁版"
fi

# ---------- 3. tyrano/libs/apng.js ----------
echo "==> [3/9] tyrano/libs/apng.js"
python3 - "$GAME/tyrano/libs/apng.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "toBufferLike" in s:
    print("  已打过补丁,跳过"); sys.exit(0)
old = """onmessage = e => {
  const blob = e.data
  loadAPNGForWorker(blob).then(apngBlob => {
    postMessage(apngBlob)
    close()
  })
}"""
new = """onmessage = e => {
  const data = e.data
  const blob = data instanceof ArrayBuffer ? { buffer: data } : data
  loadAPNGForWorker(blob).then(apngBlob => {
    postMessage(apngBlob)
    close()
  })
}

function toBufferLike(data) {
  if (data instanceof ArrayBuffer) return { buffer: data }
  return data
}"""
assert old in s, "apng.js onmessage block not found"
s = s.replace(old, new)
s = s.replace("return new APNG().load(blob)", "return new APNG().load(toBufferLike(blob))")
open(p, "w", encoding="utf-8").write(s)
print("  已应用")
PYEOF

# ---------- 4. tyrano/plugins/kag/kag.tag_ext.js ----------
echo "==> [4/9] tyrano/plugins/kag/kag.tag_ext.js"
python3 - "$GAME/tyrano/plugins/kag/kag.tag_ext.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "bgmovie error" in s:
    print("  已打过补丁,跳过"); sys.exit(0)
old_fg = """    } else {
      video.style.zIndex = 199999
      video.addEventListener('ended', function (e) {
        $('.tyrano_base').find(`#${videoId}`).remove()
        if ('false' == pm.bgmode && 'false' == pm.skip) {
          $('.layer_event_click').css('display', '')
        }
        that.kag.ftag.nextOrder()
      })
      'true' == pm.skip &&
        $(video).on('click touchstart', function (e) {
          $(video).off('click touchstart')
          $('.tyrano_base').find(`#${videoId}`).remove()
          that.kag.ftag.nextOrder()
        })
    }"""
new_fg = """    } else {
      video.style.zIndex = 199999
      var advanced = false
      function nextOnce() {
        if (advanced) return
        advanced = true
        $('.tyrano_base').find(`#${videoId}`).remove()
        if ('false' == pm.bgmode && 'false' == pm.skip) {
          $('.layer_event_click').css('display', '')
        }
        that.kag.ftag.nextOrder()
      }
      video.addEventListener('ended', nextOnce)
      video.addEventListener('error', function () {
        console.error('movie error: ' + url + ' code=' + (video.error ? video.error.code : '?'))
        nextOnce()
      })
      'true' == pm.skip &&
        $(video).on('click touchstart', function (e) {
          $(video).off('click touchstart')
          nextOnce()
        })
      if ('true' == pm.skip) {
        setTimeout(function () {
          if (!advanced && !video.played.length) nextOnce()
        }, 4000)
      }
    }"""
assert old_fg in s, "kag.tag_ext.js fgmode block not found"
s = s.replace(old_fg, new_fg)
old_bg = """      video.addEventListener('ended', function (e) {
        if (null == that.kag.stat.video_stack) {"""
new_bg = """      video.addEventListener('error', function () {
        console.error('bgmovie error: ' + url + ' code=' + (video.error ? video.error.code : '?'))
        that.kag.tmp.video_playing = !1
        $('.tyrano_base').find(`#${videoId}`).remove()
        if (1 == that.kag.stat.is_wait_bgmovie) {
          that.kag.ftag.nextOrder()
          that.kag.stat.is_wait_bgmovie = !1
        }
      })
      video.addEventListener('ended', function (e) {
        if (null == that.kag.stat.video_stack) {"""
assert old_bg in s, "kag.tag_ext.js bgmode block not found"
s = s.replace(old_bg, new_bg, 1)
open(p, "w", encoding="utf-8").write(s)
print("  已应用")
PYEOF

# ---------- 5. data/others/plugin/movie_with_bg/movie_with_bg.js ----------
echo "==> [5/9] movie_with_bg.js"
python3 - "$GAME/data/others/plugin/movie_with_bg/movie_with_bg.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "nextOnce" in s:
    print("  已打过补丁,跳过"); sys.exit(0)
old = """    } else {
      video.style.zIndex = 199999
      video.addEventListener('ended', function (e) {
        $('.tyrano_base').find(`#${videoId}`).remove()
        if ('false' == pm.bgmode && 'false' == pm.skip) {
          $('.layer_event_click').css('display', '')
        }
        that.kag.ftag.nextOrder()
      })
      'true' == pm.skip &&
        $(video).on('click touchstart', function (e) {
          $(video).off('click touchstart')
          $('.tyrano_base').find(`#${videoId}`).remove()
          that.kag.ftag.nextOrder()
        })
    }"""
new = """    } else {
      video.style.zIndex = 199999
      var advanced = false
      function nextOnce() {
        if (advanced) return
        advanced = true
        $('.tyrano_base').find(`#${videoId}`).remove()
        if ('false' == pm.bgmode && 'false' == pm.skip) {
          $('.layer_event_click').css('display', '')
        }
        that.kag.ftag.nextOrder()
      }
      video.addEventListener('ended', nextOnce)
      video.addEventListener('error', function () {
        console.error('movie error: ' + url + ' code=' + (video.error ? video.error.code : '?'))
        nextOnce()
      })
      'true' == pm.skip &&
        $(video).on('click touchstart', function (e) {
          $(video).off('click touchstart')
          nextOnce()
        })
      if ('true' == pm.skip) {
        setTimeout(function () {
          if (!advanced && !video.played.length) nextOnce()
        }, 4000)
      }
    }"""
assert old in s, "movie_with_bg.js fgmode block not found"
s = s.replace(old, new)
open(p, "w", encoding="utf-8").write(s)
print("  已应用")
PYEOF

# ---------- 6. tyrano/plugins/kag/kag.tag.js (layermode_movie) ----------
echo "==> [6/9] kag.tag.js layermode_movie"
python3 - "$GAME/tyrano/plugins/kag/kag.tag.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "showBlendVideo" in s:
    print("  已打过补丁,跳过"); sys.exit(0)
old = """    j_video.attr('data-video-pm', JSON.stringify(pm))
    j_video.hide()
    video.load()
    video.play()
    blend_layer = j_video
    '' != pm.name && blend_layer.addClass('layer_blend_' + pm.name)
    '' != pm.opacity && blend_layer.css('opacity', $.convertOpacity(pm.opacity))
    blend_layer.css('mix-blend-mode', pm.mode)
    this.kag.layer.getLayer('fix').append(blend_layer)
    blend_layer.stop(!0, !0).fadeIn(parseInt(pm.time), function () {
      'true' == pm.wait &&
        'true' == pm.loop &&
        'true' != pm.stop &&
        that.kag.ftag.nextOrder()
    })"""
new = """    j_video.attr('data-video-pm', JSON.stringify(pm))
    j_video.hide()
    blend_layer = j_video
    '' != pm.name && blend_layer.addClass('layer_blend_' + pm.name)
    '' != pm.opacity && blend_layer.css('opacity', $.convertOpacity(pm.opacity))
    blend_layer.css('mix-blend-mode', pm.mode)
    this.kag.layer.getLayer('fix').append(blend_layer)
    var shown = false
    function showBlendVideo() {
      if (shown) return
      shown = true
      blend_layer.stop(!0, !0).fadeIn(parseInt(pm.time), function () {
        'true' == pm.wait &&
          'true' == pm.loop &&
          'true' != pm.stop &&
          that.kag.ftag.nextOrder()
      })
    }
    video.addEventListener('canplay', showBlendVideo)
    video.addEventListener('playing', showBlendVideo)
    video.addEventListener('error', function () {
      console.error('layermode_movie error: ' + url + ' code=' + (video.error ? video.error.code : '?'))
      j_video.remove()
      if ('true' == pm.wait && 'true' != pm.stop) that.kag.ftag.nextOrder()
    })
    setTimeout(function () {
      if (!shown) showBlendVideo()
    }, 5000)
    video.load()
    video.play()"""
assert old in s, "layermode_movie block not found"
s = s.replace(old, new)
open(p, "w", encoding="utf-8").write(s)
print("  已应用")
PYEOF

# ---------- 7. title_loop 插件 ----------
echo "==> [7/9] title_loop/main.js + bg_loop.js"
python3 - "$GAME/data/others/plugin/title_loop/main.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "style.display = 'none'" in s:
    print("  main.js 已打过补丁,跳过"); sys.exit(0)
old = """    video.src = URL.createObjectURL(mediaSource)
    video.playsInline = '1'

    this.kag.layer.getLayer('fix').append(video)"""
new = """    video.src = URL.createObjectURL(mediaSource)
    video.playsInline = '1'
    video.style.display = 'none'
    video.addEventListener('canplay', function () { video.style.display = '' })
    video.addEventListener('playing', function () { video.style.display = '' })
    video.addEventListener('error', function () {
      console.error('title_loop video error code=' + (video.error ? video.error.code : '?'))
    })

    this.kag.layer.getLayer('fix').append(video)"""
assert old in s, "title_loop main.js block not found"
s = s.replace(old, new)
open(p, "w", encoding="utf-8").write(s)
print("  main.js 已应用")
PYEOF
python3 - "$GAME/data/others/plugin/title_loop/bg_loop.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "style.display = 'none'" in s:
    print("  bg_loop.js 已打过补丁,跳过"); sys.exit(0)
old = """    video.src = URL.createObjectURL(mediaSource)
    video.playsInline = '1'

    this.kag.layer.getLayer('base').append(video)"""
new = """    video.src = URL.createObjectURL(mediaSource)
    video.playsInline = '1'
    video.style.display = 'none'
    video.addEventListener('canplay', function () { video.style.display = '' })
    video.addEventListener('playing', function () { video.style.display = '' })
    video.addEventListener('error', function () {
      console.error('bg_loop video error code=' + (video.error ? video.error.code : '?'))
    })

    this.kag.layer.getLayer('base').append(video)"""
assert old in s, "bg_loop.js block not found"
s = s.replace(old, new)
open(p, "w", encoding="utf-8").write(s)
print("  bg_loop.js 已应用")
PYEOF

# ---------- 8. tyrano/plugins/kag/kag.menu.js (隐藏翻页箭头) ----------
echo "==> [8/9] kag.menu.js 箭头隐藏"
python3 - "$GAME/tyrano/plugins/kag/kag.menu.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if s.count("android' != $.userenv()") >= 3:
    print("  已打过补丁,跳过"); sys.exit(0)
comment = "// 安卓上隐藏存档/读取列表的上下翻页箭头（与 PC 版一致），列表本身支持触摸滚动\n"
patches = [
    ("j_save", "      j_save.find('.button_smart').hide()\n      if ('pc' != $.userenv()) {\n        j_save.find('.button_smart').show()", 6),
    ("j_save", "        j_save.find('.button_smart').hide()\n        if ('pc' != $.userenv()) {\n          j_save.find('.button_smart').show()", 8),
    ("layer_menu", "      layer_menu.find('.button_smart').hide()\n      if ('pc' != $.userenv()) {\n        layer_menu.find('.button_smart').show()", 6),
]
n = 0
for sel, old, ind in patches:
    if old not in s:
        continue
    new = (" " * ind) + sel + ".find('.button_smart').hide()\n" + (" " * ind) + comment + (" " * ind) + "if ('pc' != $.userenv() && 'android' != $.userenv()) {\n" + (" " * (ind + 2)) + sel + ".find('.button_smart').show()"
    s = s.replace(old, new)
    n += 1
assert n == 3, f"kag.menu.js 应匹配 3 处, 实际 {n}"
open(p, "w", encoding="utf-8").write(s)
print("  已应用 3 处")
PYEOF

# ---------- 9. tyrano/plugins/kag/kag.key_mouse.js (点击防抖) ----------
echo "==> [9/9] kag.key_mouse.js 点击防抖"
python3 - "$GAME/tyrano/plugins/kag/kag.key_mouse.js" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "lastClickAt" in s:
    print("  已打过补丁,跳过"); sys.exit(0)
old_init = """    var layer_obj_click = $('.layer_event_click')
    if ('pc' != $.userenv()) {"""
new_init = """    var layer_obj_click = $('.layer_event_click')
    that.lastClickAt = 0
    if ('pc' != $.userenv()) {"""
assert old_init in s, "key_mouse.js init anchor not found"
s = s.replace(old_init, new_init)
old_click = """    layer_obj_click.click(function (e) {
      if (0 == that.kag.tmp.ready_audio && $.isNeedClickAudio()) {"""
new_click = """    layer_obj_click.click(function (e) {
      var _now = Date.now()
      if (that.lastClickAt && _now - that.lastClickAt < 300) return !1
      that.lastClickAt = _now
      if (0 == that.kag.tmp.ready_audio && $.isNeedClickAudio()) {"""
assert old_click in s, "key_mouse.js click anchor not found"
s = s.replace(old_click, new_click)
open(p, "w", encoding="utf-8").write(s)
print("  已应用")
PYEOF

echo "==> 全部补丁应用完成"
echo "==> 语法检查:"
for f in tyrano_player.js tyrano/libs/apng.js tyrano/plugins/kag/kag.tag_ext.js tyrano/plugins/kag/kag.tag.js tyrano/plugins/kag/kag.menu.js tyrano/plugins/kag/kag.key_mouse.js data/others/plugin/movie_with_bg/movie_with_bg.js data/others/plugin/title_loop/main.js data/others/plugin/title_loop/bg_loop.js; do
  if [ -f "$GAME/$f" ]; then node --check "$GAME/$f" && echo "  OK: $f"; fi
done
echo "==> 完成"
