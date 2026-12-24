import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'domain/recurrence.dart';
import 'ui_theme.dart';

const _calendarWeekdays = ['一', '二', '三', '四', '五', '六', '日'];
const _fullWeekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];

DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _formatFullDate(DateTime d) =>
    '${d.year}年${d.month}月${d.day}日 ${_fullWeekdays[d.weekday - 1]}';

String _formatCompactDate(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

/// 统一的底部日期 / 日期时间选择器，内置「今日」快速选择、年月滚轮跳月与原地时间滚轮。
Future<DateTime?> showAppDatePicker(
  BuildContext context, {
  required DateTime initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
  bool includeTime = false,
  String? title,
}) {
  final minDay = _dateOnly(firstDate ?? DateTime(1970, 1, 1));
  final maxDay = _dateOnly(lastDate ?? DateTime(2100, 12, 31));
  var selected = initialDate;
  if (_dateOnly(selected).isBefore(minDay)) {
    selected = DateTime(
      minDay.year,
      minDay.month,
      minDay.day,
      initialDate.hour,
      initialDate.minute,
    );
  } else if (_dateOnly(selected).isAfter(maxDay)) {
    selected = DateTime(
      maxDay.year,
      maxDay.month,
      maxDay.day,
      initialDate.hour,
      initialDate.minute,
    );
  }
  var displayMonth = DateTime(selected.year, selected.month);
  var editingTime = false;
  final hourController = FixedExtentScrollController(
    initialItem: selected.hour,
  );
  final minuteController = FixedExtentScrollController(
    initialItem: selected.minute,
  );

  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, setModalState) {
        final now = DateTime.now();
        final today = _dateOnly(now);
        final canPickToday = !today.isBefore(minDay) && !today.isAfter(maxDay);
        final isTodaySelected = _isSameDay(selected, today);

        void selectToday() {
          if (!canPickToday) return;
          HapticFeedback.selectionClick();
          setModalState(() {
            selected = DateTime(
              today.year,
              today.month,
              today.day,
              includeTime ? now.hour : selected.hour,
              includeTime ? now.minute : selected.minute,
            );
            displayMonth = DateTime(today.year, today.month);
            if (editingTime) {
              hourController.jumpToItem(selected.hour);
              minuteController.jumpToItem(selected.minute);
            }
          });
        }

        Future<void> pickMonthQuick() async {
          final picked = await showMonthWheelPicker(context, displayMonth);
          if (picked == null) return;
          setModalState(() => displayMonth = picked);
        }

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SheetHeader(
                  title: title ?? (includeTime ? '选择日期与时间' : '选择日期'),
                  onCancel: () => Navigator.pop(context),
                  onConfirm: () => Navigator.pop(context, selected),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _formatFullDate(selected),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                            fontFeatures: tabularNumbers,
                          ),
                        ),
                      ),
                      if (canPickToday)
                        _QuickChip(
                          label: '今日',
                          active: isTodaySelected,
                          onTap: selectToday,
                        ),
                    ],
                  ),
                ),
                _MonthNavBar(
                  month: displayMonth,
                  onPrev: () => setModalState(
                    () => displayMonth = DateTime(
                      displayMonth.year,
                      displayMonth.month - 1,
                    ),
                  ),
                  onNext: () => setModalState(
                    () => displayMonth = DateTime(
                      displayMonth.year,
                      displayMonth.month + 1,
                    ),
                  ),
                  onTapTitle: pickMonthQuick,
                ),
                _CalendarGrid(
                  month: displayMonth,
                  minDay: minDay,
                  maxDay: maxDay,
                  today: today,
                  selectedStart: _dateOnly(selected),
                  selectedEnd: _dateOnly(selected),
                  onSelectDay: (day) {
                    HapticFeedback.selectionClick();
                    setModalState(() {
                      selected = DateTime(
                        day.year,
                        day.month,
                        day.day,
                        selected.hour,
                        selected.minute,
                      );
                    });
                  },
                ),
                if (includeTime) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Divider(height: 1),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.schedule_outlined,
                          size: 18,
                          color: AppColors.inkSecondary,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          '时间',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        const Spacer(),
                        InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setModalState(() => editingTime = !editingTime);
                            if (editingTime) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (hourController.hasClients) {
                                  hourController.jumpToItem(selected.hour);
                                }
                                if (minuteController.hasClients) {
                                  minuteController.jumpToItem(selected.minute);
                                }
                              });
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: editingTime
                                  ? AppColors.ink
                                  : AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: tabularNumbers,
                                    color: editingTime
                                        ? Colors.white
                                        : AppColors.ink,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  editingTime
                                      ? Icons.keyboard_arrow_up_rounded
                                      : Icons.keyboard_arrow_down_rounded,
                                  size: 18,
                                  color: editingTime
                                      ? Colors.white
                                      : AppColors.inkSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (editingTime)
                    SizedBox(
                      height: 148,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          IgnorePointer(
                            child: Container(
                              height: 38,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 36,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceMuted,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 88,
                                child: ListWheelScrollView.useDelegate(
                                  controller: hourController,
                                  itemExtent: 38,
                                  diameterRatio: 1.4,
                                  perspective: 0.002,
                                  overAndUnderCenterOpacity: 0.45,
                                  physics: const FixedExtentScrollPhysics(),
                                  onSelectedItemChanged: (h) {
                                    HapticFeedback.selectionClick();
                                    setModalState(() {
                                      selected = DateTime(
                                        selected.year,
                                        selected.month,
                                        selected.day,
                                        h,
                                        selected.minute,
                                      );
                                    });
                                  },
                                  childDelegate: ListWheelChildBuilderDelegate(
                                    childCount: 24,
                                    builder: (_, h) => Center(
                                      child: Text(
                                        '${h.toString().padLeft(2, '0')} 时',
                                        style: TextStyle(
                                          fontSize: h == selected.hour
                                              ? 17
                                              : 15,
                                          fontWeight: h == selected.hour
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: h == selected.hour
                                              ? AppColors.ink
                                              : AppColors.inkSecondary,
                                          fontFeatures: tabularNumbers,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const Text(
                                ':',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
                              ),
                              SizedBox(
                                width: 88,
                                child: ListWheelScrollView.useDelegate(
                                  controller: minuteController,
                                  itemExtent: 38,
                                  diameterRatio: 1.4,
                                  perspective: 0.002,
                                  overAndUnderCenterOpacity: 0.45,
                                  physics: const FixedExtentScrollPhysics(),
                                  onSelectedItemChanged: (m) {
                                    HapticFeedback.selectionClick();
                                    setModalState(() {
                                      selected = DateTime(
                                        selected.year,
                                        selected.month,
                                        selected.day,
                                        selected.hour,
                                        m,
                                      );
                                    });
                                  },
                                  childDelegate: ListWheelChildBuilderDelegate(
                                    childCount: 60,
                                    builder: (_, m) => Center(
                                      child: Text(
                                        '${m.toString().padLeft(2, '0')} 分',
                                        style: TextStyle(
                                          fontSize: m == selected.minute
                                              ? 17
                                              : 15,
                                          fontWeight: m == selected.minute
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: m == selected.minute
                                              ? AppColors.ink
                                              : AppColors.inkSecondary,
                                          fontFeatures: tabularNumbers,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 10),
              ],
            ),
          ),
        );
      },
    ),
  ).whenComplete(() {
    hourController.dispose();
    minuteController.dispose();
  });
}

/// 统一的底部日期范围选择器，提供「今日 / 近7天 / 本月 / 上月 / 本年」快捷区间与日历点选。
Future<DateTimeRange?> showAppDateRangePicker(
  BuildContext context, {
  DateTimeRange? initialRange,
  DateTime? firstDate,
  DateTime? lastDate,
  String title = '选择日期范围',
}) {
  final minDay = _dateOnly(firstDate ?? DateTime(1970, 1, 1));
  final maxDay = _dateOnly(lastDate ?? DateTime(2100, 12, 31));
  final now = DateTime.now();
  final today = _dateOnly(now);
  var start = _dateOnly(initialRange?.start ?? DateTime(today.year, today.month));
  DateTime? end = _dateOnly(initialRange?.end ?? today);
  var displayMonth = DateTime(end.year, end.month);

  return showModalBottomSheet<DateTimeRange>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, setModalState) {
        final effectiveEnd = end ?? start;
        final dayCount = effectiveEnd.difference(start).inDays + 1;

        void applyPreset(DateTime s, DateTime e) {
          HapticFeedback.selectionClick();
          setModalState(() {
            start = _dateOnly(s);
            end = _dateOnly(e);
            displayMonth = DateTime(e.year, e.month);
          });
        }

        final presets = <(String, DateTime, DateTime)>[
          ('今日', today, today),
          ('近7天', today.subtract(const Duration(days: 6)), today),
          ('本月', DateTime(today.year, today.month, 1), today),
          (
            '上月',
            DateTime(today.year, today.month - 1, 1),
            DateTime(today.year, today.month, 0),
          ),
          ('本年', DateTime(today.year, 1, 1), today),
        ];

        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SheetHeader(
                  title: title,
                  onCancel: () => Navigator.pop(context),
                  onConfirm: () => Navigator.pop(
                    context,
                    DateTimeRange(start: start, end: effectiveEnd),
                  ),
                ),
                const Divider(height: 1),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                    children: [
                      for (final (label, s, e) in presets)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _QuickChip(
                            label: label,
                            active:
                                end != null &&
                                _isSameDay(start, s) &&
                                _isSameDay(end!, e),
                            onTap: () => applyPreset(s, e),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          end == null
                              ? '${_formatCompactDate(start)} — 请选择结束日期'
                              : '${_formatCompactDate(start)} 至 ${_formatCompactDate(effectiveEnd)}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                            fontFeatures: tabularNumbers,
                          ),
                        ),
                      ),
                      if (end != null)
                        Text(
                          '共 $dayCount 天',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.inkSecondary,
                            fontFeatures: tabularNumbers,
                          ),
                        ),
                    ],
                  ),
                ),
                _MonthNavBar(
                  month: displayMonth,
                  onPrev: () => setModalState(
                    () => displayMonth = DateTime(
                      displayMonth.year,
                      displayMonth.month - 1,
                    ),
                  ),
                  onNext: () => setModalState(
                    () => displayMonth = DateTime(
                      displayMonth.year,
                      displayMonth.month + 1,
                    ),
                  ),
                  onTapTitle: () async {
                    final picked = await showMonthWheelPicker(
                      context,
                      displayMonth,
                    );
                    if (picked != null) {
                      setModalState(() => displayMonth = picked);
                    }
                  },
                ),
                _CalendarGrid(
                  month: displayMonth,
                  minDay: minDay,
                  maxDay: maxDay,
                  today: today,
                  selectedStart: start,
                  selectedEnd: end,
                  onSelectDay: (day) {
                    HapticFeedback.selectionClick();
                    setModalState(() {
                      if (end != null || day.isBefore(start)) {
                        start = day;
                        end = null;
                      } else {
                        end = day;
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// 底部「每月几号（1~31日）」网格选择器，带「今日」快捷选择及大小月跳过提示。
Future<int?> showDayOfMonthPicker(
  BuildContext context, {
  required int initialDay,
}) {
  var selected = initialDay.clamp(1, 31);
  final todayDay = DateTime.now().day;

  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, setModalState) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _SheetHeader(
              title: '选择每月记账日',
              onCancel: () => Navigator.pop(context),
              onConfirm: () => Navigator.pop(context, selected),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: [
                  Text(
                    '每月 $selected 日',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                      fontFeatures: tabularNumbers,
                    ),
                  ),
                  const Spacer(),
                  _QuickChip(
                    label: '今日（$todayDay日）',
                    active: selected == todayDay,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setModalState(() => selected = todayDay);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 31,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                  childAspectRatio: 1.15,
                ),
                itemBuilder: (_, index) {
                  final day = index + 1;
                  final active = day == selected;
                  final isToday = day == todayDay;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setModalState(() => selected = day);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active
                            ? AppColors.ink
                            : isToday
                            ? AppColors.surfaceMuted
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: !active && isToday
                            ? Border.all(color: AppColors.border)
                            : null,
                      ),
                      child: Text(
                        '$day',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: active || isToday
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: active ? Colors.white : AppColors.ink,
                          fontFeatures: tabularNumbers,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (selected >= 29)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 15,
                      color: AppColors.inkSecondary,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '遇无此日期的月份（如小月或 2 月），当月将自动跳过不记账',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              const SizedBox(height: 10),
          ],
        ),
      ),
    ),
  );
}

/// 底部「每年具体月/日」双滚轮选择器，支持 2 月 29 日及「今日」快速选择。
Future<(int month, int day)?> showMonthDayPicker(
  BuildContext context, {
  required int initialMonth,
  required int initialDay,
}) {
  var selectedMonth = initialMonth.clamp(1, 12);
  int maxDayFor(int m) => m == 2 ? 29 : daysInMonth(2024, m);
  var selectedDay = initialDay.clamp(1, maxDayFor(selectedMonth));
  final monthController = FixedExtentScrollController(
    initialItem: selectedMonth - 1,
  );
  final dayController = FixedExtentScrollController(
    initialItem: selectedDay - 1,
  );
  final now = DateTime.now();

  return showModalBottomSheet<(int, int)>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => StatefulBuilder(
      builder: (context, setModalState) {
        final maxDay = maxDayFor(selectedMonth);
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetHeader(
                title: '选择每年记账日',
                onCancel: () => Navigator.pop(context),
                onConfirm: () =>
                    Navigator.pop(context, (selectedMonth, selectedDay)),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(
                  children: [
                    Text(
                      '每年 $selectedMonth 月 $selectedDay 日',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                        fontFeatures: tabularNumbers,
                      ),
                    ),
                    const Spacer(),
                    _QuickChip(
                      label: '今日（${now.month}月${now.day}日）',
                      active:
                          selectedMonth == now.month && selectedDay == now.day,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        monthController.animateToItem(
                          now.month - 1,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                        );
                        dayController.animateToItem(
                          now.day - 1,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                        );
                        setModalState(() {
                          selectedMonth = now.month;
                          selectedDay = now.day;
                        });
                      },
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 200,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    IgnorePointer(
                      child: Container(
                        height: 42,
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
                            controller: monthController,
                            itemExtent: 42,
                            diameterRatio: 1.4,
                            perspective: 0.002,
                            overAndUnderCenterOpacity: 0.45,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (index) {
                              HapticFeedback.selectionClick();
                              final m = index + 1;
                              final limit = maxDayFor(m);
                              setModalState(() {
                                selectedMonth = m;
                                if (selectedDay > limit) {
                                  selectedDay = limit;
                                  dayController.jumpToItem(limit - 1);
                                }
                              });
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 12,
                              builder: (_, index) {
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
                        Expanded(
                          child: ListWheelScrollView.useDelegate(
                            controller: dayController,
                            itemExtent: 42,
                            diameterRatio: 1.4,
                            perspective: 0.002,
                            overAndUnderCenterOpacity: 0.45,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (index) {
                              HapticFeedback.selectionClick();
                              setModalState(() => selectedDay = index + 1);
                            },
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: maxDay,
                              builder: (_, index) {
                                final d = index + 1;
                                final active = d == selectedDay;
                                return Center(
                                  child: Text(
                                    '${d.toString().padLeft(2, '0')}日',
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
              if (selectedMonth == 2 && selectedDay == 29)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    '非闰年无 2 月 29 日，将自动跳过不记账',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.inkSecondary,
                    ),
                  ),
                )
              else
                const SizedBox(height: 10),
            ],
          ),
        );
      },
    ),
  ).whenComplete(() {
    monthController.dispose();
    dayController.dispose();
  });
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({
    required this.title,
    required this.onCancel,
    required this.onConfirm,
  });

  final String title;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          TextButton(
            onPressed: onCancel,
            child: const Text(
              '取消',
              style: TextStyle(fontSize: 15, color: AppColors.inkSecondary),
            ),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          TextButton(
            onPressed: onConfirm,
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
  );
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: active ? AppColors.ink : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: active ? Colors.white : AppColors.ink,
        ),
      ),
    ),
  );
}

class _MonthNavBar extends StatelessWidget {
  const _MonthNavBar({
    required this.month,
    required this.onPrev,
    required this.onNext,
    required this.onTapTitle,
  });

  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onTapTitle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
    child: Row(
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: onPrev,
          icon: const Icon(Icons.chevron_left, size: 22),
        ),
        const Spacer(),
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTapTitle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${month.year}年${month.month}月',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                    fontFeatures: tabularNumbers,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: AppColors.inkSecondary,
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: onNext,
          icon: const Icon(Icons.chevron_right, size: 22),
        ),
      ],
    ),
  );
}

class _CalendarGrid extends StatelessWidget {
  const _CalendarGrid({
    required this.month,
    required this.minDay,
    required this.maxDay,
    required this.today,
    required this.selectedStart,
    required this.selectedEnd,
    required this.onSelectDay,
  });

  final DateTime month;
  final DateTime minDay;
  final DateTime maxDay;
  final DateTime today;
  final DateTime selectedStart;
  final DateTime? selectedEnd;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(month.year, month.month, 1);
    final leadingBlanks = firstOfMonth.weekday - 1;
    final totalDays = daysInMonth(month.year, month.month);
    final cellCount = leadingBlanks + totalDays;
    final rangeEnd = selectedEnd ?? selectedStart;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
      child: Column(
        children: [
          Row(
            children: [
              for (final w in _calendarWeekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.inkTertiary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 0,
              childAspectRatio: 1.15,
            ),
            itemBuilder: (_, index) {
              if (index < leadingBlanks) return const SizedBox.shrink();
              final dayNum = index - leadingBlanks + 1;
              final day = DateTime(month.year, month.month, dayNum);
              final disabled = day.isBefore(minDay) || day.isAfter(maxDay);
              final isStart = _isSameDay(day, selectedStart);
              final isEnd = selectedEnd != null && _isSameDay(day, rangeEnd);
              final isEndpoint = isStart || isEnd;
              final inRange =
                  selectedEnd != null &&
                  day.isAfter(selectedStart) &&
                  day.isBefore(rangeEnd);
              final isToday = _isSameDay(day, today);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: disabled ? null : () => onSelectDay(day),
                child: Container(
                  decoration: BoxDecoration(
                    color: inRange ? AppColors.surfaceMuted : null,
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isEndpoint
                          ? AppColors.ink
                          : isToday
                          ? AppColors.surfaceMuted
                          : null,
                      shape: BoxShape.circle,
                      border: !isEndpoint && isToday
                          ? Border.all(color: AppColors.inkSecondary, width: 1)
                          : null,
                    ),
                    child: Text(
                      '$dayNum',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: isEndpoint || isToday
                            ? FontWeight.w600
                            : FontWeight.w400,
                        fontFeatures: tabularNumbers,
                        color: disabled
                            ? AppColors.inkTertiary.withValues(alpha: 0.45)
                            : isEndpoint
                            ? Colors.white
                            : AppColors.ink,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
