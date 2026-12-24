import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'categories.dart';
import 'data/ledger.dart';
import 'date_picker.dart';
import 'domain/money.dart';
import 'domain/statistics.dart';
import 'ui_theme.dart';

/// 按周、月、年或自定义范围展示收支统计。
class StatisticsPage extends StatefulWidget {
  const StatisticsPage({
    super.key,
    required this.ledger,
    required this.onEdit,
    this.refreshVersion = 0,
  });
  final Ledger ledger;
  final Future<void> Function(Map<String, Object?>) onEdit;
  final int refreshVersion;
  @override
  State<StatisticsPage> createState() => _StatisticsPageState();
}

class _StatisticsPageState extends State<StatisticsPage> {
  String mode = '月';
  String type = 'expense';
  DateTime anchor = DateTime.now();
  DateTimeRange? custom;
  List<Map<String, Object?>> rows = [];
  bool pie = false;
  int? selectedDay;
  int request = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(covariant StatisticsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshVersion != widget.refreshVersion) load();
  }

  DateTimeRange get range {
    final day = DateTime(anchor.year, anchor.month, anchor.day);
    switch (mode) {
      case '周':
        final start = day.subtract(Duration(days: day.weekday - 1));
        return DateTimeRange(
          start: start,
          end: start.add(const Duration(days: 6)),
        );
      case '年':
        return DateTimeRange(
          start: DateTime(day.year),
          end: DateTime(day.year, 12, 31),
        );
      case '自定义':
        return custom!;
      default:
        return DateTimeRange(
          start: DateTime(day.year, day.month),
          end: DateTime(day.year, day.month + 1, 0),
        );
    }
  }

  Future<void> load() async {
    final token = ++request;
    final r = range;
    final result = await widget.ledger.entries(
      r.start,
      DateTime(r.end.year, r.end.month, r.end.day + 1),
    );
    if (mounted && token == request) {
      setState(() {
        rows = result;
        selectedDay = null;
      });
    }
  }

  Future<void> changeMode(String value) async {
    if (value == '自定义') {
      final selected = await showAppDateRangePicker(
        context,
        initialRange: custom ?? range,
        title: '自定义统计范围',
      );
      if (selected == null || !mounted) return;
      custom = selected;
    }
    setState(() => mode = value);
    await load();
  }

  void move(int direction) {
    setState(() {
      switch (mode) {
        case '周':
          anchor = anchor.add(Duration(days: direction * 7));
        case '月':
          anchor = DateTime(anchor.year, anchor.month + direction, 1);
        case '年':
          anchor = DateTime(anchor.year + direction, 1, 1);
        case '自定义':
          final n = range.end.difference(range.start).inDays + 1;
          custom = DateTimeRange(
            start: range.start.add(Duration(days: n * direction)),
            end: range.end.add(Duration(days: n * direction)),
          );
      }
    });
    load();
  }

  String day(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 根据横坐标更新趋势图当前定位的日期索引，同时支持点击与滑动查值。
  void _selectDayAt(double dx, double width, int count) {
    if (count <= 0 || width <= 0) return;
    final position = count == 1
        ? 0
        : (dx / width * (count - 1)).round().clamp(0, count - 1);
    if (selectedDay != position) {
      setState(() => selectedDay = position);
    }
  }

  Future<void> openCategory(CategoryTotal item) async {
    final r = range;
    final isExpense = type == 'expense';
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(item.category['category_name'] as String),
            bottom: const PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(height: 1),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              AppSectionCard(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(item.category['color'] as int),
                      child: categoryIcon(
                        item.category,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${day(r.start)} 至 ${day(r.end)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '共 ${item.count} 笔',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.inkTertiary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${isExpense ? '-' : '+'}¥${formatMoney(item.amount)}',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        fontFeatures: tabularNumbers,
                        color: isExpense ? AppColors.expense : AppColors.income,
                      ),
                    ),
                  ],
                ),
              ),
              AppSectionCard(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < item.rows.length; i++) ...[
                      if (i > 0) const Divider(height: 1, indent: 64),
                      ListTile(
                        leading: CircleAvatar(
                          radius: 18,
                          backgroundColor: Color(item.rows[i]['color'] as int),
                          child: categoryIcon(
                            item.rows[i],
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                        title: Text(
                          item.rows[i]['note'] == ''
                              ? item.rows[i]['category_name'] as String
                              : item.rows[i]['note'] as String,
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          (item.rows[i]['occurred_local'] as String)
                              .substring(0, 10),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.inkSecondary,
                          ),
                        ),
                        trailing: Text(
                          '${isExpense ? '-' : '+'}¥${formatMoney(item.rows[i]['amount_cents'] as int)}',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            fontFeatures: tabularNumbers,
                            color: isExpense
                                ? AppColors.expense
                                : AppColors.income,
                          ),
                        ),
                        onTap: () async {
                          await widget.onEdit(item.rows[i]);
                          if (context.mounted) Navigator.pop(context);
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final r = range;
    final stats = LedgerStatistics(rows, r.start, r.end, DateTime.now());
    final categories = stats.categories(type);
    final daily = stats.daily(type);
    final total = stats.total(type);
    final color = type == 'expense' ? AppColors.expense : AppColors.income;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        Row(
          children: [
            AppSegmentedPill<String>(
              items: const [('expense', '支出'), ('income', '收入')],
              selected: type,
              itemPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 6,
              ),
              onSelected: (value) => setState(() {
                type = value;
                selectedDay = null;
              }),
            ),
            const Spacer(),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border, width: 0.7),
              ),
              child: IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: pie ? '切换为趋势图' : '切换为饼图',
                onPressed: () => setState(() => pie = !pie),
                icon: Icon(
                  pie ? Icons.show_chart : Icons.pie_chart_outline,
                  size: 20,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppSegmentedPill<String>(
          expand: true,
          items: const [('周', '周'), ('月', '月'), ('年', '年'), ('自定义', '自定义')],
          selected: mode,
          itemPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
          onSelected: changeMode,
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: '上一周期',
              onPressed: () => move(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${day(r.start)} 至 ${day(r.end)}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkSecondary,
                    fontFeatures: tabularNumbers,
                  ),
                ),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: '下一周期',
              onPressed: () => move(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 4),
        AppSectionCard(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '收支统计',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _metricCell(
                      '支出 ',
                      '¥${formatMoney(stats.total('expense'))}',
                      AppColors.expense,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _metricCell(
                      '收入 ',
                      '¥${formatMoney(stats.total('income'))}',
                      AppColors.income,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _metricCell(
                      '结余 ',
                      '¥${formatMoney(stats.total('income') - stats.total('expense'))}',
                      AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _metricCell(
                      '日均支出 ',
                      stats.dailyExpense == null
                          ? '--'
                          : '¥${formatMoney(stats.dailyExpense!)}',
                      AppColors.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        AppSectionCard(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    pie ? '分类占比' : '${type == 'expense' ? '支出' : '收入'}趋势',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const Spacer(),
                  if (!pie &&
                      selectedDay != null &&
                      selectedDay! < daily.length)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${day(daily[selectedDay!].day)}  ¥${formatMoney(daily[selectedDay!].amount)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: color,
                          fontFeatures: tabularNumbers,
                        ),
                      ),
                    )
                  else if (!pie && daily.isNotEmpty)
                    const Text(
                      '点击或滑动查值',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.inkTertiary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (pie)
                SizedBox(
                  height: 156,
                  width: double.infinity,
                  child: total == 0
                      ? const Center(
                          child: Text(
                            '暂无数据',
                            style: TextStyle(color: AppColors.inkTertiary),
                          ),
                        )
                      : Stack(
                          alignment: Alignment.center,
                          children: [
                            CustomPaint(
                              size: const Size(double.infinity, 156),
                              painter: PiePainter(categories, total),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  type == 'expense' ? '总支出' : '总收入',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.inkSecondary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '¥${formatMoney(total)}',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                    fontFeatures: tabularNumbers,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                )
              else if (daily.isEmpty)
                const SizedBox(
                  height: 140,
                  child: Center(
                    child: Text(
                      '暂无数据',
                      style: TextStyle(color: AppColors.inkTertiary),
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) => _selectDayAt(
                      details.localPosition.dx,
                      constraints.maxWidth,
                      daily.length,
                    ),
                    onHorizontalDragStart: (details) => _selectDayAt(
                      details.localPosition.dx,
                      constraints.maxWidth,
                      daily.length,
                    ),
                    onHorizontalDragUpdate: (details) => _selectDayAt(
                      details.localPosition.dx,
                      constraints.maxWidth,
                      daily.length,
                    ),
                    child: SizedBox(
                      height: 140,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: TrendPainter(daily, color, selectedDay),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        AppSectionCard(
          margin: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(14, 14, 14, 6),
                child: Text(
                  '分类排行榜',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (categories.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 8, 14, 18),
                  child: Text(
                    '暂无数据',
                    style: TextStyle(color: AppColors.inkTertiary),
                  ),
                ),
              for (var i = 0; i < categories.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 64),
                _buildCategoryRankTile(categories[i], total),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// 构建汇总指标格子，通过 Text.rich 同时保留完整可检索文本与层级样式。
  Widget _metricCell(String label, String value, Color valueColor) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: AppColors.surfaceMuted,
      borderRadius: BorderRadius.circular(10),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: label,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.inkSecondary,
              ),
            ),
            TextSpan(
              text: value,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: valueColor,
                fontFeatures: tabularNumbers,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// 构建单条分类排行项，点击可进入同周期明细。
  Widget _buildCategoryRankTile(CategoryTotal item, int total) {
    final itemColor = Color(item.category['color'] as int);
    final ratio = total == 0 ? 0.0 : item.amount / total;
    return InkWell(
      onTap: () => openCategory(item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: itemColor,
              child: categoryIcon(item.category, color: Colors.white, size: 19),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${item.category['category_name']}  ${(ratio * 100).toStringAsFixed(2)}%',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                            fontFeatures: tabularNumbers,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${item.count}笔  ¥${formatMoney(item.amount)}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                          fontFeatures: tabularNumbers,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      backgroundColor: AppColors.surfaceMuted,
                      color: itemColor,
                    ),
                  ),
                ],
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
    );
  }
}

/// 绘制可定位日值的收支趋势折线与柔和面积渐变。
class TrendPainter extends CustomPainter {
  TrendPainter(this.values, this.color, this.selected);
  final List<DailyTotal> values;
  final Color color;
  final int? selected;

  @override
  void paint(Canvas canvas, Size size) {
    const topPad = 14.0;
    const bottomPad = 12.0;
    const horizontalPad = 6.0;
    final usableWidth = math.max(1.0, size.width - horizontalPad * 2);
    final usableHeight = math.max(1.0, size.height - topPad - bottomPad);
    final max = values.fold<int>(0, (s, v) => math.max(s, v.amount));

    // 绘制柔和的水平参考线，增强纵轴对比。
    final gridPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 0.8;
    for (final ratio in [0.0, 0.5, 1.0]) {
      final y = topPad + usableHeight * ratio;
      canvas.drawLine(
        Offset(horizontalPad, y),
        Offset(size.width - horizontalPad, y),
        gridPaint,
      );
    }

    final points = <Offset>[];
    final linePath = Path();
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? size.width / 2
          : horizontalPad + i * usableWidth / (values.length - 1);
      final y =
          size.height -
          bottomPad -
          (max == 0 ? 0 : values[i].amount / max * usableHeight);
      points.add(Offset(x, y));
      if (i == 0) {
        linePath.moveTo(x, y);
      } else {
        linePath.lineTo(x, y);
      }
    }

    // 折线下方柔和渐变填充。
    if (points.length >= 2) {
      final fillPath = Path.from(linePath)
        ..lineTo(points.last.dx, size.height - bottomPad)
        ..lineTo(points.first.dx, size.height - bottomPad)
        ..close();
      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.18),
            color.withValues(alpha: 0.01),
          ],
        ).createShader(Rect.fromLTWH(0, topPad, size.width, usableHeight));
      canvas.drawPath(fillPath, fillPaint);
    }

    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    if (values.length == 1) {
      canvas.drawCircle(points.first, 4, Paint()..color = color);
    }

    // 选中点绘制纵向引导线与白底高亮圆点。
    if (selected != null && selected! >= 0 && selected! < points.length) {
      final pt = points[selected!];
      canvas.drawLine(
        Offset(pt.dx, topPad),
        Offset(pt.dx, size.height - bottomPad),
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..strokeWidth = 1.2,
      );
      canvas.drawCircle(pt, 6, Paint()..color = Colors.white);
      canvas.drawCircle(pt, 4.2, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant TrendPainter old) => true;
}

/// 绘制分类占比环形图。
class PiePainter extends CustomPainter {
  PiePainter(this.values, this.total);
  final List<CategoryTotal> values;
  final int total;

  @override
  void paint(Canvas canvas, Size size) {
    final outerRadius = math.min(size.width, size.height) / 2 - 4;
    final strokeWidth = outerRadius * 0.36;
    final radius = outerRadius - strokeWidth / 2;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    var angle = -math.pi / 2;
    final gap = values.length > 1 ? 0.025 : 0.0;
    for (final value in values) {
      final rawSweep = value.amount / total * 2 * math.pi;
      final sweep = math.max(0.01, rawSweep - gap);
      canvas.drawArc(
        rect,
        angle + gap / 2,
        sweep,
        false,
        Paint()
          ..color = Color(value.category['color'] as int)
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.butt,
      );
      angle += rawSweep;
    }
  }

  @override
  bool shouldRepaint(covariant PiePainter old) => true;
}
