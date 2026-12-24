import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'data/backup.dart';
import 'data/ledger.dart';
import 'date_picker.dart';
import 'ui_theme.dart';

/// 选择日期范围并通过系统保存或分享备份。
class BackupPage extends StatefulWidget {
  const BackupPage({super.key, required this.ledger});
  final Ledger ledger;
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  String range = '全部时间';
  DateTimeRange? custom;
  BackupExport? prepared;
  String filename = 'my记账_全部.zip';
  int generation = 0;

  @override
  void initState() {
    super.initState();
    prepare();
  }

  Future<void> prepare() async {
    final token = ++generation;
    final now = DateTime.now();
    DateTime? start, end;
    switch (range) {
      case '本月':
        start = DateTime(now.year, now.month);
        end = DateTime(now.year, now.month + 1, 0);
      case '上月':
        start = DateTime(now.year, now.month - 1);
        end = DateTime(now.year, now.month, 0);
      case '本年':
        start = DateTime(now.year);
        end = DateTime(now.year, 12, 31);
      case '自定义':
        start = custom!.start;
        end = custom!.end;
    }
    final output = await BackupService(
      widget.ledger,
    ).export(start: start, end: end);
    if (mounted && token == generation) {
      String compact(DateTime value) =>
          '${value.year.toString().padLeft(4, '0')}${value.month.toString().padLeft(2, '0')}${value.day.toString().padLeft(2, '0')}';
      setState(() {
        prepared = output;
        filename = start == null
            ? 'my记账_全部.zip'
            : 'my记账_${compact(start)}_${compact(end!)}.zip';
      });
    }
  }

  Future<void> select(String value) async {
    if (value == '自定义') {
      final now = DateTime.now();
      final picked = await showAppDateRangePicker(
        context,
        initialRange:
            custom ??
            DateTimeRange(start: DateTime(now.year, now.month), end: now),
        title: '选择导出范围',
      );
      if (picked == null || !mounted) return;
      custom = picked;
    }
    setState(() {
      range = value;
      prepared = null;
    });
    await prepare();
  }

  Future<void> save() async {
    final data = prepared;
    if (data == null) return;
    try {
      final result = await FilePicker.saveFile(
        fileName: filename,
        bytes: data.bytes,
        mimeType: 'application/zip',
      );
      if (mounted && result != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('已保存')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('保存失败：$e')));
      }
    }
  }

  Future<void> share() async {
    final data = prepared;
    if (data == null) return;
    try {
      final box = context.findRenderObject() as RenderBox;
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(data.bytes, mimeType: 'application/zip')],
          fileNameOverrides: [filename],
          sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('分享失败：$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const options = ['全部时间', '本月', '上月', '本年', '自定义'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('导出数据'),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              '选择导出范围',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppColors.inkSecondary,
              ),
            ),
          ),
          AppSectionCard(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < options.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16),
                  ListTile(
                    title: Text(
                      options[i],
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: range == options[i]
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: AppColors.ink,
                      ),
                    ),
                    subtitle: options[i] == '自定义' &&
                            range == '自定义' &&
                            custom != null
                        ? Text(
                            '${custom!.start.toIso8601String().substring(0, 10)} 至 ${custom!.end.toIso8601String().substring(0, 10)}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.inkSecondary,
                            ),
                          )
                        : null,
                    trailing: range == options[i]
                        ? const Icon(Icons.check, color: AppColors.ink)
                        : null,
                    onTap: () => select(options[i]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppSectionCard(
            margin: EdgeInsets.zero,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.folder_zip_outlined,
                      size: 20,
                      color: AppColors.inkSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        filename,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  prepared == null ? '正在准备数据' : '共 ${prepared!.count} 条记录',
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.inkSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  range == '全部时间'
                      ? '全量备份包含流水、分类、规则与配置，可用于完整恢复。文件未加密，分享前请确认接收方。'
                      : '区间备份仅包含所选范围内流水与关联分类，可用于分析或合并导入。文件未加密。',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkTertiary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: prepared == null ? null : save,
                  icon: const Icon(Icons.save_alt_outlined, size: 18),
                  label: const Text('保存到本地'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: prepared == null ? null : share,
                  icon: const Icon(Icons.ios_share, size: 18),
                  label: const Text('分享文件'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 读取备份并在用户选择后合并或完整恢复。
Future<void> importBackup(BuildContext context, Ledger ledger) async {
  try {
    final file = await FilePicker.pickFile();
    if (file == null || !context.mounted) return;
    final service = BackupService(ledger);
    final backup = service.decode(await file.readAsBytes());
    if (!context.mounted) return;
    final full = backup.manifest['full'] == true;
    final mode = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('导入数据'),
        content: Text(
          '文件包含 ${backup.transactions.length} 条流水。${full ? '完整恢复会覆盖当前所有数据。' : '区间备份可合并导入。'}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'merge'),
            child: const Text('合并导入'),
          ),
          if (full)
            TextButton(
              onPressed: () => Navigator.pop(context, 'replace'),
              child: const Text('完整恢复'),
            ),
        ],
      ),
    );
    if (mode == null || !context.mounted) return;
    if (mode == 'replace') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('确认覆盖当前数据？'),
          content: const Text('恢复后当前流水、分类和自动记账规则将被替换。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认恢复'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
    }
    final result = await service.import(backup, replace: mode == 'replace');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已导入 ${result.imported} 条流水，冲突 ${result.conflicts} 项'),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('导入失败：$e')));
    }
  }
}
