import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/backup.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:my_accounting/domain/recurrence.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('全量恢复规则与已处理期次，区间合并不重复', () async {
    final source = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    final destination = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(source.db.close);
    addTearDown(destination.db.close);
    final category = (await source.categories('expense')).first['id'] as String;
    await source.createRule(
      type: 'expense',
      cents: 1234,
      categoryId: category,
      note: '订阅',
      anchor: DateTime(2024, 1, 31),
      unit: RecurrenceUnit.month,
      interval: 1,
      monthDayMode: MonthDayMode.last,
      now: DateTime(2024, 3, 31),
    );
    final service = BackupService(source);
    await source.rememberCategoryColor(0xff123456);
    final range = await service.export(
      start: DateTime(2024, 2, 1),
      end: DateTime(2024, 2, 29),
    );
    final data = service.decode(range.bytes);
    expect(data.transactions.length, 1);
    expect(data.transactions.single['amount_cents'], 1234);
    expect(data.rules, isEmpty);
    final importer = BackupService(destination);
    expect((await importer.import(data, replace: false)).imported, 1);
    expect((await importer.import(data, replace: false)).imported, 0);
    final merged = importer.decode((await importer.export()).bytes);
    await importer.import(merged, replace: true);
    expect(
      (await destination.entries(DateTime(2024), DateTime(2025))).length,
      1,
    );
    await expectLater(
      importer.import(data, replace: true),
      throwsFormatException,
    );
    final full = service.decode((await service.export()).bytes);
    await importer.import(full, replace: true);
    expect(await destination.recentCategoryColors(), [0xff123456]);
    final badSettings = BackupData(
      full.manifest,
      full.transactions,
      full.categories,
      full.rules,
      full.processed,
      [
        {'key': 'recent_category_colors', 'value': '["错误"]'},
      ],
    );
    await expectLater(
      importer.import(badSettings, replace: true),
      throwsFormatException,
    );
    expect(await destination.recentCategoryColors(), [0xff123456]);
    await destination.catchUp(now: DateTime(2024, 3, 31));
    expect(
      (await destination.entries(DateTime(2024), DateTime(2025))).length,
      3,
    );
    final badDate = BackupData(
      full.manifest,
      [
        {...full.transactions.first, 'occurred_local': 'invalid'},
        ...full.transactions.skip(1),
      ],
      full.categories,
      full.rules,
      full.processed,
      full.settings,
    );
    await expectLater(
      importer.import(badDate, replace: true),
      throwsFormatException,
    );
    final badAmount = BackupData(
      full.manifest,
      [
        {...full.transactions.first, 'amount_cents': '1234'},
        ...full.transactions.skip(1),
      ],
      full.categories,
      full.rules,
      full.processed,
      full.settings,
    );
    await expectLater(
      importer.import(badAmount, replace: true),
      throwsFormatException,
    );
    expect(
      (await destination.entries(DateTime(2024), DateTime(2025))).length,
      3,
    );
    expect((await destination.rules()).length, 1);
    final invalid = BackupData(
      full.manifest,
      [
        ...full.transactions,
        {...full.transactions.first},
      ],
      full.categories,
      full.rules,
      full.processed,
      full.settings,
    );
    await expectLater(
      importer.import(invalid, replace: true),
      throwsA(anything),
    );
    expect(
      (await destination.entries(DateTime(2024), DateTime(2025))).length,
      3,
    );
    expect(
      () => importer.decode(Uint8List.fromList([1, 2, 3])),
      throwsA(anything),
    );
  });
}
