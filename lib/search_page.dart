import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'categories.dart';
import 'data/ledger.dart';
import 'date_picker.dart';
import 'domain/money.dart';
import 'ui_theme.dart';

/// 按备注和多种条件组合检索历史流水。
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.ledger, required this.onEdit});
  final Ledger ledger;
  final Future<void> Function(Map<String, Object?>) onEdit;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final keyword = TextEditingController();
  final minimum = TextEditingController();
  final maximum = TextEditingController();
  String? category;
  DateTimeRange? dates;
  List<Map<String, Object?>> categories = [], rows = [];
  int revision = 0;
  Timer? _debounce;

  int get _activeFilterCount =>
      (category != null ? 1 : 0) +
      (dates != null ? 1 : 0) +
      (minimum.text.trim().isNotEmpty || maximum.text.trim().isNotEmpty ? 1 : 0);

  @override
  void initState() {
    super.initState();
    init();
  }

  Future<void> init() async {
    final all = [
      ...await widget.ledger.categories('expense', includeHidden: true),
      ...await widget.ledger.categories('income', includeHidden: true),
    ];
    if (mounted) setState(() => categories = all);
    await search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    keyword.dispose();
    minimum.dispose();
    maximum.dispose();
    super.dispose();
  }

  int? amount(String text) {
    if (text.trim().isEmpty) return null;
    if (RegExp(r'^0+(?:\.0{1,2})?$').hasMatch(text.trim())) return 0;
    if (!RegExp(r'^\d+(?:\.\d{1,2})?$').hasMatch(text.trim())) {
      throw const FormatException('请输入有效金额，最多两位小数');
    }
    return parseMoneyExpression(text.trim());
  }

  Future<void> search() async {
    _debounce?.cancel();
    try {
      final min = amount(minimum.text), max = amount(maximum.text);
      if (min != null && max != null && min > max) {
        throw const FormatException('最低金额不能大于最高金额');
      }
      final token = ++revision;
      final result = await widget.ledger.searchEntries(
        keyword: keyword.text.trim(),
        categoryId: category,
        start: dates?.start,
        end: dates?.end,
        minCents: min,
        maxCents: max,
      );
      if (mounted && token == revision) setState(() => rows = result);
    } on FormatException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  /// 输入备注时做轻度防抖搜索，无需每次手动点击确认。
  void _onKeywordChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), search);
  }

  Future<void> chooseDates() async {
    final now = DateTime.now();
    final result = await showAppDateRangePicker(
      context,
      initialRange:
          dates ??
          DateTimeRange(start: DateTime(now.year, now.month), end: now),
      title: '筛选日期范围',
    );
    if (result != null && mounted) setState(() => dates = result);
  }

  @override
  Widget build(BuildContext context) {
    final totalExpense = rows
        .where((r) => r['type'] == 'expense')
        .fold<int>(0, (s, r) => s + (r['amount_cents'] as int));
    final totalIncome = rows
        .where((r) => r['type'] == 'income')
        .fold<int>(0, (s, r) => s + (r['amount_cents'] as int));
    final filterCount = _activeFilterCount;
    return Scaffold(
      appBar: AppBar(
        title: const Text('搜索账单'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: TextField(
              controller: keyword,
              onChanged: _onKeywordChanged,
              onSubmitted: (_) => search(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: '搜索备注',
                hintStyle: const TextStyle(color: AppColors.inkTertiary),
                filled: true,
                fillColor: AppColors.surfaceMuted,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  size: 20,
                  color: AppColors.inkSecondary,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (keyword.text.isNotEmpty)
                      IconButton(
                        tooltip: '清空搜索词',
                        onPressed: () {
                          keyword.clear();
                          setState(() {});
                          search();
                        },
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    IconButton(
                      tooltip: '执行搜索',
                      onPressed: search,
                      icon: const Icon(
                        Icons.arrow_forward,
                        size: 20,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Material(
            color: AppColors.surface,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                title: Row(
                  children: [
                    const Text(
                      '筛选条件',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.ink,
                      ),
                    ),
                    if (filterCount > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.ink,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '已选 $filterCount 项',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: const InputDecoration(
                      labelText: '分类',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('全部分类')),
                      for (final c in categories)
                        DropdownMenuItem(
                          value: c['id'] as String,
                          child: Text(
                            '${c['name']}（${c['type'] == 'expense' ? '支出' : '收入'}${c['hidden'] == 1 ? '，已删除' : ''}）',
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => category = value),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: minimum,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: '最低金额（元）',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: maximum,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: '最高金额（元）',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      dates == null
                          ? '全部日期'
                          : '${dates!.start.toIso8601String().substring(0, 10)} 至 ${dates!.end.toIso8601String().substring(0, 10)}',
                      style: const TextStyle(fontSize: 14),
                    ),
                    onTap: chooseDates,
                    trailing: dates == null
                        ? const Icon(Icons.calendar_today, size: 18)
                        : IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () => setState(() => dates = null),
                          ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () {
                          setState(() {
                            category = null;
                            dates = null;
                            minimum.clear();
                            maximum.clear();
                          });
                          search();
                        },
                        child: const Text('清除筛选'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(onPressed: search, child: const Text('应用')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Text(
                  '共 ${rows.length} 条',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkSecondary,
                  ),
                ),
                const Spacer(),
                if (rows.isNotEmpty)
                  Text(
                    [
                      if (totalExpense > 0) '支 ¥${formatMoney(totalExpense)}',
                      if (totalIncome > 0) '收 ¥${formatMoney(totalIncome)}',
                    ].join('  '),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.inkTertiary,
                      fontFeatures: tabularNumbers,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.search_off_rounded,
                          size: 36,
                          color: AppColors.inkTertiary,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          '没有匹配的流水',
                          style: TextStyle(
                            fontSize: 14.5,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      AppSectionCard(
                        child: Column(
                          children: [
                            for (var i = 0; i < rows.length; i++) ...[
                              if (i > 0) const Divider(height: 1, indent: 68),
                              _buildResultTile(rows[i]),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultTile(Map<String, Object?> row) {
    final isExpense = row['type'] == 'expense';
    final noteText = row['note'] as String;
    final dateText = (row['occurred_local'] as String).substring(0, 10);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: CircleAvatar(
        radius: 19,
        backgroundColor: Color(row['color'] as int),
        child: categoryIcon(row, color: Colors.white, size: 19),
      ),
      title: Text(
        row['category_name'] as String,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.ink,
        ),
      ),
      subtitle: Text(
        noteText.isEmpty ? dateText : '$dateText  $noteText',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, color: AppColors.inkSecondary),
      ),
      trailing: Text(
        '${isExpense ? '-' : '+'}¥${formatMoney(row['amount_cents'] as int)}',
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          fontFeatures: tabularNumbers,
          color: isExpense ? AppColors.expense : AppColors.income,
        ),
      ),
      onTap: () async {
        await widget.onEdit(row);
        await search();
      },
    );
  }
}
