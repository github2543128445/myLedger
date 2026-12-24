import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:my_accounting/domain/recurrence.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('每月指定31日跳过无31日月份，每月最后一天自动适配月末，暂停恢复与删除不重复', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final category = (await ledger.categories('expense')).first['id'] as String;
    final exactRule = await ledger.createRule(
      type: 'expense',
      cents: 1234,
      categoryId: category,
      note: '订阅31日',
      anchor: DateTime(2024, 1, 31, 10),
      unit: RecurrenceUnit.month,
      interval: 1,
      monthDayMode: MonthDayMode.exact,
      dayOfMonth: 31,
      now: DateTime(2024, 5, 31, 11),
    );
    Future<List<Map<String, Object?>>> entries() =>
        ledger.entries(DateTime(2024), DateTime(2025));
    var rows = await entries();
    // 1月、3月、5月有31日，2月和4月跳过
    expect(rows.map((r) => (r['occurred_local'] as String).substring(0, 10)), [
      '2024-05-31',
      '2024-03-31',
      '2024-01-31',
    ]);
    await ledger.deleteEntry(rows.first['id'] as String);
    await ledger.catchUp(now: DateTime(2024, 5, 31, 12));
    expect((await entries()).length, 2);
    await ledger.setRulePaused(exactRule, true, now: DateTime(2024, 6, 1));
    await ledger.setRulePaused(exactRule, false, now: DateTime(2024, 8, 1));
    await ledger.catchUp(now: DateTime(2024, 9, 1));
    rows = await entries();
    expect(rows.length, 3);
    expect(
      (rows.first['occurred_local'] as String).substring(0, 10),
      '2024-08-31',
    );
    await ledger.deleteRule(exactRule);
    await ledger.catchUp(now: DateTime(2024, 12, 31));
    expect((await entries()).length, 3);

    // 验证「每月最后一天」会生成 1/31、2/29、3/31、4/30
    await ledger.createRule(
      type: 'expense',
      cents: 500,
      categoryId: category,
      note: '月末账单',
      anchor: DateTime(2024, 1, 31, 9),
      unit: RecurrenceUnit.month,
      interval: 1,
      monthDayMode: MonthDayMode.last,
      now: DateTime(2024, 4, 30, 12),
    );
    final lastRows = (await entries())
        .where((r) => r['note'] == '月末账单')
        .toList();
    expect(
      lastRows.map((r) => (r['occurred_local'] as String).substring(0, 10)),
      ['2024-04-30', '2024-03-31', '2024-02-29', '2024-01-31'],
    );
  });

  test('结束日包含当天并停止后续期次', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final category = (await ledger.categories('expense')).first['id'] as String;
    await ledger.createRule(
      type: 'expense',
      cents: 1,
      categoryId: category,
      note: '',
      anchor: DateTime(2024, 1, 1, 9),
      unit: RecurrenceUnit.day,
      interval: 1,
      endDate: DateTime(2024, 1, 2),
      now: DateTime(2024, 1, 10),
    );
    expect((await ledger.entries(DateTime(2024), DateTime(2025))).length, 2);
    expect((await ledger.rules()).single['state'], 'ended');
  });
}
