import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  test('分类修改同步历史，删除保留引用且排序持久化', () async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final id = await ledger.saveCategory(
      type: 'expense',
      name: '宠物',
      iconKind: 'emoji',
      iconKey: '🐈',
      color: 0xff123456,
    );
    await ledger.saveEntry(
      type: 'expense',
      cents: 1234,
      categoryId: id,
      note: '',
      occurred: DateTime(2026, 1, 1),
    );
    await ledger.saveCategory(
      id: id,
      type: 'expense',
      name: '猫猫',
      iconKind: 'emoji',
      iconKey: '🐱',
      color: 0xff654321,
    );
    var row = (await ledger.entries(DateTime(2026), DateTime(2027))).single;
    expect(row['category_name'], '猫猫');
    expect(row['icon_key'], '🐱');
    expect(row['color'], 0xff654321);
    final categories = await ledger.categories('expense');
    await ledger.reorderCategories([
      id,
      ...categories.map((c) => c['id'] as String).where((v) => v != id),
    ]);
    expect((await ledger.categories('expense')).first['id'], id);
    await ledger.deleteCategory(id);
    expect(
      (await ledger.categories('expense')).any((c) => c['id'] == id),
      false,
    );
    row = (await ledger.entries(DateTime(2026), DateTime(2027))).single;
    expect(row['category_name'], '猫猫');
    final unused = await ledger.saveCategory(
      type: 'expense',
      name: '临时',
      iconKind: 'builtin',
      iconKey: '餐饮',
      color: 0xff112233,
    );
    await ledger.deleteCategory(unused);
    expect(
      (await ledger.categories(
        'expense',
        includeHidden: true,
      )).any((c) => c['id'] == unused),
      false,
    );
    await ledger.rememberCategoryColor(0xff123456);
    await ledger.rememberCategoryColor(0xff654321);
    await ledger.rememberCategoryColor(0xff123456);
    expect(await ledger.recentCategoryColors(), [0xff123456, 0xff654321]);
  });
}
