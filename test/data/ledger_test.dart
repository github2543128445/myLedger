import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('本地保存、跨月编辑、删除和撤销保留金额与标识', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final category = (await ledger.categories('expense')).first;
    final id = await ledger.saveEntry(
      type: 'expense',
      cents: 1234,
      categoryId: category['id'] as String,
      note: '午餐',
      occurred: DateTime(2026, 12, 22, 12),
    );
    var rows = await ledger.entries(DateTime(2026, 12), DateTime(2027));
    expect(rows.single['amount_cents'], 1234);
    expect(rows.single['note'], '午餐');
    await ledger.saveEntry(
      id: id,
      type: 'expense',
      cents: 2000,
      categoryId: category['id'] as String,
      note: '修改',
      occurred: DateTime(2026, 11, 30),
    );
    expect(await ledger.entries(DateTime(2026, 12), DateTime(2027)), isEmpty);
    final deleted = await ledger.deleteEntry(id);
    expect(
      await ledger.entries(DateTime(2026, 11), DateTime(2026, 12)),
      isEmpty,
    );
    await ledger.restoreEntry(deleted);
    rows = await ledger.entries(DateTime(2026, 11), DateTime(2026, 12));
    expect(rows.single['id'], id);
    expect(rows.single['amount_cents'], 2000);
  });
}
