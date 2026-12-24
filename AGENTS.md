# my记账 项目协作规则

## 版本号规范（`pubspec.yaml` 中的 `version: x.y.z+build`）

- **每次改动代码并构建 APK 时**：将修订号 `z` 加 1（`x.y.z` → `x.y.(z+1)`），同时 `build` 号加 1。
- **当用户要求导出 APK 到桌面时**：将次版本号 `y` 加 1 且修订号归零（`x.y.z` → `x.(y+1).0`），同时 `build` 号加 1，重新构建后再导出到桌面。
- **当用户明确要求变更主版本时**：按用户指示修改 `x`（通常重置 `y=0, z=0`），`build` 号递增。

## 本地构建与模拟器约定

- Flutter SDK、JDK、Android SDK、Gradle 缓存与调试签名均位于项目 `.tooling/` 目录内。
- 构建 Android Release APK 时务必设置 `ANDROID_USER_HOME="$PWD/.tooling/android-user"`，确保与模拟器/真机既有调试签名一致。
- 命令行验证：`./.tooling/flutter/bin/flutter analyze --no-pub && ./.tooling/flutter/bin/flutter test --no-pub`。
