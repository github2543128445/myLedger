# my记账 项目协作规则

## 版本号规范（`pubspec.yaml` 中的 `version: x.y.z+build`）

假设当前版本号为 `x.y.z`（每次版本变更时 `build` 号同步加 1）：

- **每次完成开发、有生成 APK 需求时**：版本号变为 `x.y.(z+1)`。
- **当用户主动要求导出 APK（如导出到桌面）时**：版本号变为 `x.(y+1).0`，重新构建后再导出。
- **当用户主动要求指定版本号时**：按语义化版本比较，若指定版本号逻辑上**大于**当前版本号，遵循用户指令修改；若**小于**当前版本号，拒绝修改并提醒用户。

## 本地构建与模拟器约定

- Flutter SDK、JDK、Android SDK、Gradle 缓存与调试签名均位于项目 `.tooling/` 目录内。
- 构建 Android Release APK 时务必设置 `ANDROID_USER_HOME="$PWD/.tooling/android-user"`，确保与模拟器/真机既有调试签名一致。
- 命令行验证：`./.tooling/flutter/bin/flutter analyze --no-pub && ./.tooling/flutter/bin/flutter test --no-pub`。
