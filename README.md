# my记账 (myLedger)

离线的单账本日常收支记录应用，使用 Flutter + 本地 SQLite 构建，面向 Android 日常使用（支持 macOS 调试），现已完成一阶段开发（`v1.1.1`）。

## 核心功能

- **账单与明细**：按月统计支出、收入与结余；支持年月双滚轮快速切换与「回本月」；按日分组卡片展示，轻点查看详情与来源（`手动` / `自动` / `于YYYY/MM/DD修改`），支持左滑快捷编辑或删除（含 4 秒撤销）。
- **快捷记账与编辑**：五列自定义分类网格，支持加减表达式实时预览、防误输计算器、按压动效与原生清脆按键音效/震动、支持「再记」连续记账。
- **独立自动记账**：长按首页 `+` 或在「我的 → 自动记账管理」中新建与编辑周期规则；支持按天、按周、按月（指定 1~31 日且短月自动跳过 / 每月第一天 / 每月最后一天）、按年指定具体日期，以及新建时「立即记一笔」开关；已生成的流水可独立编辑并与规则解耦。
- **统一日期选择器**：全局统一的底部日历、日期时间及日期范围选择器，内置「今日」快捷选择与年月滚轮快跳。
- **图表与搜索**：按周、月、年或自定义范围统计收支与日均支出，支持折线图点击/滑动查值、分类占比环形图与分类明细钻取；支持按备注、分类、日期和金额范围组合筛选。
- **分类与备份**：内置离线中文检索图标库、Emoji 与自由取色，支持拖动排序与隐藏保护历史引用；支持全量或区间 ZIP 导出（保存到本地 / 系统分享）、按 ID 合并导入及全量覆盖恢复。

## 目录结构

```text
lib/                    Flutter 应用源码（界面、数据层、领域逻辑）
test/                   单元测试与组件测试
android/                Android 工程与原生按键反馈通道
macos/                  macOS 调试工程
assets/                 应用图标源文件（1024×1024）
scripts/                本地 Android 模拟器启动脚本
docs/archive/phase1/    一阶段归档过程性文档（design.md、plan.md）
AGENTS.md               项目协作与版本号递增规范
```

## 本地开发与验证

项目开发时使用 `.tooling/` 内的本地 Flutter SDK、JDK 与 Android SDK（不纳入版本控制）。在根目录执行：

```sh
./.tooling/flutter/bin/flutter analyze --no-pub
./.tooling/flutter/bin/flutter test --no-pub
```

使用项目内 Android 模拟器运行：

```sh
./scripts/run-android-emulator.sh
```

更多版本递增规则与构建约定见 [AGENTS.md](AGENTS.md)；一阶段设计与实施记录已归档至 [docs/archive/phase1/design.md](docs/archive/phase1/design.md) 与 [docs/archive/phase1/plan.md](docs/archive/phase1/plan.md)。

## 数据说明

- 所有账本数据保存在设备本地 SQLite，完全离线运行，金额以 64 位整数分存储。
- 导出的 ZIP 备份未加密，分享前请自行确认接收方。
