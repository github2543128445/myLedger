import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/backup.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:my_accounting/data/schema.dart';
import 'package:my_accounting/domain/recurrence.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('版本一数据库升级并保留规则进度', () async {
    final temp = await Directory.systemTemp.createTemp('accounting_migration_');
    addTearDown(() => temp.delete(recursive: true));
    final path = '${temp.path}/test.db';
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          for (final sql in schemaStatements) {
            await db.execute(
              sql
                  .replaceFirst(
                    '    anchor_index INTEGER NOT NULL DEFAULT 0 CHECK(anchor_index >= 0),\n',
                    '',
                  )
                  .replaceFirst(
                    "    month_day_mode TEXT NOT NULL DEFAULT 'exact' CHECK(month_day_mode IN ('exact', 'first', 'last')),\n",
                    '',
                  )
                  .replaceFirst(
                    '    day_of_month INTEGER CHECK(day_of_month IS NULL OR (day_of_month >= 1 AND day_of_month <= 31)),\n',
                    '',
                  )
                  .replaceFirst(
                    '    month_of_year INTEGER CHECK(month_of_year IS NULL OR (month_of_year >= 1 AND month_of_year <= 12)),\n',
                    '',
                  )
                  .replaceFirst('    edited_local TEXT,\n', ''),
            );
          }
          await db.insert('categories', {
            'id': 'cat',
            'type': 'expense',
            'name': '餐饮',
            'icon_kind': 'builtin',
            'icon_key': '餐饮',
            'color': 1,
            'sort_order': 0,
            'hidden': 0,
          });
          await db.insert('recurrence_rules', {
            'id': 'rule',
            'type': 'expense',
            'amount_cents': 100,
            'category_id': 'cat',
            'note': '',
            'anchor_local': '2024-01-31T00:00:00.000',
            'anchor_offset_minutes': 0,
            'unit': 'month',
            'interval_count': 1,
            'end_date': null,
            'state': 'active',
            'next_index': 1,
            'created_at': '2024-01-01T00:00:00.000Z',
            'updated_at': '2024-01-01T00:00:00.000Z',
          });
        },
      ),
    );
    await old.close();
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: path,
    );
    addTearDown(ledger.db.close);
    expect((await ledger.rules()).single['anchor_index'], 0);
    await ledger.catchUp(now: DateTime(2024, 3, 31));
    expect(
      (await ledger.entries(
        DateTime(2024, 3),
        DateTime(2024, 4),
      )).single['occurrence_index'],
      2,
    );
  });
  test('版本一备份导入后补记保持原锚点', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    final target = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    addTearDown(target.db.close);
    final cat = (await ledger.categories('expense')).first['id'] as String;
    await ledger.createRule(
      type: 'expense',
      cents: 200,
      categoryId: cat,
      note: '',
      anchor: DateTime(2024, 1, 31),
      unit: RecurrenceUnit.month,
      interval: 1,
      now: DateTime(2024, 1, 31),
    );
    final zip = ZipDecoder().decodeBytes(
      (await BackupService(ledger).export()).bytes,
    );
    final legacy = Archive();
    for (final file in zip.files) {
      Object? data = jsonDecode(utf8.decode(file.readBytes()!));
      if (file.name == 'manifest.json') {
        (data as Map<String, dynamic>)['format_version'] = 1;
      }
      if (file.name == 'rules.json') {
        for (final rule in (data as Map<String, dynamic>)['rules'] as List) {
          (rule as Map)
            ..remove('anchor_index')
            ..remove('month_day_mode')
            ..remove('day_of_month')
            ..remove('month_of_year');
        }
      }
      if (file.name == 'transactions.json') {
        for (final tx in data as List) {
          (tx as Map).remove('edited_local');
        }
      }
      final bytes = utf8.encode(jsonEncode(data));
      legacy.addFile(ArchiveFile(file.name, bytes.length, bytes));
    }
    final service = BackupService(target);
    final decoded = service.decode(
      Uint8List.fromList(ZipEncoder().encode(legacy)),
    );
    await service.import(decoded, replace: true);
    await target.catchUp(now: DateTime(2024, 3, 31));
    final rows = await target.entries(DateTime(2024), DateTime(2025));
    // 2024-01-31 和 2024-03-31（2月无31日跳过）
    expect(rows.length, 2);
    expect(
      (rows.first['occurred_local'] as String).substring(0, 10),
      '2024-03-31',
    );
  });
}
