import 'package:material_ui/material_ui.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import 'data/ledger.dart';
import 'icon_catalog.dart';
import 'icon_labels.dart';
import 'ui_theme.dart';

/// 离线图标库，键同时用于中文检索和持久化。
const categoryIcons = <String, IconData>{
  '餐饮': Icons.restaurant,
  '早餐': Icons.breakfast_dining,
  '咖啡': Icons.local_cafe,
  '水果': Icons.apple,
  '购物': Icons.shopping_bag,
  '交通': Icons.directions_bus,
  '地铁': Icons.subway,
  '汽车': Icons.directions_car,
  '打车': Icons.local_taxi,
  '火车': Icons.train,
  '飞机': Icons.flight,
  '骑行': Icons.pedal_bike,
  '服饰': Icons.checkroom,
  '日用品': Icons.shopping_basket,
  '住房': Icons.home,
  '通讯': Icons.phone,
  '娱乐': Icons.extension,
  '电影': Icons.movie,
  '游戏': Icons.sports_esports,
  '音乐': Icons.music_note,
  '运动': Icons.sports_basketball,
  '健身': Icons.fitness_center,
  '医疗': Icons.medical_services,
  '药品': Icons.medication,
  '社交': Icons.people,
  '电子设备': Icons.camera_alt,
  '电脑': Icons.computer,
  '手机': Icons.smartphone,
  '投资': Icons.show_chart,
  '理财': Icons.savings,
  '其它支出': Icons.receipt_long,
  '与她': Icons.favorite,
  '旅游': Icons.beach_access,
  '宠物': Icons.pets,
  '宠物包': Icons.backpack,
  '工资': Icons.account_balance_wallet,
  '兼职': Icons.work,
  '礼金': Icons.card_giftcard,
  '报销': Icons.request_quote,
  '奖金': Icons.emoji_events,
  '其它收入': Icons.payments,
  '爱心信封': Icons.mark_email_unread,
  '书籍': Icons.menu_book,
  '教育': Icons.school,
  '家庭': Icons.family_restroom,
  '水电': Icons.bolt,
  '网络': Icons.wifi,
  '维修': Icons.build,
  '美容': Icons.face,
  '植物': Icons.eco,
  '保险': Icons.shield,
  '捐赠': Icons.volunteer_activism,
};

/// 合并常用分类图标与离线生活场景图标。
final allCategoryIcons = <String, IconData>{
  ...categoryIcons,
  for (final group in extendedIconGroups.values) ...group,
};

/// 根据分类记录构造图标，内置键和 Emoji 均离线可用。
Widget categoryIcon(
  Map<String, Object?> category, {
  Color? color,
  double size = 22,
}) {
  final key = category['icon_key'] as String;
  if (category['icon_kind'] == 'emoji') {
    return Text(key, style: TextStyle(fontSize: size));
  }
  return Icon(
    allCategoryIcons[key] ?? Icons.category_outlined,
    color: color,
    size: size,
  );
}

/// 收入与支出分类管理。
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({
    super.key,
    required this.ledger,
    this.initialType = 'expense',
  });
  final Ledger ledger;
  final String initialType;
  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  late String type;
  List<Map<String, Object?>> rows = [];
  @override
  void initState() {
    super.initState();
    type = widget.initialType;
    load();
  }

  Future<void> load() async {
    final requestedType = type;
    final items = await widget.ledger.categories(requestedType);
    if (mounted && type == requestedType) setState(() => rows = items);
  }

  Future<void> edit([Map<String, Object?>? row]) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CategoryEditor(ledger: widget.ledger, type: type, row: row),
      ),
    );
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('分类管理'),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1),
      ),
      actions: [
        IconButton(
          tooltip: '新增分类',
          onPressed: () => edit(),
          icon: const Icon(Icons.add),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: AppSegmentedPill<String>(
            expand: true,
            items: const [('expense', '支出'), ('income', '收入')],
            selected: type,
            itemPadding: const EdgeInsets.symmetric(vertical: 7),
            onSelected: (value) {
              if (value == type) return;
              setState(() => type = value);
              load();
            },
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 2, 14, 8),
          child: Text(
            '长按拖动排序，左滑编辑或删除',
            style: TextStyle(fontSize: 12, color: AppColors.inkTertiary),
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
            itemCount: rows.length,
            onReorderItem: (oldIndex, newIndex) async {
              setState(() {
                final row = rows.removeAt(oldIndex);
                rows.insert(newIndex, row);
              });
              await widget.ledger.reorderCategories(
                rows.map((r) => r['id'] as String).toList(),
              );
            },
            itemBuilder: (context, index) {
              final row = rows[index];
              return Padding(
                key: ValueKey(row['id']),
                padding: const EdgeInsets.only(bottom: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Slidable(
                    endActionPane: ActionPane(
                      motion: const ScrollMotion(),
                      extentRatio: .42,
                      children: [
                        SlidableAction(
                          onPressed: (_) => edit(row),
                          backgroundColor: const Color(0xFF4B5563),
                          foregroundColor: Colors.white,
                          icon: Icons.edit_outlined,
                          label: '编辑',
                        ),
                        SlidableAction(
                          onPressed: (_) async {
                            await widget.ledger.deleteCategory(
                              row['id'] as String,
                            );
                            await load();
                          },
                          backgroundColor: AppColors.expense,
                          foregroundColor: Colors.white,
                          icon: Icons.delete_outline,
                          label: '删除',
                        ),
                      ],
                    ),
                    child: Material(
                      color: AppColors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(
                          color: AppColors.border,
                          width: 0.7,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 2,
                        ),
                        leading: CircleAvatar(
                          radius: 19,
                          backgroundColor: Color(row['color'] as int),
                          child: categoryIcon(
                            row,
                            color: Colors.white,
                            size: 19,
                          ),
                        ),
                        title: Text(
                          row['name'] as String,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                          ),
                        ),
                        onTap: () => edit(row),
                        trailing: const Icon(
                          Icons.drag_handle,
                          color: AppColors.inkTertiary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

/// 分类名称、图标和颜色编辑页。
class CategoryEditor extends StatefulWidget {
  const CategoryEditor({
    super.key,
    required this.ledger,
    required this.type,
    this.row,
  });
  final Ledger ledger;
  final String type;
  final Map<String, Object?>? row;
  @override
  State<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<CategoryEditor> {
  late final TextEditingController name;
  final search = TextEditingController();
  final emoji = TextEditingController();
  late String kind, icon;
  late Color color;
  String group = '常用';
  List<int> recentColors = [];

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.row?['name'] as String? ?? '');
    kind = widget.row?['icon_kind'] as String? ?? 'builtin';
    icon = widget.row?['icon_key'] as String? ?? '餐饮';
    color = Color(
      widget.row?['color'] as int? ??
          (widget.type == 'expense' ? 0xffef6253 : 0xff35c77a),
    );
    if (kind == 'emoji') emoji.text = icon;
    loadRecentColors();
  }

  Future<void> loadRecentColors() async {
    final values = await widget.ledger.recentCategoryColors();
    if (mounted) setState(() => recentColors = values);
  }

  @override
  void dispose() {
    name.dispose();
    search.dispose();
    emoji.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (name.text.trim().isEmpty ||
        (kind == 'emoji' && emoji.text.trim().isEmpty)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('请填写名称和图标')));
      return;
    }
    await widget.ledger.saveCategory(
      id: widget.row?['id'] as String?,
      type: widget.type,
      name: name.text,
      iconKind: kind,
      iconKey: kind == 'emoji' ? emoji.text.trim() : icon,
      color: color.toARGB32(),
    );
    await widget.ledger.rememberCategoryColor(color.toARGB32());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final groups = <String, Map<String, IconData>>{
      '常用': categoryIcons,
      ...extendedIconGroups,
    };
    final icons = query.isEmpty
        ? groups[group]!.entries.toList()
        : [
            for (final section in groups.entries)
              for (final entry in section.value.entries)
                if (iconMatches(entry.key, section.key, query)) entry,
          ];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.row == null ? '新增分类' : '编辑分类'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
        actions: [
          TextButton(
            onPressed: save,
            child: const Text(
              '确定',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: [
              AppSectionCard(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 23,
                          backgroundColor: color,
                          child: kind == 'emoji'
                              ? Text(
                                  emoji.text,
                                  style: const TextStyle(fontSize: 22),
                                )
                              : Icon(
                                  allCategoryIcons[icon] ?? Icons.category,
                                  color: Colors.white,
                                  size: 22,
                                ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: TextField(
                            controller: name,
                            maxLength: 12,
                            decoration: const InputDecoration(
                              labelText: '分类名称',
                              isDense: true,
                              counterText: '',
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: IconButton(
                            tooltip: '自由取色',
                            icon: const Icon(
                              Icons.palette_outlined,
                              color: AppColors.ink,
                              size: 20,
                            ),
                            onPressed: () async {
                              var selected = color;
                              final result = await showDialog<Color>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('选择颜色'),
                                  content: SingleChildScrollView(
                                    child: ColorPicker(
                                      pickerColor: color,
                                      onColorChanged: (value) =>
                                          selected = value,
                                      enableAlpha: false,
                                      hexInputBar: true,
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('取消'),
                                    ),
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, selected),
                                      child: const Text('确定'),
                                    ),
                                  ],
                                ),
                              );
                              if (result != null) {
                                setState(() => color = result);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final value in <int>{
                            ...recentColors,
                            0xffef6253,
                            0xffffb020,
                            0xff36bf75,
                            0xff3388ee,
                            0xff8e60d6,
                            0xff777777,
                          })
                            Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Tooltip(
                                message:
                                    '#${(value & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}',
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () =>
                                      setState(() => color = Color(value)),
                                  child: CircleAvatar(
                                    radius: 15,
                                    backgroundColor: Color(value),
                                    child: color.toARGB32() == value
                                        ? const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 16,
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              AppSectionCard(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: Column(
                  children: [
                    TextField(
                      controller: emoji,
                      onChanged: (value) => setState(() {
                        if (value.isNotEmpty) kind = 'emoji';
                      }),
                      decoration: InputDecoration(
                        labelText: '输入 Emoji 图标',
                        isDense: true,
                        suffixIcon: emoji.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => setState(() {
                                  emoji.clear();
                                  kind = 'builtin';
                                }),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: '搜索内置图标',
                        isDense: true,
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: search.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => setState(() => search.clear()),
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (query.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      children: [
                        for (final section in groups.keys)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(section),
                              selected: group == section,
                              onSelected: (_) =>
                                  setState(() => group = section),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              AppSectionCard(
                padding: const EdgeInsets.all(8),
                child: SizedBox(
                  height: (constraints.maxHeight - 310).clamp(160.0, 560.0),
                  child: icons.isEmpty
                      ? const Center(
                          child: Text(
                            '未找到匹配图标',
                            style: TextStyle(color: AppColors.inkTertiary),
                          ),
                        )
                      : GridView.count(
                          crossAxisCount: 5,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 4,
                          childAspectRatio: 0.82,
                          children: [
                            for (final entry in icons)
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() {
                                  kind = 'builtin';
                                  icon = entry.key;
                                }),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor:
                                          kind == 'builtin' && icon == entry.key
                                          ? color
                                          : AppColors.surfaceMuted,
                                      child: Icon(
                                        entry.value,
                                        size: 20,
                                        color:
                                            kind == 'builtin' &&
                                                icon == entry.key
                                            ? Colors.white
                                            : AppColors.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      iconDisplayName(entry.key),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight:
                                            kind == 'builtin' &&
                                                icon == entry.key
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                        color:
                                            kind == 'builtin' &&
                                                icon == entry.key
                                            ? AppColors.ink
                                            : AppColors.inkSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
