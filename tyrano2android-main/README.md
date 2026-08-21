# tyrano2android-main(修改后的模板)

本目录是 [tyrano2android](https://github.com/Yunbierdika/tyrano2android) 模板经修改后的安卓工程源码,
由上级目录的 `build_apk.sh` 调用构建。**请勿直接在此目录运行 gradlew**,请回到上级目录阅读 README 并按流程操作。

主要改动:
- `MainActivity.kt`: 外部数据目录加载 / SAF 文件夹导入(增量同步) / 资源 200 响应 / 硬件加速 / JS 错误日志
- `JavaScriptInterface.kt`、`SaveFileManager.kt`: 存档读写与删除
- `build.gradle.kts`: compileSdk/targetSdk 34、可配置签名、关闭资源收缩
- `gradle.properties`: aapt2 override 与资源优化开关由构建脚本维护
