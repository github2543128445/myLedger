import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:my_accounting/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('新增一笔流水并显示在首页', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '完成'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('0').last);
    expect(
      tester
          .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, '完成'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('⌫').last);
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('2').last);
    await tester.tap(find.text('.').last);
    await tester.tap(find.text('3').last);
    await tester.tap(find.text('4').last);
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('-¥12.34'), findsOneWidget);
    await tester.tap(find.byTooltip('搜索账单'));
    await tester.pumpAndSettle();
    expect(find.text('共 1 条'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '不存在');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('没有匹配的流水'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bar_chart));
    await tester.pumpAndSettle();
    expect(find.text('收支统计'), findsOneWidget);
    await tester.drag(find.byType(ListView).last, const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('分类排行榜'), findsOneWidget);
    expect(find.textContaining('¥12.34'), findsWidgets);
  });

  testWidgets('小屏幕输入备注时隐藏数字键盘，左滑后点击删除', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('完成')).dy, lessThanOrEqualTo(544));
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    await tester.pumpAndSettle();
    expect(find.text('完成'), findsNothing);
    expect(tester.takeException(), isNull);
    tester.view.resetViewInsets();
    tester.view.resetPadding();
    tester.view.resetViewPadding();
    await tester.pumpAndSettle();
    await tester.tap(find.text('1').last);
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('-¥1.00'), findsOneWidget);
    await tester.drag(find.text('-¥1.00'), const Offset(-180, 0));
    await tester.pumpAndSettle();
    expect(find.text('-¥1.00'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('-¥1.00'), findsNothing);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('-¥1.00'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.bar_chart));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('分类管理往返保留金额和备注', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8').last);
    await tester.enterText(find.byType(TextField).first, '午餐备注');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('分类管理'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('¥8'), findsOneWidget);
    expect(find.text('午餐备注'), findsOneWidget);
  });

  testWidgets('点击流水先进入详情页，可编辑更新或删除并撤销', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final category = (await ledger.categories('expense')).first['id'] as String;
    await ledger.saveEntry(
      type: 'expense',
      cents: 1800,
      categoryId: category,
      note: '午饭',
      occurred: DateTime.now(),
    );
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();

    // 点击流水进入详情页，检查来源为「手动」
    await tester.tap(find.text('-¥18.00'));
    await tester.pumpAndSettle();
    expect(find.text('详情'), findsOneWidget);
    expect(find.text('收支类型'), findsOneWidget);
    expect(find.text('来源'), findsOneWidget);
    expect(find.text('手动'), findsOneWidget);
    expect(find.text('午饭'), findsOneWidget);
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    // 从详情进入编辑页修改金额，保存后返回详情页来源变为「于xxxx/xx/xx修改」
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清空'));
    await tester.tap(find.text('2').last);
    await tester.tap(find.text('5').last);
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final expectedEdited =
        '于${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}修改';
    expect(find.text('详情'), findsOneWidget);
    expect(find.text('-¥25.00'), findsOneWidget);
    expect(find.text(expectedEdited), findsOneWidget);

    // 在详情页点击删除，回到首页并可撤销恢复
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('-¥25.00'), findsNothing);
    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('-¥25.00'), findsOneWidget);
  });

  testWidgets('账单条目可左滑直接编辑，顶部可快速滚动选择年月', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    final category = (await ledger.categories('expense')).first['id'] as String;
    final now = DateTime.now();
    await ledger.saveEntry(
      type: 'expense',
      cents: 1200,
      categoryId: category,
      note: '咖啡',
      occurred: now,
    );
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();

    // 左滑条目直接点击「编辑」进入编辑页
    await tester.drag(find.text('-¥12.00'), const Offset(-260, 0));
    await tester.pumpAndSettle();
    expect(find.text('编辑'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.text('清空'), findsOneWidget);
    await tester.tap(find.text('清空'));
    await tester.tap(find.text('3').last);
    await tester.tap(find.text('0').last);
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('-¥30.00'), findsOneWidget);

    // 打开年月滚轮快速选择器并确认
    await tester.tap(find.byTooltip('快速选择月份'));
    await tester.pumpAndSettle();
    expect(find.text('取消'), findsOneWidget);
    expect(find.text('确定'), findsOneWidget);
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(find.text('-¥30.00'), findsOneWidget);
  });
}
