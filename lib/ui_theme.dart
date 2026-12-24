import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 应用统一的浅色视觉配色与数值排版常量。
abstract final class AppColors {
  static const bg = Color(0xFFF5F6F8);
  static const surface = Colors.white;
  static const surfaceMuted = Color(0xFFF2F4F7);
  static const border = Color(0xFFEAECF0);
  static const ink = Color(0xFF181A1F);
  static const inkSecondary = Color(0xFF6B7280);
  static const inkTertiary = Color(0xFF9CA3AF);
  static const expense = Color(0xFFE5484D);
  static const expenseSoft = Color(0xFFFEECEC);
  static const expenseDisabled = Color(0xFFF3B3B5);
  static const income = Color(0xFF1F9D66);
  static const incomeSoft = Color(0xFFE8F7F0);
  static const incomeDisabled = Color(0xFFA7DEC5);
  static const warning = Color(0xFFD97706);
  static const warningSoft = Color(0xFFFEF3C7);
}

/// 等宽数字特性，避免金额跳动并保持纵向对齐。
const tabularNumbers = <FontFeature>[FontFeature.tabularFigures()];

const _weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

/// 将流水日期格式化为更易读的分组标题，如「12月23日 周三 · 今天」。
String formatGroupDate(DateTime date, [DateTime? now]) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final target = DateTime(date.year, date.month, date.day);
  final diff = today.difference(target).inDays;
  final datePart = date.year == current.year
      ? '${date.month}月${date.day}日'
      : '${date.year}年${date.month}月${date.day}日';
  final weekday = _weekdays[date.weekday - 1];
  final tag = switch (diff) {
    0 => ' · 今天',
    1 => ' · 昨天',
    _ => '',
  };
  return '$datePart $weekday$tag';
}

/// 将记账日期时间格式化为简洁自然的标签，如「今天 11:24」。
String formatEntryDateTime(DateTime date, [DateTime? now]) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final target = DateTime(date.year, date.month, date.day);
  final diff = today.difference(target).inDays;
  final hm =
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  if (diff == 0) return '今天 $hm';
  if (diff == 1) return '昨天 $hm';
  if (date.year == current.year) {
    return '${date.month}月${date.day}日 $hm';
  }
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} $hm';
}

/// 统一的白色圆角分组卡片容器。
class AppSectionCard extends StatelessWidget {
  const AppSectionCard({
    super.key,
    required this.child,
    this.margin = const EdgeInsets.symmetric(horizontal: 14),
    this.padding,
    this.radius = 14,
  });

  final Widget child;
  final EdgeInsetsGeometry margin;
  final EdgeInsetsGeometry? padding;
  final double radius;

  @override
  Widget build(BuildContext context) => Padding(
    padding: margin,
    child: Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: const BorderSide(color: AppColors.border, width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    ),
  );
}

/// 轻量的胶囊分段切换控件，用于收支切换和统计周期切换。
class AppSegmentedPill<T> extends StatelessWidget {
  const AppSegmentedPill({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelected,
    this.padding = const EdgeInsets.all(3),
    this.itemPadding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.expand = false,
  });

  final List<(T, String)> items;
  final T selected;
  final ValueChanged<T> onSelected;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry itemPadding;
  final bool expand;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (final (value, label) in items)
          if (expand)
            Expanded(child: _buildItem(value, label))
          else
            _buildItem(value, label),
      ],
    ),
  );

  Widget _buildItem(T value, String label) {
    final active = value == selected;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onSelected(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        padding: itemPadding,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: active
              ? const [
                  BoxShadow(
                    color: Color(0x12000000),
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.fade,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? AppColors.ink : AppColors.inkSecondary,
          ),
        ),
      ),
    );
  }
}

/// 从右侧平滑滑入的页面路由，符合设计文档交互约定。
Route<T> slidePageRoute<T>(Widget page) => PageRouteBuilder<T>(
  pageBuilder: (context, animation, secondaryAnimation) => page,
  transitionDuration: const Duration(milliseconds: 230),
  reverseTransitionDuration: const Duration(milliseconds: 200),
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    final offset = Tween<Offset>(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic));
    return SlideTransition(position: offset, child: child);
  },
);

/// 金额键盘的清脆按键音效与线性马达震动反馈。
abstract final class KeypadFeedback {
  static const _channel = MethodChannel(
    'com.example.my_accounting/keypad_feedback',
  );

  /// 按键类型支持 `digit`（数字/运算符）、`delete`（退格/清空）、`confirm`（完成/再记）。
  static void tap({String kind = 'digit'}) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      _channel.invokeMethod<void>('tap', {'kind': kind}).catchError((_) {
        _fallback(kind);
      });
      return;
    }
    _fallback(kind);
  }

  static void _fallback(String kind) {
    if (kind == 'confirm') {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
    SystemSound.play(SystemSoundType.click);
  }
}

/// 底部双列年月滚轮快速选择器，参照录屏支持快速跳转任意年份与月份。
Future<DateTime?> showMonthWheelPicker(
  BuildContext context,
  DateTime initialMonth,
) {
  const minYear = 1970;
  const maxYear = 2100;
  var selectedYear = initialMonth.year.clamp(minYear, maxYear);
  var selectedMonth = initialMonth.month.clamp(1, 12);
  final yearController = FixedExtentScrollController(
    initialItem: selectedYear - minYear,
  );
  final monthController = FixedExtentScrollController(
    initialItem: selectedMonth - 1,
  );
  final now = DateTime.now();

  return showModalBottomSheet<DateTime>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, setModalState) {
        final isNow = selectedYear == now.year && selectedMonth == now.month;
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 48,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          '取消',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (!isNow)
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            final targetYear = now.year.clamp(minYear, maxYear);
                            yearController.animateToItem(
                              targetYear - minYear,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                            );
                            monthController.animateToItem(
                              now.month - 1,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                            );
                            setModalState(() {
                              selectedYear = targetYear;
                              selectedMonth = now.month;
                            });
                          },
                          child: const Text(
                            '回到本月',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.pop(
                          context,
                          DateTime(selectedYear, selectedMonth),
                        ),
                        child: const Text(
                          '确定',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              SizedBox(
                height: 220,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      child: Container(
                        height: 44,
                        decoration: const BoxDecoration(
                          border: Border.symmetric(
                            horizontal: BorderSide(
                              color: AppColors.border,
                              width: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: ListWheelScrollView.useDelegate(
                            controller: yearController,
                            itemExtent: 44,
                            diameterRatio: 1.4,
                            perspective: 0.002,
                            overAndUnderCenterOpacity: 0.48,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (index) {
                              HapticFeedback.selectionClick();
                              setModalState(
                                () => selectedYear = minYear + index,
                              );
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: maxYear - minYear + 1,
                              builder: (context, index) {
                                final year = minYear + index;
                                final active = year == selectedYear;
                                return Center(
                                  child: Text(
                                    '$year年',
                                    style: TextStyle(
                                      fontSize: active ? 19 : 16,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: active
                                          ? AppColors.ink
                                          : AppColors.inkSecondary,
                                      fontFeatures: tabularNumbers,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        Expanded(
                          child: ListWheelScrollView.useDelegate(
                            controller: monthController,
                            itemExtent: 44,
                            diameterRatio: 1.4,
                            perspective: 0.002,
                            overAndUnderCenterOpacity: 0.48,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (index) {
                              HapticFeedback.selectionClick();
                              setModalState(() => selectedMonth = index + 1);
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 12,
                              builder: (context, index) {
                                final m = index + 1;
                                final active = m == selectedMonth;
                                return Center(
                                  child: Text(
                                    '${m.toString().padLeft(2, '0')}月',
                                    style: TextStyle(
                                      fontSize: active ? 19 : 16,
                                      fontWeight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: active
                                          ? AppColors.ink
                                          : AppColors.inkSecondary,
                                      fontFeatures: tabularNumbers,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    ),
  ).whenComplete(() {
    yearController.dispose();
    monthController.dispose();
  });
}
