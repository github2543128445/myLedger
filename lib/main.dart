import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import 'data/ledger.dart';
import 'date_picker.dart';
import 'domain/money.dart';
import 'domain/recurrence.dart';
import 'backup_page.dart';
import 'categories.dart';
import 'statistics_page.dart';
import 'search_page.dart';
import 'rule_editor.dart';
import 'ui_theme.dart';

/// 周期单位的界面名称。
String unitLabel(RecurrenceUnit unit) => switch (unit) {
  RecurrenceUnit.day => '天',
  RecurrenceUnit.week => '周',
  RecurrenceUnit.month => '个月',
  RecurrenceUnit.year => '年',
};

/// 根据流水记录判断是否为未经修改的纯自动记账条目。
bool isPureAutoEntry(Map<String, Object?> row) =>
    row['rule_id'] != null && row['edited_local'] == null;

/// 格式化流水详情页的「来源」文本：手动 / 自动 / 于xxxx/xx/xx修改。
String formatEntrySource(Map<String, Object?> row) {
  final edited = row['edited_local'] as String?;
  if (edited != null) {
    final dt = DateTime.parse(edited);
    return '于${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}修改';
  }
  return row['rule_id'] != null ? '自动' : '手动';
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final ledger = await Ledger.open();
  await ledger.catchUp();
  runApp(AccountingApp(ledger: ledger));
}

/// 应用入口及共享的本地账本。
class AccountingApp extends StatelessWidget {
  const AccountingApp({super.key, required this.ledger});
  final Ledger ledger;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'my记账',
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: const ColorScheme.light(
        primary: AppColors.ink,
        onPrimary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.ink,
      ),
      scaffoldBackgroundColor: AppColors.bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: AppColors.ink,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border, width: 0.7),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        thickness: 0.7,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 56,
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.surfaceMuted,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w400,
            color: states.contains(WidgetState.selected)
                ? AppColors.ink
                : AppColors.inkSecondary,
          ),
        ),
      ),
      useMaterial3: true,
    ),
    home: HomePage(ledger: ledger),
  );
}

/// 账单首页，按月份载入并按日期分组展示流水。
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.ledger});
  final Ledger ledger;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  List<Map<String, Object?>> rows = [];
  int page = 0;
  int refreshVersion = 0;
  int refreshRequest = 0;

  bool get _isCurrentMonth {
    final now = DateTime.now();
    return month.year == now.year && month.month == now.month;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.ledger.catchUp().then((_) => refresh());
    }
  }

  Future<void> refresh() async {
    final token = ++refreshRequest;
    final result = await widget.ledger.entries(
      month,
      DateTime(month.year, month.month + 1),
    );
    if (mounted && token == refreshRequest) {
      setState(() {
        rows = result;
        refreshVersion++;
      });
    }
  }

  void _shiftMonth(int delta) {
    setState(() => month = DateTime(month.year, month.month + delta));
    refresh();
  }

  void _jumpToCurrentMonth() {
    final now = DateTime.now();
    setState(() => month = DateTime(now.year, now.month));
    refresh();
  }

  /// 打开年月滚轮弹窗快速跳转到指定月份。
  Future<void> _pickMonth() async {
    final chosen = await showMonthWheelPicker(context, month);
    if (chosen == null || !mounted) return;
    if (chosen.year == month.year && chosen.month == month.month) return;
    setState(() => month = DateTime(chosen.year, chosen.month));
    await refresh();
  }

  /// 长按首页 + 时直接进入新建自动记账规则页。
  Future<void> _createAutoRule() async {
    HapticFeedback.mediumImpact();
    final created = await Navigator.push<bool>(
      context,
      slidePageRoute<bool>(RuleEditor(ledger: widget.ledger)),
    );
    await refresh();
    if (created == true && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已创建自动记账'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  /// 左滑条目时直接进入编辑页，保存后刷新列表并提示。
  Future<void> _directEdit(Map<String, Object?> row) async {
    final saved = await Navigator.push<bool>(
      context,
      slidePageRoute<bool>(EntryPage(ledger: widget.ledger, row: row)),
    );
    await refresh();
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存'), duration: Duration(seconds: 2)),
      );
    }
  }

  Future<void> edit([Map<String, Object?>? row]) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (row == null) {
      final saved = await Navigator.push<bool>(
        context,
        slidePageRoute<bool>(EntryPage(ledger: widget.ledger)),
      );
      await refresh();
      if (saved == true && mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已保存'), duration: Duration(seconds: 2)),
        );
      }
      return;
    }
    final deleted = await Navigator.push<Map<String, Object?>>(
      context,
      slidePageRoute<Map<String, Object?>>(
        EntryDetailPage(ledger: widget.ledger, row: row),
      ),
    );
    await refresh();
    if (deleted != null && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('已删除'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: '撤销',
            textColor: Colors.amberAccent,
            onPressed: () async {
              await widget.ledger.restoreEntry(deleted);
              await refresh();
            },
          ),
        ),
      );
    }
  }

  Future<void> remove(Map<String, Object?> row) async {
    final original = await widget.ledger.deleteEntry(row['id'] as String);
    await refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('已删除'),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: '撤销',
          textColor: Colors.amberAccent,
          onPressed: () async {
            await widget.ledger.restoreEntry(original);
            await refresh();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expense = rows
        .where((r) => r['type'] == 'expense')
        .fold<int>(0, (s, r) => s + (r['amount_cents'] as int));
    final income = rows
        .where((r) => r['type'] == 'income')
        .fold<int>(0, (s, r) => s + (r['amount_cents'] as int));
    final groups = <String, List<Map<String, Object?>>>{};
    for (final r in rows) {
      groups
          .putIfAbsent(
            (r['occurred_local'] as String).substring(0, 10),
            () => [],
          )
          .add(r);
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 48,
        title: Text(['账单', '图表', '我的'][page]),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
        actions: [
          if (page == 0) ...[
            IconButton(
              tooltip: '搜索账单',
              icon: const Icon(Icons.search),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SearchPage(
                      ledger: widget.ledger,
                      onEdit: (row) => edit(row),
                    ),
                  ),
                );
                await refresh();
              },
            ),
            IconButton(
              tooltip: '快速选择月份',
              icon: const Icon(Icons.calendar_month_outlined),
              onPressed: _pickMonth,
            ),
          ],
        ],
      ),
      body: page == 0
          ? _buildLedgerBody(expense, income, groups)
          : page == 1
          ? StatisticsPage(
              ledger: widget.ledger,
              onEdit: (row) => edit(row),
              refreshVersion: refreshVersion,
            )
          : _buildMineBody(),
      floatingActionButton: page == 0
          ? Material(
              color: AppColors.ink,
              elevation: 4,
              shadowColor: const Color(0x40000000),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: edit,
                onLongPress: _createAutoRule,
                child: const SizedBox(
                  width: 50,
                  height: 50,
                  child: Icon(Icons.add, size: 24, color: Colors.white),
                ),
              ),
            )
          : null,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border, width: 0.7)),
        ),
        child: NavigationBar(
          selectedIndex: page,
          onDestinationSelected: (v) => setState(() => page = v),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.receipt_long), label: '账单'),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: '图表'),
            NavigationDestination(
              icon: Icon(Icons.person_outline),
              label: '我的',
            ),
          ],
        ),
      ),
    );
  }

  /// 构建账单首页主体：紧凑型月度汇总卡与高密度按日分组流水卡片。
  Widget _buildLedgerBody(
    int expense,
    int income,
    Map<String, List<Map<String, Object?>>> groups,
  ) {
    final balance = income - expense;
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 80),
      children: [
        AppSectionCard(
          margin: const EdgeInsets.symmetric(horizontal: 10),
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
          radius: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _pickMonth,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${month.year}年${month.month}月支出',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 17,
                            color: AppColors.inkSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _monthNavCircle(
                    icon: Icons.chevron_left,
                    tooltip: '上个月',
                    onTap: () => _shiftMonth(-1),
                  ),
                  const SizedBox(width: 6),
                  _monthNavCircle(
                    icon: Icons.chevron_right,
                    tooltip: '下个月',
                    onTap: () => _shiftMonth(1),
                  ),
                  const Spacer(),
                  if (!_isCurrentMonth)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _jumpToCurrentMonth,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          '回本月',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(
                        text: '¥ ',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.expense,
                        ),
                      ),
                      TextSpan(
                        text: formatMoney(expense),
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: AppColors.expense,
                          fontFeatures: tabularNumbers,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: '本月收入 ',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                            TextSpan(
                              text: '¥${formatMoney(income)}',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.income,
                                fontFeatures: tabularNumbers,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: '本月结余 ',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                            TextSpan(
                              text: '¥${formatMoney(balance)}',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                                fontFeatures: tabularNumbers,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 56, 32, 32),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.receipt_long_outlined,
                    size: 28,
                    color: AppColors.inkTertiary,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '还没有记账，点击 + 记一笔',
                  style: TextStyle(
                    fontSize: 14.5,
                    color: AppColors.inkSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        for (final group in groups.entries) ...[
          _buildDayHeader(group.key, group.value),
          AppSectionCard(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            radius: 12,
            child: Column(
              children: [
                for (var i = 0; i < group.value.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 0.5, thickness: 0.5, indent: 58),
                  _buildTransactionTile(group.value[i]),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// 月份切换的紧凑圆形箭头按钮。
  Widget _monthNavCircle({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) => Tooltip(
    message: tooltip,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Container(
        width: 24,
        height: 24,
        decoration: const BoxDecoration(
          color: AppColors.surfaceMuted,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 17, color: AppColors.inkSecondary),
      ),
    ),
  );

  /// 构建单个日期分组头，展示友好日期与当日收支摘要。
  Widget _buildDayHeader(String isoDate, List<Map<String, Object?>> items) {
    final date = DateTime.parse(isoDate);
    final dayExpense = items
        .where((r) => r['type'] == 'expense')
        .fold<int>(0, (sum, r) => sum + (r['amount_cents'] as int));
    final dayIncome = items
        .where((r) => r['type'] == 'income')
        .fold<int>(0, (sum, r) => sum + (r['amount_cents'] as int));
    final summaryParts = <String>[
      if (dayExpense > 0) '支 ¥${formatMoney(dayExpense)}',
      if (dayIncome > 0) '收 ¥${formatMoney(dayIncome)}',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 5),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatGroupDate(date),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                summaryParts.join('  '),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.inkTertiary,
                  fontFeatures: tabularNumbers,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建单条流水的左滑编辑/删除与紧凑展示行。
  Widget _buildTransactionTile(Map<String, Object?> row) {
    final isExpense = row['type'] == 'expense';
    final noteText = row['note'] as String;
    return Slidable(
      key: ValueKey(row['id']),
      endActionPane: ActionPane(
        motion: const ScrollMotion(),
        extentRatio: 0.42,
        children: [
          SlidableAction(
            onPressed: (_) => _directEdit(row),
            backgroundColor: const Color(0xFF4B5563),
            foregroundColor: Colors.white,
            icon: Icons.edit_outlined,
            label: '编辑',
          ),
          SlidableAction(
            onPressed: (_) => remove(row),
            backgroundColor: AppColors.expense,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline,
            label: '删除',
          ),
        ],
      ),
      child: Material(
        color: AppColors.surface,
        child: InkWell(
          onTap: () => edit(row),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: Color(row['color'] as int),
                      child: categoryIcon(row, color: Colors.white, size: 18),
                    ),
                    if (isPureAutoEntry(row))
                      Positioned(
                        right: -3,
                        top: -3,
                        child: Container(
                          padding: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.border,
                              width: 0.8,
                            ),
                          ),
                          child: const Icon(
                            Icons.alarm,
                            size: 11,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        row['category_name'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.ink,
                        ),
                      ),
                      if (noteText.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          noteText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${isExpense ? '-' : '+'}¥${formatMoney(row['amount_cents'] as int)}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabularNumbers,
                    color: isExpense ? AppColors.expense : AppColors.income,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 构建「我的」设置页，使用清晰的分组卡片承载四项入口。
  Widget _buildMineBody() => ListView(
    padding: const EdgeInsets.symmetric(vertical: 14),
    children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(18, 2, 18, 8),
        child: Text(
          '账本管理',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: AppColors.inkSecondary,
          ),
        ),
      ),
      AppSectionCard(
        child: Column(
          children: [
            _mineItem(
              icon: Icons.category_outlined,
              iconColor: const Color(0xFF3B82F6),
              iconBg: const Color(0xFFEFF6FF),
              title: '分类管理',
              subtitle: '自定义收支图标、颜色与显示顺序',
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CategoriesPage(ledger: widget.ledger),
                  ),
                );
                await refresh();
              },
            ),
            const Divider(height: 1, indent: 64),
            _mineItem(
              icon: Icons.alarm,
              iconColor: const Color(0xFFD97706),
              iconBg: const Color(0xFFFEF3C7),
              title: '自动记账管理',
              subtitle: '查看、暂停、恢复或编辑周期规则',
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RulesPage(ledger: widget.ledger),
                  ),
                );
                await refresh();
              },
            ),
          ],
        ),
      ),
      const Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, 8),
        child: Text(
          '数据与备份',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: AppColors.inkSecondary,
          ),
        ),
      ),
      AppSectionCard(
        child: Column(
          children: [
            _mineItem(
              icon: Icons.ios_share,
              iconColor: AppColors.income,
              iconBg: AppColors.incomeSoft,
              title: '导出数据',
              subtitle: '按时间范围打包为 ZIP 保存或分享',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BackupPage(ledger: widget.ledger),
                ),
              ),
            ),
            const Divider(height: 1, indent: 64),
            _mineItem(
              icon: Icons.file_download_outlined,
              iconColor: const Color(0xFF7C3AED),
              iconBg: const Color(0xFFF3E8FF),
              title: '导入数据',
              subtitle: '合并流水记录或从全量备份完整恢复',
              onTap: () async {
                await importBackup(context, widget.ledger);
                await refresh();
              },
            ),
          ],
        ),
      ),
    ],
  );

  Widget _mineItem({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
    leading: Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: iconBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: iconColor, size: 20),
    ),
    title: Text(
      title,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w500,
        color: AppColors.ink,
      ),
    ),
    subtitle: Text(
      subtitle,
      style: const TextStyle(fontSize: 12, color: AppColors.inkSecondary),
    ),
    trailing: const Icon(Icons.chevron_right, color: AppColors.inkTertiary),
    onTap: onTap,
  );
}

/// 单条流水详情页，展示完整收支信息，底部提供编辑与删除入口。
class EntryDetailPage extends StatefulWidget {
  const EntryDetailPage({super.key, required this.ledger, required this.row});
  final Ledger ledger;
  final Map<String, Object?> row;

  @override
  State<EntryDetailPage> createState() => _EntryDetailPageState();
}

class _EntryDetailPageState extends State<EntryDetailPage> {
  late Map<String, Object?> row;

  @override
  void initState() {
    super.initState();
    row = widget.row;
  }

  /// 跳转编辑页，保存后刷新当前详情展示。
  Future<void> _openEdit() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final saved = await Navigator.push<bool>(
      context,
      slidePageRoute<bool>(EntryPage(ledger: widget.ledger, row: row)),
    );
    if (saved != true || !mounted) return;
    final latest = await widget.ledger.entryById(row['id'] as String);
    if (!mounted) return;
    if (latest == null) {
      Navigator.pop(context);
      return;
    }
    setState(() => row = latest);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已保存'), duration: Duration(seconds: 2)),
    );
  }

  /// 删除当前流水并将原数据返回给上一页以支持短暂撤销。
  Future<void> _delete() async {
    final original = await widget.ledger.deleteEntry(row['id'] as String);
    if (mounted) Navigator.pop(context, original);
  }

  String _formatDetailDate(DateTime date) {
    final hm =
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return '${date.year}年${date.month}月${date.day}日 $hm';
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = row['type'] == 'expense';
    final occurred = DateTime.parse(row['occurred_local'] as String);
    final noteText = (row['note'] as String).trim();
    return Scaffold(
      appBar: AppBar(
        title: const Text('详情'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          Material(
            color: AppColors.surface,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: Color(row['color'] as int),
                        child: categoryIcon(row, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          row['category_name'] as String,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${isExpense ? '-' : '+'}¥${formatMoney(row['amount_cents'] as int)}',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                          fontFeatures: tabularNumbers,
                          color: isExpense
                              ? AppColors.expense
                              : AppColors.income,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, indent: 18, endIndent: 18),
                _detailRow('收支类型', isExpense ? '支出' : '收入'),
                _detailRow('日期', _formatDetailDate(occurred)),
                _detailRow('来源', formatEntrySource(row)),
                if (noteText.isNotEmpty) _detailRow('备注', noteText),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Material(
        color: AppColors.surface,
        child: SafeArea(
          top: false,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              border: Border(
                top: BorderSide(color: AppColors.border, width: 0.8),
              ),
            ),
            child: SizedBox(
              height: 54,
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: _openEdit,
                      child: const Center(
                        child: Text(
                          '编辑',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(width: 0.8, height: 22, color: AppColors.border),
                  Expanded(
                    child: InkWell(
                      onTap: _delete,
                      child: const Center(
                        child: Text(
                          '删除',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: AppColors.expense,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 13, 18, 13),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 76,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14.5,
              color: AppColors.inkSecondary,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 14.5,
              color: AppColors.ink,
              fontFeatures: tabularNumbers,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

/// 新增或编辑一笔流水，使用整数分进行计算。
class EntryPage extends StatefulWidget {
  const EntryPage({super.key, required this.ledger, this.row});
  final Ledger ledger;
  final Map<String, Object?>? row;
  @override
  State<EntryPage> createState() => _EntryPageState();
}

class _EntryPageState extends State<EntryPage> {
  late String type;
  late DateTime date;
  String expression = '';
  String? category;
  List<Map<String, Object?>> categories = [];
  final note = TextEditingController();
  bool saving = false;
  int _amountPulse = 0;

  int? get _evaluatedCents {
    if (expression.isEmpty) return null;
    try {
      return parseMoneyExpression(expression);
    } on FormatException {
      return null;
    }
  }

  bool get _hasOperator =>
      expression.contains('+') ||
      (expression.length > 1 && expression.substring(1).contains('-'));

  bool get canSave => category != null && !saving && _evaluatedCents != null;

  @override
  void initState() {
    super.initState();
    final row = widget.row;
    type = row?['type'] as String? ?? 'expense';
    date = row == null
        ? DateTime.now()
        : DateTime.parse(row['occurred_local'] as String);
    if (row != null) {
      expression = formatMoney(row['amount_cents'] as int);
      note.text = row['note'] as String;
      category = row['category_id'] as String;
    }
    load();
  }

  Future<void> load() async {
    final requestedType = type;
    final result = await widget.ledger.categories(
      requestedType,
      includeHidden: widget.row != null,
    );
    if (mounted && type == requestedType) {
      setState(() {
        categories = result;
        if (!result.any((c) => c['id'] == category)) {
          category = result.isEmpty ? null : result.first['id'] as String;
        }
      });
    }
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> save(bool again) async {
    if (!canSave) return;
    setState(() => saving = true);
    try {
      final cents = parseMoneyExpression(expression);
      if (category == null) throw const FormatException('请选择分类');
      await widget.ledger.saveEntry(
        id: widget.row?['id'] as String?,
        type: type,
        cents: cents,
        categoryId: category!,
        note: note.text,
        occurred: date,
      );
      if (!mounted) return;
      if (again && widget.row == null) {
        setState(() {
          expression = '';
          note.clear();
        });
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('已保存，继续记下一笔'),
            duration: Duration(seconds: 2),
          ),
        );
      } else {
        Navigator.pop(context, true);
      }
    } on FormatException catch (error) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } on ArgumentError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${error.message}')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> chooseDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showAppDatePicker(
      context,
      initialDate: date,
      includeTime: true,
      title: '选择记账时间',
    );
    if (picked == null || !mounted) return;
    setState(() => date = picked);
  }

  /// 处理自定义数字键盘输入，避免重复小数点、超过两位小数及非法连续运算符。
  void press(String key) {
    KeypadFeedback.tap(kind: key == '⌫' ? 'delete' : 'digit');
    setState(() {
      _amountPulse++;
      if (key == '⌫') {
        if (expression.isNotEmpty) {
          expression = expression.substring(0, expression.length - 1);
        }
        return;
      }
      if (key == '+' || key == '-') {
        if (expression.isEmpty) return;
        final last = expression[expression.length - 1];
        if (last == '+' || last == '-' || last == '.') {
          expression = '${expression.substring(0, expression.length - 1)}$key';
        } else {
          expression += key;
        }
        return;
      }
      final splitAt = expression.lastIndexOf(RegExp(r'[+-]'));
      final segment = splitAt == -1
          ? expression
          : expression.substring(splitAt + 1);
      if (key == '.') {
        if (segment.contains('.')) return;
        expression += segment.isEmpty ? '0.' : '.';
        return;
      }
      final dotIndex = segment.indexOf('.');
      if (dotIndex != -1 && segment.length - dotIndex > 2) {
        return;
      }
      if (segment == '0') {
        if (key == '0') return;
        expression = '${expression.substring(0, expression.length - 1)}$key';
        return;
      }
      expression += key;
    });
  }

  @override
  Widget build(BuildContext context) {
    final accent = type == 'expense' ? AppColors.expense : AppColors.income;
    final disabledAccent = type == 'expense'
        ? AppColors.expenseDisabled
        : AppColors.incomeDisabled;
    final preview = _hasOperator ? _evaluatedCents : null;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
        title: AppSegmentedPill<String>(
          items: const [('expense', '支出'), ('income', '收入')],
          selected: type,
          itemPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          onSelected: (value) {
            if (value == type) return;
            FocusScope.of(context).unfocus();
            setState(() {
              type = value;
              category = null;
              categories = [];
            });
            load();
          },
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                itemCount: categories.length + 1,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 4,
                  childAspectRatio: 0.82,
                ),
                itemBuilder: (_, index) {
                  if (index == categories.length) {
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () async {
                        FocusScope.of(context).unfocus();
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CategoriesPage(
                              ledger: widget.ledger,
                              initialType: type,
                            ),
                          ),
                        );
                        await load();
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.border,
                                width: 1,
                              ),
                            ),
                            child: const Icon(
                              Icons.settings_outlined,
                              color: AppColors.inkSecondary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            '设置',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  final c = categories[index];
                  final selected = c['id'] == category;
                  final categoryColor = Color(c['color'] as int);
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      FocusScope.of(context).unfocus();
                      HapticFeedback.selectionClick();
                      setState(() => category = c['id'] as String);
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          curve: Curves.easeOutCubic,
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: selected
                                ? categoryColor
                                : AppColors.surface,
                            shape: BoxShape.circle,
                            border: selected
                                ? null
                                : Border.all(
                                    color: AppColors.border,
                                    width: 0.8,
                                  ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: categoryColor.withValues(
                                        alpha: 0.28,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: categoryIcon(
                            c,
                            color: selected ? Colors.white : AppColors.ink,
                            size: 21,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c['name'] as String,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: selected
                                ? AppColors.ink
                                : AppColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(
                  top: BorderSide(color: AppColors.border, width: 0.8),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x0A000000),
                    blurRadius: 10,
                    offset: Offset(0, -2),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 14, 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: note,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: AppColors.ink,
                            ),
                            decoration: const InputDecoration(
                              isDense: true,
                              hintText: '添加备注',
                              hintStyle: TextStyle(
                                color: AppColors.inkTertiary,
                                fontSize: 14,
                              ),
                              prefixIcon: Icon(
                                Icons.edit_note_rounded,
                                size: 20,
                                color: AppColors.inkTertiary,
                              ),
                              prefixIconConstraints: BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                              contentPadding: EdgeInsets.symmetric(vertical: 8),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TweenAnimationBuilder<double>(
                                key: ValueKey(_amountPulse),
                                tween: Tween<double>(
                                  begin: _amountPulse == 0 ? 1.0 : 1.06,
                                  end: 1.0,
                                ),
                                duration: const Duration(milliseconds: 110),
                                curve: Curves.easeOutCubic,
                                builder: (context, scale, child) =>
                                    Transform.scale(
                                      scale: scale,
                                      alignment: Alignment.centerRight,
                                      child: child,
                                    ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    expression.isEmpty
                                        ? '¥0.00'
                                        : '¥$expression',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: tabularNumbers,
                                      color: expression.isEmpty
                                          ? AppColors.inkTertiary
                                          : accent,
                                    ),
                                  ),
                                ),
                              ),
                              if (preview != null)
                                Text(
                                  '= ¥${formatMoney(preview)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.inkSecondary,
                                    fontFeatures: tabularNumbers,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Row(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: chooseDate,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceMuted,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 14,
                                  color: AppColors.inkSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  formatEntryDateTime(date),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.ink,
                                    fontFeatures: tabularNumbers,
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: AppColors.inkSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (MediaQuery.viewInsetsOf(context).bottom == 0)
                    for (final row in [
                      ['1', '2', '3', '⌫'],
                      ['4', '5', '6', '-'],
                      ['7', '8', '9', '+'],
                      ['.', '0', widget.row == null ? '再记' : '清空', '完成'],
                    ])
                      Row(
                        children: [
                          for (final key in row)
                            Expanded(
                              child: _KeypadKey(
                                label: key,
                                backgroundColor: key == '完成'
                                    ? accent
                                    : (key == '⌫' ||
                                          key == '-' ||
                                          key == '+' ||
                                          key == '再记' ||
                                          key == '清空')
                                    ? const Color(0xFFF8F9FB)
                                    : AppColors.surface,
                                disabledBackgroundColor: key == '完成'
                                    ? disabledAccent
                                    : const Color(0xFFF5F6F8),
                                textColor: key == '完成'
                                    ? Colors.white
                                    : (key == '再记' && !canSave)
                                    ? AppColors.inkTertiary
                                    : AppColors.ink,
                                fontSize:
                                    (key == '完成' ||
                                        key == '再记' ||
                                        key == '清空')
                                    ? 16
                                    : 20,
                                fontWeight: (key == '完成' || key == '再记')
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                onLongPress: key == '⌫'
                                    ? () {
                                        KeypadFeedback.tap(kind: 'delete');
                                        setState(() {
                                          _amountPulse++;
                                          expression = '';
                                        });
                                      }
                                    : null,
                                onPressed:
                                    (key == '完成' || key == '再记') && !canSave
                                    ? null
                                    : () {
                                        if (key == '完成') {
                                          KeypadFeedback.tap(kind: 'confirm');
                                          save(false);
                                        } else if (key == '再记') {
                                          KeypadFeedback.tap(kind: 'confirm');
                                          save(true);
                                        } else if (key == '清空') {
                                          KeypadFeedback.tap(kind: 'delete');
                                          setState(() {
                                            _amountPulse++;
                                            expression = '';
                                          });
                                        } else {
                                          press(key);
                                        }
                                      },
                              ),
                            ),
                        ],
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 带即刻按压缩放与色彩按压态动效的金额键盘按键。
class _KeypadKey extends StatefulWidget {
  const _KeypadKey({
    required this.label,
    required this.backgroundColor,
    required this.disabledBackgroundColor,
    required this.textColor,
    required this.fontSize,
    required this.fontWeight,
    required this.onPressed,
    this.onLongPress,
  });

  final String label;
  final Color backgroundColor;
  final Color disabledBackgroundColor;
  final Color textColor;
  final double fontSize;
  final FontWeight fontWeight;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  @override
  State<_KeypadKey> createState() => _KeypadKeyState();
}

class _KeypadKeyState extends State<_KeypadKey> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (widget.onPressed == null && value) return;
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final activeBg = _pressed
        ? Color.alphaBlend(
            const Color(0x16000000),
            widget.backgroundColor,
          )
        : widget.backgroundColor;
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: SizedBox(
        height: 50,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            shape: const RoundedRectangleBorder(),
            side: const BorderSide(color: AppColors.border, width: 0.5),
            backgroundColor: activeBg,
            disabledBackgroundColor: widget.disabledBackgroundColor,
            overlayColor: widget.label == '完成'
                ? const Color(0x22FFFFFF)
                : const Color(0x14000000),
          ),
          onLongPress: widget.onLongPress,
          onPressed: widget.onPressed,
          child: AnimatedScale(
            scale: _pressed ? 0.88 : 1.0,
            duration: const Duration(milliseconds: 65),
            curve: Curves.easeOutCubic,
            child: Text(
              widget.label,
              style: TextStyle(
                color: widget.textColor,
                fontSize: widget.fontSize,
                fontWeight: widget.fontWeight,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 查看、新建、编辑、暂停、恢复和删除自动记账规则。
class RulesPage extends StatefulWidget {
  const RulesPage({super.key, required this.ledger});
  final Ledger ledger;
  @override
  State<RulesPage> createState() => _RulesPageState();
}

class _RulesPageState extends State<RulesPage> {
  List<Map<String, Object?>> rules = [];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final result = await widget.ledger.rules();
    if (mounted) setState(() => rules = result);
  }

  Future<void> _openEditor([Map<String, Object?>? rule]) async {
    final changed = await Navigator.push<bool>(
      context,
      slidePageRoute<bool>(RuleEditor(ledger: widget.ledger, rule: rule)),
    );
    await load();
    if (changed == true && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(rule == null ? '已创建自动记账' : '已保存规则'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('自动记账管理'),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1),
      ),
      actions: [
        IconButton(
          tooltip: '新建自动记账',
          onPressed: () => _openEditor(),
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: rules.isEmpty
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.alarm_off_outlined,
                    size: 28,
                    color: AppColors.inkTertiary,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  '暂无自动记账',
                  style: TextStyle(
                    fontSize: 15,
                    color: AppColors.inkSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '长按首页 + 或点击下方按钮即可新建',
                  style: TextStyle(fontSize: 12.5, color: AppColors.inkTertiary),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('新建自动记账'),
                ),
              ],
            ),
          )
        : ListView.separated(
            padding: const EdgeInsets.all(14),
            itemCount: rules.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final rule = rules[index];
              final isExpense = rule['type'] == 'expense';
              final state = rule['state'] as String;
              final (stateLabel, stateColor, stateBg) = switch (state) {
                'active' => ('运行中', AppColors.income, AppColors.incomeSoft),
                'paused' => ('已暂停', AppColors.warning, AppColors.warningSoft),
                _ => ('已结束', AppColors.inkSecondary, AppColors.surfaceMuted),
              };
              final anchor = DateTime.parse(rule['anchor_local'] as String);
              final ruleUnit = RecurrenceUnit.values.byName(
                rule['unit'] as String,
              );
              final ruleInterval = rule['interval_count'] as int;
              final mode = MonthDayMode.values.byName(
                (rule['month_day_mode'] as String?) ?? 'exact',
              );
              final dom = rule['day_of_month'] as int?;
              final moy = rule['month_of_year'] as int?;
              final end = rule['end_date'] == null
                  ? null
                  : DateTime.parse(rule['end_date'] as String);
              final nextDue = state == 'ended'
                  ? null
                  : nextValidOccurrence(
                      anchor,
                      ruleUnit,
                      ruleInterval,
                      (rule['next_index'] as int) -
                          (rule['anchor_index'] as int),
                      monthDayMode: mode,
                      dayOfMonth: dom,
                      monthOfYear: moy,
                      endDate: end,
                    );
              final scheduleText = describeRecurrence(
                unit: ruleUnit,
                interval: ruleInterval,
                anchor: anchor,
                monthDayMode: mode,
                dayOfMonth: dom,
                monthOfYear: moy,
              );
              final nextText = nextDue == null
                  ? '已结束'
                  : '下次 ${nextDue.toString().substring(0, 16)}';
              return AppSectionCard(
                margin: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                  onTap: () => _openEditor(rule),
                  leading: CircleAvatar(
                    radius: 20,
                    backgroundColor: Color(rule['color'] as int? ?? 0xff777777),
                    child: rule['icon_key'] != null
                        ? categoryIcon(rule, color: Colors.white, size: 20)
                        : const Icon(Icons.alarm, color: Colors.white, size: 20),
                  ),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${rule['category_name']}  ¥${formatMoney(rule['amount_cents'] as int)}',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            fontFeatures: tabularNumbers,
                            color: isExpense
                                ? AppColors.ink
                                : AppColors.income,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: stateBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          stateLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: stateColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '$scheduleText · $nextText${rule['end_date'] == null ? ' · 长期有效' : ' · 至 ${(rule['end_date'] as String).substring(0, 10)}'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'delete') {
                        await widget.ledger.deleteRule(rule['id'] as String);
                      } else {
                        await widget.ledger.setRulePaused(
                          rule['id'] as String,
                          action == 'pause',
                        );
                      }
                      await load();
                    },
                    itemBuilder: (_) => [
                      if (state == 'active')
                        const PopupMenuItem(value: 'pause', child: Text('暂停')),
                      if (state == 'paused')
                        const PopupMenuItem(value: 'resume', child: Text('恢复')),
                      const PopupMenuItem(value: 'delete', child: Text('删除规则')),
                    ],
                  ),
                ),
              );
            },
          ),
  );
}
