#!/bin/bash
set -euo pipefail

# 使用项目内 SDK 和独立模拟器，保留模拟器中的账本数据。
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
export ANDROID_HOME="$project_dir/.tooling/android-sdk"
export ANDROID_USER_HOME="$project_dir/.tooling/android-user"
export ANDROID_AVD_HOME="$project_dir/.tooling/android-avd"
adb="$ANDROID_HOME/platform-tools/adb"
emulator="$ANDROID_HOME/emulator/emulator"
apk="$project_dir/build/app/outputs/flutter-apk/app-release.apk"
serial="emulator-5560"

if [ ! -x "$emulator" ] || [ ! -f "$apk" ] || [ ! -f "$ANDROID_AVD_HOME/my_accounting_test.ini" ]; then
  printf '%s\n' '缺少项目内模拟器或 APK，无法启动。' >&2
  exit 1
fi

if "$adb" -s "$serial" get-state >/dev/null 2>&1; then
  avd_name="$("$adb" -s "$serial" emu avd name | head -n 1 | tr -d '\r')"
  if [ "$avd_name" != 'my_accounting_test' ]; then
    printf '%s\n' '模拟器端口 5560 已被其他设备占用，请关闭该设备后重试。' >&2
    exit 1
  fi
else
  nohup "$emulator" -avd my_accounting_test -port 5560 -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect > "$project_dir/.tooling/downloads/emulator-visible.log" 2>&1 < /dev/null &
fi

printf '%s\n' '正在启动 Android 模拟器……'
"$adb" -s "$serial" wait-for-device
for ((attempt=0; attempt<180; attempt++)); do
  if [ "$("$adb" -s "$serial" shell getprop sys.boot_completed | tr -d '\r')" = '1' ]; then
    "$adb" -s "$serial" install -r "$apk"
    "$adb" -s "$serial" shell am start -n com.example.my_accounting/.MainActivity
    printf '%s\n' 'my记账已启动。关闭模拟器窗口即可退出。'
    "$adb" -s "$serial" wait-for-disconnect
    exit 0
  fi
  sleep 2
done
printf '%s\n' '模拟器启动超时，请检查 .tooling/downloads/emulator-visible.log。' >&2
exit 1
