import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:my_accounting/data/backup.dart';

import 'dart:convert';

import 'package:my_accounting/domain/recurrence.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('修改规则仅影响未来，保持短月锚点并可调整周期', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final category = (await ledger.categories('expense')).first['id'] as String;
    final id = await ledger.createRule(
      type: 'expense',
      cents: 100,
      categoryId: category,
      note: '旧',
      anchor: DateTime(2024, 1, 31),
      unit: RecurrenceUnit.month,
      interval: 1,
      monthDayMode: MonthDayMode.last,
      now: DateTime(2024, 2, 1),
    );
    await ledger.updateRule(
      id: id,
      type: 'expense',
      cents: 200,
      categoryId: category,
      note: '新',
      anchor: DateTime(2024, 1, 31),
      unit: RecurrenceUnit.month,
      interval: 1,
      monthDayMode: MonthDayMode.last,
      now: DateTime(2024, 2, 1),
    );
    await ledger.catchUp(now: DateTime(2024, 3, 31, 12));
    var rows = await ledger.entries(DateTime(2024), DateTime(2025));
    expect(rows.map((r) => r['amount_cents']), [200, 200, 100]);
    expect(
      (rows.first['occurred_local'] as String).substring(0, 10),
      '2024-03-31',
    );
    await ledger.updateRule(
      id: id,
      type: 'expense',
      cents: 300,
      categoryId: category,
      note: '周',
      anchor: DateTime(2024, 4, 7),
      unit: RecurrenceUnit.week,
      interval: 1,
      now: DateTime(2024, 4, 1),
    );
    await ledger.catchUp(now: DateTime(2024, 4, 15));
    rows = await ledger.entries(DateTime(2024), DateTime(2025));
    expect(rows.map((r) => r['amount_cents']), [300, 300, 200, 200, 100]);
    await ledger.catchUp(now: DateTime(2024, 4, 15));
    expect((await ledger.entries(DateTime(2024), DateTime(2025))).length, 5);
  });

  test('修改周期后完整恢复仍按新周期补记，历史保留原周期', () async {
    final source = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    final restored = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(source.db.close);
    addTearDown(restored.db.close);
    final category = (await source.categories('expense')).first['id'] as String;
    final id = await source.createRule(
      type: 'expense',
      cents: 100,
      categoryId: category,
      note: '旧周期',
      anchor: DateTime(2024, 1, 31),
      unit: RecurrenceUnit.month,
      interval: 1,
      monthDayMode: MonthDayMode.last,
      now: DateTime(2024, 3, 31),
    );
    await source.updateRule(
      id: id,
      type: 'expense',
      cents: 200,
      categoryId: category,
      note: '新周期',
      anchor: DateTime(2024, 4, 7),
      unit: RecurrenceUnit.week,
      interval: 1,
      now: DateTime(2024, 4, 1),
    );
    final service = BackupService(source);
    final data = service.decode((await service.export()).bytes);
    expect(data.rules.single['anchor_index'], 3);
    await BackupService(restored).import(data, replace: true);
    await restored.catchUp(now: DateTime(2024, 4, 15));
    await restored.catchUp(now: DateTime(2024, 4, 15));
    final rows = await restored.entries(DateTime(2024), DateTime(2025));
    expect(rows.length, 5);
    expect(rows.map((r) => r['amount_cents']), [200, 200, 100, 100, 100]);
    expect(
      (jsonDecode(rows.first['recurrence_snapshot'] as String) as Map)['unit'],
      'week',
    );
    expect(
      (jsonDecode(rows.last['recurrence_snapshot'] as String) as Map)['unit'],
      'month',
    );
  });
}
