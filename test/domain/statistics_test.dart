import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/domain/statistics.dart';

void main() {
  test('当前月按已过去日期计算日均并排除未来点', () {
    final rows = <Map<String, Object?>>[
      {
        'type': 'expense',
        'amount_cents': 524977,
        'category_id': 'food',
        'occurred_local': '2026-12-22T10:00:00',
      },
      {
        'type': 'income',
        'amount_cents': 752700,
        'category_id': 'salary',
        'occurred_local': '2026-12-01T10:00:00',
      },
    ];
    final stats = LedgerStatistics(
      rows,
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 31),
      DateTime(2026, 12, 22),
    );
    expect(stats.dailyExpense, 23863);
    expect(stats.total('income') - stats.total('expense'), 227723);
    expect(stats.daily('expense').length, 22);
    expect(stats.daily('expense').last.amount, 524977);
    expect(stats.categories('expense').single.count, 1);
    expect(stats.categories('expense').single.amount, 524977);
  });
  test('历史周期完整天数，未来周期没有日均和趋势', () {
    final past = LedgerStatistics(
      [],
      DateTime(2024, 2, 1),
      DateTime(2024, 2, 29),
      DateTime(2024, 3, 1),
    );
    expect(past.dailyExpense, 0);
    expect(past.daily('expense').length, 29);
    final future = LedgerStatistics(
      [],
      DateTime(2025),
      DateTime(2025, 1, 31),
      DateTime(2024, 12, 31),
    );
    expect(future.dailyExpense, isNull);
    expect(future.daily('expense'), isEmpty);
  });
}
