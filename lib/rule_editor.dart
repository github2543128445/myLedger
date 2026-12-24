import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'categories.dart';
import 'data/ledger.dart';
import 'date_picker.dart';
import 'domain/money.dart';
import 'domain/recurrence.dart';
import 'ui_theme.dart';

const _shortWeekdays = ['一', '二', '三', '四', '五', '六', '日'];

/// 新建或编辑自动记账规则的统一设置页。
class RuleEditor extends StatefulWidget {
  const RuleEditor({super.key, required this.ledger, this.rule});
  final Ledger ledger;
  final Map<String, Object?>? rule;

  @override
  State<RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<RuleEditor> {
  late String type;
  String? category;
  late RecurrenceUnit unit;
  late int intervalCount;
  late int weekday;
  late MonthDayMode monthDayMode;
  late int dayOfMonth;
  late int monthOfYear;
  late DateTime startDate;
  DateTime? endDate;
  late final TextEditingController amount;
  late final TextEditingController note;
  List<Map<String, Object?>> categories = [];
  bool recordImmediately = false;
  bool saving = false;

  // 编辑模式下记录原始周期参数，未改周期时保留原锚点。
  DateTime? _originalAnchor;
  RecurrenceUnit? _originalUnit;
  int? _originalInterval;
  MonthDayMode? _originalMode;
  int? _originalDayOfMonth;
  int? _originalMonthOfYear;

  bool get _isEditing => widget.rule != null;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    final now = DateTime.now();
    if (r == null) {
      type = 'expense';
      unit = RecurrenceUnit.month;
      intervalCount = 1;
      startDate = DateTime(now.year, now.month, now.day, now.hour, now.minute);
      weekday = startDate.weekday;
      monthDayMode = MonthDayMode.exact;
      dayOfMonth = startDate.day;
      monthOfYear = startDate.month;
      endDate = null;
      amount = TextEditingController();
      note = TextEditingController();
    } else {
      type = r['type'] as String;
      category = r['category_id'] as String;
      unit = RecurrenceUnit.values.byName(r['unit'] as String);
      intervalCount = r['interval_count'] as int;
      final anchor = DateTime.parse(r['anchor_local'] as String);
      startDate = anchor;
      weekday = anchor.weekday;
      monthDayMode = MonthDayMode.values.byName(
        (r['month_day_mode'] as String?) ?? 'exact',
      );
      dayOfMonth = (r['day_of_month'] as int?) ?? anchor.day;
      monthOfYear = (r['month_of_year'] as int?) ?? anchor.month;
      endDate = r['end_date'] == null
          ? null
          : DateTime.parse(r['end_date'] as String);
      amount = TextEditingController(
        text: formatMoney(r['amount_cents'] as int),
      );
      note = TextEditingController(text: r['note'] as String);

      _originalAnchor = anchor;
      _originalUnit = unit;
      _originalInterval = intervalCount;
      _originalMode = monthDayMode;
      _originalDayOfMonth = r['day_of_month'] as int?;
      _originalMonthOfYear = r['month_of_year'] as int?;
    }
    loadCategories();
  }

  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> loadCategories() async {
    final requestedType = type;
    final result = await widget.ledger.categories(
      requestedType,
      includeHidden: _isEditing,
    );
    if (mounted && type == requestedType) {
      setState(() {
        categories = result;
        if (!result.any((r) => r['id'] == category)) {
          category = result.isEmpty ? null : result.first['id'] as String;
        }
      });
    }
  }

  bool get _scheduleChanged {
    if (!_isEditing) return true;
    final resolvedMode = unit == RecurrenceUnit.month
        ? monthDayMode
        : MonthDayMode.exact;
    final resolvedDay = switch (unit) {
      RecurrenceUnit.month =>
        resolvedMode == MonthDayMode.exact ? dayOfMonth : null,
      RecurrenceUnit.year => dayOfMonth,
      _ => null,
    };
    final resolvedMonth = unit == RecurrenceUnit.year ? monthOfYear : null;
    return _originalAnchor != startDate ||
        _originalUnit != unit ||
        _originalInterval != intervalCount ||
        _originalMode != resolvedMode ||
        _originalDayOfMonth != resolvedDay ||
        _originalMonthOfYear != resolvedMonth ||
        (unit == RecurrenceUnit.week && _originalAnchor?.weekday != weekday);
  }

  /// 计算保存时生效的锚点时间；编辑模式下若改动周期，自动推进至未来首个合法期次。
  DateTime _computeEffectiveAnchor(DateTime now) {
    if (_isEditing && !_scheduleChanged) {
      return _originalAnchor!;
    }
    var effectiveStart = startDate;
    if (_isEditing && !effectiveStart.isAfter(now)) {
      effectiveStart = DateTime(
        now.year,
        now.month,
        now.day,
        startDate.hour,
        startDate.minute,
      );
      if (!effectiveStart.isAfter(now)) {
        effectiveStart = effectiveStart.add(const Duration(days: 1));
      }
    }
    var aligned = alignRuleAnchor(
      start: effectiveStart,
      unit: unit,
      weekday: weekday,
      monthDayMode: monthDayMode,
      dayOfMonth: dayOfMonth,
      monthOfYear: monthOfYear,
    );
    if (_isEditing && !aligned.isAfter(now)) {
      var step = 1;
      while (step < 48) {
        final next = recurrenceSlotAt(
          aligned,
          unit,
          intervalCount,
          step,
          monthDayMode: monthDayMode,
          dayOfMonth: dayOfMonth,
          monthOfYear: monthOfYear,
        );
        if (next != null && next.isAfter(now)) {
          aligned = next;
          break;
        }
        step++;
      }
    }
    return aligned;
  }

  Future<void> _chooseStartDate() async {
    FocusScope.of(context).unfocus();
    final picked = await showAppDatePicker(
      context,
      initialDate: startDate,
      includeTime: true,
      title: '选择开始日期与时间',
    );
    if (picked == null || !mounted) return;
    setState(() {
      startDate = picked;
      if (!_isEditing) {
        weekday = picked.weekday;
      }
    });
  }

  Future<void> _chooseEndDate() async {
    FocusScope.of(context).unfocus();
    final anchor = _computeEffectiveAnchor(DateTime.now());
    final first = DateTime(anchor.year, anchor.month, anchor.day);
    final picked = await showAppDatePicker(
      context,
      initialDate: endDate != null && !endDate!.isBefore(first)
          ? endDate!
          : first,
      firstDate: first,
      title: '选择结束日期',
    );
    if (picked != null && mounted) {
      setState(() => endDate = DateTime(picked.year, picked.month, picked.day));
    }
  }

  Future<void> _chooseDayOfMonth() async {
    FocusScope.of(context).unfocus();
    final picked = await showDayOfMonthPicker(
      context,
      initialDay: dayOfMonth,
    );
    if (picked != null && mounted) {
      setState(() => dayOfMonth = picked);
    }
  }

  Future<void> _chooseMonthDay() async {
    FocusScope.of(context).unfocus();
    final picked = await showMonthDayPicker(
      context,
      initialMonth: monthOfYear,
      initialDay: dayOfMonth,
    );
    if (picked != null && mounted) {
      setState(() {
        monthOfYear = picked.$1;
        dayOfMonth = picked.$2;
      });
    }
  }

  Future<void> _inputIntervalManually() async {
    final controller = TextEditingController(text: '$intervalCount');
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('设置周期间隔'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '输入正整数',
            suffixText: _unitLabel(unit),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              final n = int.tryParse(controller.text.trim());
              if (n != null && n > 0 && n <= 365) {
                Navigator.pop(context, n);
              }
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result != null && mounted) {
      setState(() => intervalCount = result);
    }
  }

  Future<void> save() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final cents = parseMoneyExpression(amount.text.trim());
      if (category == null) throw const FormatException('请先添加该类型的分类');
      final now = DateTime.now();
      final effectiveAnchor = _computeEffectiveAnchor(now);
      final resolvedMode = unit == RecurrenceUnit.month
          ? monthDayMode
          : MonthDayMode.exact;
      final resolvedDay = switch (unit) {
        RecurrenceUnit.month =>
          resolvedMode == MonthDayMode.exact ? dayOfMonth : null,
        RecurrenceUnit.year => dayOfMonth,
        _ => null,
      };
      final resolvedMonth = unit == RecurrenceUnit.year ? monthOfYear : null;

      if (_isEditing) {
        await widget.ledger.updateRule(
          id: widget.rule!['id'] as String,
          type: type,
          cents: cents,
          categoryId: category!,
          note: note.text.trim(),
          anchor: effectiveAnchor,
          unit: unit,
          interval: intervalCount,
          monthDayMode: resolvedMode,
          dayOfMonth: resolvedDay,
          monthOfYear: resolvedMonth,
          endDate: endDate,
          now: now,
        );
      } else {
        await widget.ledger.createRule(
          type: type,
          cents: cents,
          categoryId: category!,
          note: note.text.trim(),
          anchor: effectiveAnchor,
          unit: unit,
          interval: intervalCount,
          monthDayMode: resolvedMode,
          dayOfMonth: resolvedDay,
          monthOfYear: resolvedMonth,
          endDate: endDate,
          recordImmediately: recordImmediately,
          now: now,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } on ArgumentError catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message.toString())));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String _unitLabel(RecurrenceUnit value) => switch (value) {
    RecurrenceUnit.day => '天',
    RecurrenceUnit.week => '周',
    RecurrenceUnit.month => '个月',
    RecurrenceUnit.year => '年',
  };

  String _formatDateTime(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final accent = type == 'expense' ? AppColors.expense : AppColors.income;
    final previewAnchor = _computeEffectiveAnchor(DateTime.now());
    final previewSummary = describeRecurrence(
      unit: unit,
      interval: intervalCount,
      anchor: previewAnchor,
      monthDayMode: monthDayMode,
      dayOfMonth: dayOfMonth,
      monthOfYear: monthOfYear,
    );
    final previewTime =
        '${startDate.hour.toString().padLeft(2, '0')}:${startDate.minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑自动记账' : '新建自动记账'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
        actions: [
          TextButton(
            onPressed: saving ? null : save,
            child: const Text(
              '保存',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15.5),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          if (_isEditing) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, size: 17, color: AppColors.warning),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '修改规则仅影响未来自动生成的流水，不影响已生成的历史条目。',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.warning,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          AppSegmentedPill<String>(
            expand: true,
            items: const [('expense', '支出'), ('income', '收入')],
            selected: type,
            itemPadding: const EdgeInsets.symmetric(vertical: 8),
            onSelected: (value) {
              if (value == type) return;
              FocusScope.of(context).unfocus();
              setState(() {
                type = value;
                category = null;
                categories = [];
              });
              loadCategories();
            },
          ),
          const SizedBox(height: 12),
          AppSectionCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: accent,
                    fontFeatures: tabularNumbers,
                  ),
                  decoration: InputDecoration(
                    labelText: '金额（元）',
                    labelStyle: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.inkSecondary,
                    ),
                    floatingLabelStyle: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkSecondary,
                    ),
                    prefixText: '¥ ',
                    prefixStyle: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                    filled: true,
                    fillColor: AppColors.surfaceMuted,
                    border: UnderlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: UnderlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: note,
                  decoration: InputDecoration(
                    labelText: '备注',
                    labelStyle: const TextStyle(
                      fontSize: 13.5,
                      color: AppColors.inkSecondary,
                    ),
                    floatingLabelStyle: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.inkSecondary,
                    ),
                    hintText: '可选，如：房租、话费、工资',
                    hintStyle: const TextStyle(color: AppColors.inkTertiary),
                    filled: true,
                    fillColor: AppColors.surfaceMuted,
                    border: UnderlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: UnderlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '选择分类',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: categories.length + 1,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 4,
                    childAspectRatio: 0.85,
                  ),
                  itemBuilder: (_, index) {
                    if (index == categories.length) {
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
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
                          await loadCategories();
                        },
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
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
                                fontSize: 11,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final c = categories[index];
                    final selected = c['id'] == category;
                    final cColor = Color(c['color'] as int);
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        FocusScope.of(context).unfocus();
                        HapticFeedback.selectionClick();
                        setState(() => category = c['id'] as String);
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: selected ? cColor : AppColors.surfaceMuted,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: categoryIcon(
                              c,
                              color: selected ? Colors.white : AppColors.ink,
                              size: 20,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${c['name']}${c['hidden'] == 1 ? '(删)' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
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
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppSectionCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '重复周期',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                AppSegmentedPill<RecurrenceUnit>(
                  expand: true,
                  items: const [
                    (RecurrenceUnit.day, '按天'),
                    (RecurrenceUnit.week, '按周'),
                    (RecurrenceUnit.month, '按月'),
                    (RecurrenceUnit.year, '按年'),
                  ],
                  selected: unit,
                  itemPadding: const EdgeInsets.symmetric(vertical: 7),
                  onSelected: (value) {
                    FocusScope.of(context).unfocus();
                    HapticFeedback.selectionClick();
                    setState(() => unit = value);
                  },
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text(
                      '重复间隔',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                    const Spacer(),
                    const Text(
                      '每',
                      style: TextStyle(fontSize: 14, color: AppColors.ink),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          InkWell(
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(10),
                            ),
                            onTap: intervalCount > 1
                                ? () {
                                    HapticFeedback.selectionClick();
                                    setState(() => intervalCount--);
                                  }
                                : null,
                            child: SizedBox(
                              width: 34,
                              height: 36,
                              child: Icon(
                                Icons.remove,
                                size: 17,
                                color: intervalCount > 1
                                    ? AppColors.ink
                                    : AppColors.inkTertiary,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: _inputIntervalManually,
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 38),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: Text(
                                '$intervalCount',
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                  fontFeatures: tabularNumbers,
                                ),
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(10),
                            ),
                            onTap: intervalCount < 365
                                ? () {
                                    HapticFeedback.selectionClick();
                                    setState(() => intervalCount++);
                                  }
                                : null,
                            child: const SizedBox(
                              width: 34,
                              height: 36,
                              child: Icon(
                                Icons.add,
                                size: 17,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 36,
                      child: Text(
                        _unitLabel(unit),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                if (unit == RecurrenceUnit.week) ...[
                  const SizedBox(height: 14),
                  const Text(
                    '每周记账日',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 1; i <= 7; i++)
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: i == 7 ? 0 : 5),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => weekday = i);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                height: 36,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: weekday == i
                                      ? AppColors.ink
                                      : AppColors.surfaceMuted,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  _shortWeekdays[i - 1],
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: weekday == i
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: weekday == i
                                        ? Colors.white
                                        : AppColors.ink,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (unit == RecurrenceUnit.month) ...[
                  const SizedBox(height: 14),
                  const Text(
                    '每月记账日期',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.inkSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  AppSegmentedPill<MonthDayMode>(
                    expand: true,
                    items: const [
                      (MonthDayMode.exact, '指定日期'),
                      (MonthDayMode.first, '每月第一天'),
                      (MonthDayMode.last, '每月最后一天'),
                    ],
                    selected: monthDayMode,
                    itemPadding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 7,
                    ),
                    onSelected: (value) {
                      HapticFeedback.selectionClick();
                      setState(() => monthDayMode = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (monthDayMode == MonthDayMode.exact) ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: _chooseDayOfMonth,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                              color: AppColors.inkSecondary,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              '记账日',
                              style: TextStyle(
                                fontSize: 14,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '每月 $dayOfMonth 日',
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.ink,
                                fontFeatures: tabularNumbers,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: AppColors.inkTertiary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (dayOfMonth >= 29)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          '提示：若某月没有这一天（如 2 月无 29/30/31 日、小月无 31 日），当月将不记账。',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.inkSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                  ] else
                    Text(
                      monthDayMode == MonthDayMode.first
                          ? '固定在每月 1 日自动生成流水。'
                          : '固定在每月最后一日自动生成流水（自动适配大小月与闰年）。',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.inkSecondary,
                      ),
                    ),
                ],
                if (unit == RecurrenceUnit.year) ...[
                  const SizedBox(height: 14),
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: _chooseMonthDay,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.event_outlined,
                            size: 17,
                            color: AppColors.inkSecondary,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            '每年记账日',
                            style: TextStyle(
                              fontSize: 14,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '$monthOfYear 月 $dayOfMonth 日',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                              fontFeatures: tabularNumbers,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: AppColors.inkTertiary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (monthOfYear == 2 && dayOfMonth == 29)
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        '提示：非闰年没有 2 月 29 日，非闰年将自动跳过不记账。',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.inkSecondary,
                        ),
                      ),
                    ),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(height: 1),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _chooseStartDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Text(
                          '开始日期与时间',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              _formatDateTime(startDate),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.ink,
                                fontFeatures: tabularNumbers,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: AppColors.inkTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _chooseEndDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        const Text(
                          '结束日期',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              endDate == null
                                  ? '长期有效'
                                  : '${endDate!.year}-${endDate!.month.toString().padLeft(2, '0')}-${endDate!.day.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: AppColors.ink,
                                fontFeatures: tabularNumbers,
                              ),
                            ),
                          ),
                        ),
                        if (endDate != null)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: '设为长期有效',
                            onPressed: () => setState(() => endDate = null),
                            icon: const Icon(
                              Icons.close,
                              size: 16,
                              color: AppColors.inkSecondary,
                            ),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: AppColors.inkTertiary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (!_isEditing) ...[
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Divider(height: 1),
                  ),
                  Row(
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '立即记一笔',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.ink,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '保存时无论周期如何，立刻按当前时间记一笔',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: recordImmediately,
                        onChanged: (value) {
                          FocusScope.of(context).unfocus();
                          setState(() => recordImmediately = value);
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.repeat_rounded,
                        size: 16,
                        color: AppColors.inkSecondary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$previewSummary $previewTime · ${endDate == null ? '长期有效' : '至 ${endDate!.year}-${endDate!.month.toString().padLeft(2, '0')}-${endDate!.day.toString().padLeft(2, '0')}'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.inkSecondary,
                            fontFeatures: tabularNumbers,
                          ),
                        ),
                      ),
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
}
