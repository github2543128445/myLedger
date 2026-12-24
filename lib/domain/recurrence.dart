/// 自动记账周期单位。
enum RecurrenceUnit { day, week, month, year }

/// 按月记账时的日期匹配策略：
/// - [exact] 指定每月几号（1~31），当月无该日期则跳过不记账；
/// - [first] 每月第一天（1日）；
/// - [last] 每月最后一天（自动适配大小月与闰年）。
enum MonthDayMode { exact, first, last }

/// 返回某年某月的总天数。
int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// 计算第 [index] 个周期槽位对应的应记时间；若该槽位在日历上不存在（如 2 月 31 日、平年 2 月 29 日），返回 `null` 表示跳过。
DateTime? recurrenceSlotAt(
  DateTime anchor,
  RecurrenceUnit unit,
  int interval,
  int index, {
  MonthDayMode monthDayMode = MonthDayMode.exact,
  int? dayOfMonth,
  int? monthOfYear,
}) {
  if (interval <= 0 || index < 0) {
    throw ArgumentError('周期间隔必须大于零，期次不能为负数');
  }
  final amount = interval * index;
  final constructor = anchor.isUtc ? DateTime.utc : DateTime.new;
  switch (unit) {
    case RecurrenceUnit.day:
      return constructor(
        anchor.year,
        anchor.month,
        anchor.day + amount,
        anchor.hour,
        anchor.minute,
        anchor.second,
        anchor.millisecond,
        anchor.microsecond,
      );
    case RecurrenceUnit.week:
      return constructor(
        anchor.year,
        anchor.month,
        anchor.day + amount * 7,
        anchor.hour,
        anchor.minute,
        anchor.second,
        anchor.millisecond,
        anchor.microsecond,
      );
    case RecurrenceUnit.month:
      final totalMonths = anchor.month - 1 + amount;
      final year = anchor.year + totalMonths ~/ 12;
      final month = totalMonths % 12 + 1;
      final lastDay = daysInMonth(year, month);
      final int day;
      switch (monthDayMode) {
        case MonthDayMode.first:
          day = 1;
        case MonthDayMode.last:
          day = lastDay;
        case MonthDayMode.exact:
          final target = dayOfMonth ?? anchor.day;
          if (target > lastDay) return null;
          day = target;
      }
      return constructor(
        year,
        month,
        day,
        anchor.hour,
        anchor.minute,
        anchor.second,
        anchor.millisecond,
        anchor.microsecond,
      );
    case RecurrenceUnit.year:
      final year = anchor.year + amount;
      final month = monthOfYear ?? anchor.month;
      final target = dayOfMonth ?? anchor.day;
      final lastDay = daysInMonth(year, month);
      if (target > lastDay) return null;
      return constructor(
        year,
        month,
        target,
        anchor.hour,
        anchor.minute,
        anchor.second,
        anchor.millisecond,
        anchor.microsecond,
      );
  }
}

/// 返回第 [index] 个周期槽位的最晚可能日期（用于判断跳过空槽位时是否已超过截止日期或当前时间）。
DateTime recurrenceSlotCeiling(
  DateTime anchor,
  RecurrenceUnit unit,
  int interval,
  int index, {
  int? monthOfYear,
}) {
  final amount = interval * index;
  final constructor = anchor.isUtc ? DateTime.utc : DateTime.new;
  switch (unit) {
    case RecurrenceUnit.day:
      return constructor(
        anchor.year,
        anchor.month,
        anchor.day + amount,
        anchor.hour,
        anchor.minute,
        anchor.second,
      );
    case RecurrenceUnit.week:
      return constructor(
        anchor.year,
        anchor.month,
        anchor.day + amount * 7,
        anchor.hour,
        anchor.minute,
        anchor.second,
      );
    case RecurrenceUnit.month:
      final totalMonths = anchor.month - 1 + amount;
      final year = anchor.year + totalMonths ~/ 12;
      final month = totalMonths % 12 + 1;
      return constructor(
        year,
        month,
        daysInMonth(year, month),
        23,
        59,
        59,
      );
    case RecurrenceUnit.year:
      final year = anchor.year + amount;
      final month = monthOfYear ?? anchor.month;
      return constructor(
        year,
        month,
        daysInMonth(year, month),
        23,
        59,
        59,
      );
  }
}

/// 查找从 [fromIndex] 起第一个实际存在的应记时间（若超过 [endDate] 则返回 `null`）。
DateTime? nextValidOccurrence(
  DateTime anchor,
  RecurrenceUnit unit,
  int interval,
  int fromIndex, {
  MonthDayMode monthDayMode = MonthDayMode.exact,
  int? dayOfMonth,
  int? monthOfYear,
  DateTime? endDate,
}) {
  final endDay = endDate == null
      ? null
      : DateTime(endDate.year, endDate.month, endDate.day);
  // 最多向前探测 48 个槽位（覆盖 4 年一闰及任意跨月间隔）。
  for (var offset = 0; offset < 48; offset++) {
    final slotIndex = fromIndex + offset;
    final due = recurrenceSlotAt(
      anchor,
      unit,
      interval,
      slotIndex,
      monthDayMode: monthDayMode,
      dayOfMonth: dayOfMonth,
      monthOfYear: monthOfYear,
    );
    if (due != null) {
      if (endDay != null &&
          DateTime(due.year, due.month, due.day).isAfter(endDay)) {
        return null;
      }
      return due;
    }
    if (endDay != null) {
      final ceiling = recurrenceSlotCeiling(
        anchor,
        unit,
        interval,
        slotIndex,
        monthOfYear: monthOfYear,
      );
      if (DateTime(ceiling.year, ceiling.month, ceiling.day).isAfter(endDay)) {
        return null;
      }
    }
  }
  return null;
}

/// 根据用户选择的起始日期时间与周期设置，对齐出首个合法锚点时间（不早于起始日期所在日）。
DateTime alignRuleAnchor({
  required DateTime start,
  required RecurrenceUnit unit,
  int? weekday,
  MonthDayMode monthDayMode = MonthDayMode.exact,
  int? dayOfMonth,
  int? monthOfYear,
}) {
  final startDay = DateTime(start.year, start.month, start.day);
  switch (unit) {
    case RecurrenceUnit.day:
      return start;
    case RecurrenceUnit.week:
      final targetWeekday = weekday ?? start.weekday;
      final delta = (targetWeekday - start.weekday + 7) % 7;
      return DateTime(
        start.year,
        start.month,
        start.day + delta,
        start.hour,
        start.minute,
        start.second,
        start.millisecond,
        start.microsecond,
      );
    case RecurrenceUnit.month:
      var y = start.year;
      var m = start.month;
      for (var i = 0; i < 24; i++) {
        final lastDay = daysInMonth(y, m);
        final int? targetDay = switch (monthDayMode) {
          MonthDayMode.first => 1,
          MonthDayMode.last => lastDay,
          MonthDayMode.exact =>
            (dayOfMonth ?? start.day) <= lastDay
                ? (dayOfMonth ?? start.day)
                : null,
        };
        if (targetDay != null) {
          final candidate = DateTime(
            y,
            m,
            targetDay,
            start.hour,
            start.minute,
            start.second,
            start.millisecond,
            start.microsecond,
          );
          final candidateDay = DateTime(
            candidate.year,
            candidate.month,
            candidate.day,
          );
          if (!candidateDay.isBefore(startDay)) {
            return candidate;
          }
        }
        m++;
        if (m > 12) {
          m = 1;
          y++;
        }
      }
      return start;
    case RecurrenceUnit.year:
      final targetMonth = monthOfYear ?? start.month;
      final targetDay = dayOfMonth ?? start.day;
      for (var y = start.year; y <= start.year + 8; y++) {
        final lastDay = daysInMonth(y, targetMonth);
        if (targetDay <= lastDay) {
          final candidate = DateTime(
            y,
            targetMonth,
            targetDay,
            start.hour,
            start.minute,
            start.second,
            start.millisecond,
            start.microsecond,
          );
          final candidateDay = DateTime(
            candidate.year,
            candidate.month,
            candidate.day,
          );
          if (!candidateDay.isBefore(startDay)) {
            return candidate;
          }
        }
      }
      return start;
  }
}

/// 兼容旧接口：返回指定期次时间（若该月/年无该日期则返回 null）。
DateTime? recurrenceAt(
  DateTime anchor,
  RecurrenceUnit unit,
  int interval,
  int index, {
  MonthDayMode monthDayMode = MonthDayMode.exact,
  int? dayOfMonth,
  int? monthOfYear,
}) => recurrenceSlotAt(
  anchor,
  unit,
  interval,
  index,
  monthDayMode: monthDayMode,
  dayOfMonth: dayOfMonth,
  monthOfYear: monthOfYear,
);

/// 生成简洁易懂的周期描述，如「每月 31 日」「每月最后一天」「每 2 周 周三」「每年 6 月 18 日」。
String describeRecurrence({
  required RecurrenceUnit unit,
  required int interval,
  required DateTime anchor,
  MonthDayMode monthDayMode = MonthDayMode.exact,
  int? dayOfMonth,
  int? monthOfYear,
}) {
  const weekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  final prefix = interval == 1 ? '每' : '每 $interval ';
  switch (unit) {
    case RecurrenceUnit.day:
      return interval == 1 ? '每天' : '每 $interval 天';
    case RecurrenceUnit.week:
      final wd = weekdays[anchor.weekday - 1];
      return interval == 1 ? '每周$wd' : '每 $interval 周 $wd';
    case RecurrenceUnit.month:
      final unitPrefix = interval == 1 ? '每月' : '每 $interval 个月';
      return switch (monthDayMode) {
        MonthDayMode.first => '$unitPrefix第一天',
        MonthDayMode.last => '$unitPrefix最后一天',
        MonthDayMode.exact => '$unitPrefix ${dayOfMonth ?? anchor.day} 日',
      };
    case RecurrenceUnit.year:
      final m = monthOfYear ?? anchor.month;
      final d = dayOfMonth ?? anchor.day;
      return '$prefix年 $m 月 $d 日';
  }
}
