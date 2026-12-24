import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_accounting/backup_page.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('导出范围切换后计数同步变化', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final category = (await ledger.categories('expense')).first['id'] as String;
    final now = DateTime.now();
    await ledger.saveEntry(
      type: 'expense',
      cents: 1234,
      categoryId: category,
      note: '本月',
      occurred: now,
    );
    await ledger.saveEntry(
      type: 'expense',
      cents: 100,
      categoryId: category,
      note: '上月',
      occurred: DateTime(now.year, now.month - 1, 1),
    );
    await tester.pumpWidget(MaterialApp(home: BackupPage(ledger: ledger)));
    await tester.pumpAndSettle();
    expect(find.text('共 2 条记录'), findsOneWidget);
    await tester.tap(find.text('本月'));
    await tester.pumpAndSettle();
    expect(find.text('共 1 条记录'), findsOneWidget);
  });
}
