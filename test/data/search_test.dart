import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('备注、分类、日期及金额可组合并包含隐藏分类', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final categories = await ledger.categories('expense');
    final first = categories.first['id'] as String;
    final second = categories[1]['id'] as String;
    Future<String> add(String cat, String note, int cents, DateTime date) =>
        ledger.saveEntry(
          type: 'expense',
          cents: cents,
          categoryId: cat,
          note: note,
          occurred: date,
        );
    final match = await add(
      first,
      '午餐 100%',
      1234,
      DateTime(2026, 12, 22, 23, 59),
    );
    await add(first, '午餐', 1235, DateTime(2026, 12, 23));
    await add(second, '午餐 100%', 1234, DateTime(2026, 12, 22));
    await add(first, '晚餐', 1234, DateTime(2026, 12, 22));
    await ledger.deleteCategory(first);
    Future<List<Map<String, Object?>>> query() => ledger.searchEntries(
      keyword: '午餐 100%',
      categoryId: first,
      start: DateTime(2026, 12, 22),
      end: DateTime(2026, 12, 22),
      minCents: 1234,
      maxCents: 1234,
    );
    expect((await query()).single['id'], match);
    expect((await ledger.searchEntries(keyword: '%')).length, 2);
    await ledger.saveEntry(
      id: match,
      type: 'expense',
      cents: 1234,
      categoryId: first,
      note: '修改',
      occurred: DateTime(2026, 12, 22),
    );
    expect(await query(), isEmpty);
  });
}
