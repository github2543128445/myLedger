import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_accounting/categories.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('中文搜索图标并保存分类', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(
      MaterialApp(
        home: CategoryEditor(ledger: ledger, type: 'expense'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '分类名称'), '面食');
    await tester.enterText(find.widgetWithText(TextField, '搜索内置图标'), '拉面');
    await tester.pumpAndSettle();
    final icon = find.descendant(
      of: find.byType(GridView),
      matching: find.text('拉面'),
    );
    expect(icon, findsOneWidget);
    await tester.tap(icon);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    final matches = (await ledger.categories('expense'))
        .where((r) => r['name'] == '面食');
    expect(matches.single['icon_key'], 'material:ramen_dining');
  });
  testWidgets('小屏幕分类编辑可在键盘弹出时继续操作', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(
      MaterialApp(
        home: CategoryEditor(ledger: ledger, type: 'expense'),
      ),
    );
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
  });

  testWidgets('分类左滑显示编辑和删除，删除后保留历史', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final first = (await ledger.categories('expense')).first;
    await ledger.saveEntry(
      type: 'expense',
      cents: 100,
      categoryId: first['id'] as String,
      note: '',
      occurred: DateTime(2026),
    );
    await tester.pumpWidget(MaterialApp(home: CategoriesPage(ledger: ledger)));
    await tester.pumpAndSettle();
    await tester.drag(
      find.text(first['name'] as String),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text(first['name'] as String), findsNothing);
    expect(
      (await ledger.entries(
        DateTime(2026),
        DateTime(2027),
      )).single['category_name'],
      first['name'],
    );
  });
}
