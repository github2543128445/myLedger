import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/backup.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('导出 ZIP 可由独立 Python 读取并准确计算金额', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    final temp = await Directory.systemTemp.createTemp('accounting_export_');
    addTearDown(ledger.db.close);
    addTearDown(() => temp.delete(recursive: true));
    final expense = (await ledger.categories('expense')).first['id'] as String;
    final income = (await ledger.categories('income')).first['id'] as String;
    await ledger.saveEntry(
      type: 'expense',
      cents: 1234,
      categoryId: expense,
      note: '测试',
      occurred: DateTime(2026, 1, 2),
    );
    await ledger.saveEntry(
      type: 'income',
      cents: 20000,
      categoryId: income,
      note: '工资',
      occurred: DateTime(2026, 1, 3),
    );
    await ledger.saveEntry(
      type: 'expense',
      cents: 999,
      categoryId: expense,
      note: '范围外',
      occurred: DateTime(2026, 2, 1),
    );
    final out = await BackupService(ledger)
        .export(start: DateTime(2026, 1, 1), end: DateTime(2026, 1, 31));
    final path = '${temp.path}/export.zip';
    await File(path).writeAsBytes(out.bytes);
    final result = await Process.run('python3', [
      '-c',
      '''
import json, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    assert z.testzip() is None
    manifest = json.loads(z.read('manifest.json'))
    rows = json.loads(z.read('transactions.json'))
    categories = {x['id']: x for x in json.loads(z.read('categories.json'))}
    assert manifest['amount_unit'] == 'fen' and manifest['currency'] == 'CNY'
    assert manifest['transaction_count'] == 2 and not manifest['full']
    assert sum(x['amount_cents'] for x in rows if x['type'] == 'expense') == 1234
    assert sum(x['amount_cents'] for x in rows if x['type'] == 'income') == 20000
    assert all(x['category_id'] in categories for x in rows)
    assert all(x['occurred_local'].startswith('2026-01-') for x in rows)
''',
      path,
    ]);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });
}
