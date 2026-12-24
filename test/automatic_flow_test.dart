import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_accounting/data/backup.dart';
import 'package:my_accounting/data/ledger.dart';
import 'package:my_accounting/main.dart';
import 'package:my_accounting/domain/recurrence.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  testWidgets('长按 + 新建自动记账，自动条目编辑后脱钩去闹钟且不影响规则，管理页可修改规则', (
    tester,
  ) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();

    // 长按首页 + 进入新建自动记账页
    await tester.longPress(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('新建自动记账'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '金额（元）'), '10');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    // 首页展示纯自动条目及小闹钟
    expect(find.text('-¥10.00'), findsOneWidget);
    expect(find.byIcon(Icons.alarm), findsOneWidget);

    // 查看详情：来源为「自动」；编辑后变为「于xxxx/xx/xx修改」且不再显示小闹钟
    await tester.tap(find.text('-¥10.00'));
    await tester.pumpAndSettle();
    expect(find.text('来源'), findsOneWidget);
    expect(find.text('自动'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('清空'));
    await tester.tap(find.text('1').last);
    await tester.tap(find.text('5').last);
    await tester.pump();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();
    final today = DateTime.now();
    expect(
      find.text(
        '于${today.year}/${today.month.toString().padLeft(2, '0')}/${today.day.toString().padLeft(2, '0')}修改',
      ),
      findsOneWidget,
    );
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('-¥15.00'), findsOneWidget);
    expect(find.byIcon(Icons.alarm), findsNothing);

    // 原规则不受条目修改影响，在自动记账管理页中仍为 ¥10.00 并可编辑为 ¥20.00
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动记账管理'));
    await tester.pumpAndSettle();
    expect(find.textContaining('运行中'), findsOneWidget);
    expect(find.textContaining('¥10.00'), findsOneWidget);
    await tester.tap(find.textContaining('¥10.00'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '金额（元）'), '20.00');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¥20.00'), findsOneWidget);

    final rows = await ledger.entries(
      DateTime(today.year, today.month),
      DateTime(today.year, today.month + 1),
    );
    expect(rows.single['amount_cents'], 1500);
    expect((await ledger.rules()).single['amount_cents'], 2000);
    final service = BackupService(ledger);
    final decoded = service.decode((await service.export()).bytes);
    expect(decoded.transactions.single['amount_cents'], 1500);
    expect(decoded.rules.single['amount_cents'], 2000);
  });

  testWidgets('在自动记账管理页新建按月最后一天和按年具体日期规则', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自动记账管理'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('新建自动记账'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, '金额（元）'), '88');
    await tester.scrollUntilVisible(
      find.text('每月最后一天'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('每月最后一天'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('每月最后一天'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final rule = (await ledger.rules()).single;
    expect(rule['unit'], 'month');
    expect(rule['month_day_mode'], 'last');
    expect(find.textContaining('每月最后一天'), findsOneWidget);
  });

  testWidgets('新建自动记账支持分类设置入口及开启立即记一笔', (tester) async {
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

    await tester.longPress(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    // 先填写金额，再点击分类末尾「设置」验证往返
    await tester.enterText(find.widgetWithText(TextField, '金额（元）'), '66');
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    expect(find.text('分类管理'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();

    // 打开「立即记一笔」并保存
    await tester.scrollUntilVisible(
      find.text('立即记一笔'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('立即记一笔'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(find.text('-¥66.00'), findsOneWidget);
    expect((await ledger.rules()).length, 1);

    // 验证当周期锚点在未来时，recordImmediately 依然立刻记一笔
    final cat = (await ledger.categories('expense')).first['id'] as String;
    final now = DateTime(2026, 6, 10, 10, 0);
    await ledger.createRule(
      type: 'expense',
      cents: 9900,
      categoryId: cat,
      note: '年费',
      anchor: DateTime(2026, 12, 25, 10, 0),
      unit: RecurrenceUnit.year,
      interval: 1,
      monthOfYear: 12,
      dayOfMonth: 25,
      recordImmediately: true,
      now: now,
    );
    final juneEntries = await ledger.entries(
      DateTime(2026, 6, 1),
      DateTime(2026, 7, 1),
    );
    expect(juneEntries.single['amount_cents'], 9900);
    expect(juneEntries.single['note'], '年费');
  });

  testWidgets('图表页恢复前台后展示自动补记', (tester) async {
    final ledger = await Ledger.open(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    addTearDown(ledger.db.close);
    await tester.pumpWidget(AccountingApp(ledger: ledger));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bar_chart));
    await tester.pumpAndSettle();
    final category = (await ledger.categories('expense')).first['id'] as String;
    final anchor = DateTime.now();
    await ledger.createRule(
      type: 'expense',
      cents: 123,
      categoryId: category,
      note: '',
      anchor: anchor,
      unit: RecurrenceUnit.day,
      interval: 1,
      now: anchor.subtract(const Duration(seconds: 1)),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.textContaining('支出 ¥1.23'), findsOneWidget);
  });
}
