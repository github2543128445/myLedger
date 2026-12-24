import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/backup.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:my_accounting/domain/recurrence.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('全量合并导入规则及已处理期次，重复合并不会生成重复流水', () async {
    final source = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    final dest = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(source.db.close);
    addTearDown(dest.db.close);
    final category = (await source.categories('expense')).first['id'] as String;
    await source.createRule(
      type: 'expense',
      cents: 1234,
      categoryId: category,
      note: '房租',
      anchor: DateTime(2024, 1, 31),
      unit: RecurrenceUnit.month,
      interval: 1,
      monthDayMode: MonthDayMode.last,
      now: DateTime(2024, 3, 31),
    );
    final export = BackupService(source);
    final data = export.decode((await export.export()).bytes);
    final importer = BackupService(dest);
    expect((await importer.import(data, replace: false)).imported, 3);
    expect((await dest.rules()).length, 1);
    expect((await importer.import(data, replace: false)).imported, 0);
    await dest.catchUp(now: DateTime(2024, 3, 31));
    expect((await dest.entries(DateTime(2024), DateTime(2025))).length, 3);
    await dest.catchUp(now: DateTime(2024, 4, 30));
    expect((await dest.entries(DateTime(2024), DateTime(2025))).length, 4);
    final result = await importer.import(data, replace: false);
    expect(result.conflicts, greaterThan(0));
    expect((await dest.entries(DateTime(2024), DateTime(2025))).length, 4);
  });
  test('已删除的自动流水不会被旧备份合并恢复', () async {
    final source = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    final dest = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(source.db.close);
    addTearDown(dest.db.close);
    final cat = (await source.categories('expense')).first['id'] as String;
    await source.createRule(
      type: 'expense',
      cents: 100,
      categoryId: cat,
      note: '',
      anchor: DateTime(2024),
      unit: RecurrenceUnit.month,
      interval: 1,
      now: DateTime(2024),
    );
    final svc = BackupService(source);
    final data = svc.decode((await svc.export()).bytes);
    final importer = BackupService(dest);
    await importer.import(data, replace: false);
    final entry = (await dest.entries(DateTime(2024), DateTime(2025))).single;
    await dest.deleteEntry(entry['id'] as String);
    final result = await importer.import(data, replace: false);
    expect(result.conflicts, greaterThan(0));
    expect(await dest.entries(DateTime(2024), DateTime(2025)), isEmpty);
  });
}
