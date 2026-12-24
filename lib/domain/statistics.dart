/// 汇总同一时间区间内的流水，金额始终以整数分计算。
class LedgerStatistics {
  LedgerStatistics(this.rows, this.start, this.end, this.today);
  final List<Map<String, Object?>> rows;
  final DateTime start, end, today;

  int total(String type) => rows
      .where((r) => r['type'] == type)
      .fold(0, (sum, r) => sum + (r['amount_cents'] as int));

  /// 日均支出计算已过去的完整日历日期数，四舍五入到分。
  int? get dailyExpense {
    final first = DateTime.utc(start.year, start.month, start.day);
    final last = DateTime.utc(end.year, end.month, end.day);
    final now = DateTime.utc(today.year, today.month, today.day);
    final effective = last.isBefore(now) ? last : now;
    final days = effective.difference(first).inDays + 1;
    if (days <= 0) return null;
    return (total('expense') * 2 + days) ~/ (2 * days);
  }

  /// 按类别聚合金额与笔数，保留类别信息供显示。
  List<CategoryTotal> categories(String type) {
    final result = <String, CategoryTotal>{};
    for (final row in rows.where((r) => r['type'] == type)) {
      final id = row['category_id'] as String;
      final current = result.putIfAbsent(id, () => CategoryTotal(row));
      current.amount += row['amount_cents'] as int;
      current.count++;
      current.rows.add(row);
    }
    final list = result.values.toList();
    list.sort((a, b) => b.amount.compareTo(a.amount));
    return list;
  }

  /// 已过去的每日金额序列，不生成未来日期。
  List<DailyTotal> daily(String type) {
    final first = DateTime.utc(start.year, start.month, start.day);
    final last = DateTime.utc(end.year, end.month, end.day);
    final now = DateTime.utc(today.year, today.month, today.day);
    final effective = last.isBefore(now) ? last : now;
    final totals = <String, int>{};
    for (final row in rows.where((r) => r['type'] == type)) {
      final key = (row['occurred_local'] as String).substring(0, 10);
      totals[key] = (totals[key] ?? 0) + (row['amount_cents'] as int);
    }
    final out = <DailyTotal>[];
    for (
      var day = first;
      !day.isAfter(effective);
      day = day.add(const Duration(days: 1))
    ) {
      final key = day.toIso8601String().substring(0, 10);
      out.add(DailyTotal(day, totals[key] ?? 0));
    }
    return out;
  }
}

/// 分类汇总及对应明细。
class CategoryTotal {
  CategoryTotal(this.category);
  final Map<String, Object?> category;
  final rows = <Map<String, Object?>>[];
  int amount = 0;
  int count = 0;
}

/// 单个日历日的汇总。
class DailyTotal {
  DailyTotal(this.day, this.amount);
  final DateTime day;
  final int amount;
}
