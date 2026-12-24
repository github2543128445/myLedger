import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:sqflite/sqflite.dart';

import 'ledger.dart';

/// 导出结果包含 ZIP 字节和所选流水数量。
class BackupExport {
  BackupExport(this.bytes, this.count);
  final Uint8List bytes;
  final int count;
}

/// 从单一数据库快照导出、校验并导入结构化备份。
class BackupService {
  BackupService(this.ledger);
  final Ledger ledger;

  /// 两个日期均为空时导出完整备份，否则首尾日期均包含。
  Future<BackupExport> export({DateTime? start, DateTime? end}) async {
    if ((start == null) != (end == null)) throw ArgumentError('日期范围不完整');
    final full = start == null;
    if (!full && start.isAfter(end!)) throw ArgumentError('开始日期不能晚于结束日期');
    return ledger.db.transaction((txn) async {
      final transactions = full
          ? await txn.query('transactions')
          : await txn.query(
              'transactions',
              where: 'substr(occurred_local, 1, 10) >= ? AND substr(occurred_local, 1, 10) <= ?',
              whereArgs: [_day(start), _day(end!)],
            );
      final allCategories = await txn.query('categories');
      final referenced = transactions.map((r) => r['category_id']).toSet();
      final categories = full
          ? allCategories
          : allCategories.where((r) => referenced.contains(r['id'])).toList();
      final rules = full
          ? await txn.query('recurrence_rules')
          : <Map<String, Object?>>[];
      final processed = full
          ? await txn.query('processed_occurrences')
          : <Map<String, Object?>>[];
      final settings = full
          ? await txn.query('settings')
          : <Map<String, Object?>>[];
      final manifest = {
        'format_version': 3,
        'exported_at': DateTime.now().toUtc().toIso8601String(),
        'full': full,
        'start_date': full ? null : _day(start),
        'end_date': full ? null : _day(end!),
        'transaction_count': transactions.length,
        'currency': 'CNY',
        'amount_unit': 'fen',
        'description': 'amount_cents 为人民币分，type 为 expense 支出或 income 收入，occurred_local 是记账当地时间，offset_minutes 是 UTC 偏移分钟数。',
      };
      final archive = Archive();
      final files = <String, Object>{
        'manifest.json': manifest,
        'transactions.json': transactions,
        'categories.json': categories,
        'rules.json': {'rules': rules, 'processed_occurrences': processed},
        'settings.json': settings,
      };
      for (final entry in files.entries) {
        final bytes = utf8.encode(
          const JsonEncoder.withIndent('  ').convert(entry.value),
        );
        archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
      }
      return BackupExport(
        Uint8List.fromList(ZipEncoder().encode(archive)),
        transactions.length,
      );
    });
  }

  /// 校验文件结构并返回备份内容，不修改数据库。
  BackupData decode(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    const names = {
      'manifest.json',
      'transactions.json',
      'categories.json',
      'rules.json',
      'settings.json',
    };
    final files = <String, Object?>{};
    for (final file in archive.files) {
      if (!file.isFile ||
          !names.contains(file.name) ||
          files.containsKey(file.name)) {
        throw const FormatException('备份包含不受支持或重复的文件');
      }
      files[file.name] = jsonDecode(utf8.decode(file.readBytes()!));
    }
    if (files.length != names.length) throw const FormatException('备份文件不完整');
    final manifest = _object(files['manifest.json']);
    if (![1, 2, 3].contains(manifest['format_version']) ||
        manifest['currency'] != 'CNY' ||
        manifest['amount_unit'] != 'fen' ||
        manifest['full'] is! bool) {
      throw const FormatException('备份版本或金额单位不受支持');
    }
    final formatVersion = manifest['format_version'] as int;
    final transactions = _rows(files['transactions.json']);
    final categories = _rows(files['categories.json']);
    final ruleData = _object(files['rules.json']);
    final rules = _rows(ruleData['rules']);
    if (formatVersion == 1) {
      for (final rule in rules) {
        rule['anchor_index'] = 0;
      }
    }
    if (formatVersion < 3) {
      for (final rule in rules) {
        rule.putIfAbsent('month_day_mode', () => 'exact');
        rule.putIfAbsent('day_of_month', () => null);
        rule.putIfAbsent('month_of_year', () => null);
      }
      for (final row in transactions) {
        row.putIfAbsent('edited_local', () => null);
      }
    }
    final processed = _rows(ruleData['processed_occurrences']);
    final settings = _rows(files['settings.json']);
    if (manifest['transaction_count'] != transactions.length) {
      throw const FormatException('流水数量不符');
    }
    final full = manifest['full'] as bool;
    if (!full &&
        (rules.isNotEmpty || processed.isNotEmpty || settings.isNotEmpty)) {
      throw const FormatException('区间备份不能包含规则或设置');
    }
    return BackupData(
      manifest,
      transactions,
      categories,
      rules,
      processed,
      settings,
    );
  }

  /// 合并按 ID 保留本地数据，完整恢复则在事务中替换全部数据。
  Future<ImportResult> import(
    BackupData backup, {
    required bool replace,
  }) async {
    if (replace && backup.manifest['full'] != true) {
      throw const FormatException('仅完整备份可用于覆盖恢复');
    }
    return ledger.db.transaction((txn) async {
      final data = <String, List<Map<String, Object?>>>{
        'categories': backup.categories,
        'recurrence_rules': backup.rules,
        'transactions': backup.transactions,
        'processed_occurrences': backup.processed,
        'settings': backup.settings,
      };
      for (final entry in data.entries) {
        await _checkColumns(txn, entry.key, entry.value);
      }
      _validateBackup(backup);
      final ids = backup.categories.map((r) => r['id']).toSet();
      if (ids.length != backup.categories.length ||
          backup.transactions.any((t) => !ids.contains(t['category_id'])) ||
          backup.rules.any((r) => !ids.contains(r['category_id']))) {
        throw const FormatException('分类引用不完整或重复');
      }
      if (replace) {
        for (final table in [
          'processed_occurrences',
          'transactions',
          'recurrence_rules',
          'settings',
          'categories',
        ]) {
          await txn.delete(table);
        }
        for (final entry in data.entries) {
          for (final row in entry.value) {
            await txn.insert(entry.key, row);
          }
        }
        final check = await txn.rawQuery('PRAGMA foreign_key_check');
        if (check.isNotEmpty) throw const FormatException('备份关联无效');
        return ImportResult(backup.transactions.length, 0);
      }
      var conflicts = 0;
      var imported = 0;
      final incompatibleCategories = <Object?>{};
      for (final row in backup.categories) {
        final existing = await txn.query(
          'categories',
          where: 'id = ?',
          whereArgs: [row['id']],
        );
        if (existing.isEmpty) {
          await txn.insert('categories', row);
        } else if (!_equal(existing.single, row)) {
          conflicts++;
          if (existing.single['type'] != row['type']) {
            incompatibleCategories.add(row['id']);
          }
        }
      }
      final rejectedRules = <Object?>{};
      final existingOccurrences = <String>{};
      for (final row in await txn.query('processed_occurrences')) {
        existingOccurrences.add('${row['rule_id']}:${row['occurrence_index']}');
      }
      if (backup.manifest['full'] == true) {
        for (final row in backup.rules) {
          final id = row['id'];
          final existing = await txn.query(
            'recurrence_rules',
            where: 'id = ?',
            whereArgs: [id],
          );
          var reject =
              incompatibleCategories.contains(row['category_id']) ||
              (existing.isNotEmpty && !_equal(existing.single, row));
          if (!reject && existing.isEmpty) {
            final localEntries = await txn.query(
              'transactions',
              where: 'rule_id = ?',
              whereArgs: [id],
            );
            final incomingEntries = {
              for (final entry in backup.transactions.where(
                (t) => t['rule_id'] == id,
              ))
                entry['occurrence_index']: entry['id'],
            };
            reject = localEntries.any(
              (entry) =>
                  incomingEntries.containsKey(entry['occurrence_index']) &&
                  incomingEntries[entry['occurrence_index']] != entry['id'],
            );
          }
          if (reject) {
            rejectedRules.add(id);
            conflicts++;
          } else if (existing.isEmpty) {
            await txn.insert('recurrence_rules', row);
          }
        }
        for (final row in backup.processed) {
          if (rejectedRules.contains(row['rule_id'])) continue;
          await txn.insert(
            'processed_occurrences',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        for (final row in backup.settings) {
          final existing = await txn.query(
            'settings',
            where: 'key = ?',
            whereArgs: [row['key']],
          );
          if (existing.isEmpty) {
            await txn.insert('settings', row);
          } else if (!_equal(existing.single, row)) {
            conflicts++;
          }
        }
      }
      for (final row in backup.transactions) {
        final existing = await txn.query(
          'transactions',
          where: 'id = ?',
          whereArgs: [row['id']],
        );
        if (existing.isEmpty) {
          if (incompatibleCategories.contains(row['category_id']) ||
              rejectedRules.contains(row['rule_id'])) {
            conflicts++;
            continue;
          }
          if (row['rule_id'] != null) {
            final key = '${row['rule_id']}:${row['occurrence_index']}';
            final related = await txn.query(
              'transactions',
              where: 'rule_id = ? AND occurrence_index = ?',
              whereArgs: [row['rule_id'], row['occurrence_index']],
            );
            final localRule = await txn.query(
              'recurrence_rules',
              where: 'id = ?',
              whereArgs: [row['rule_id']],
            );
            if (related.isNotEmpty ||
                existingOccurrences.contains(key) ||
                (localRule.isNotEmpty &&
                    !backup.rules.any((r) => r['id'] == row['rule_id']))) {
              conflicts++;
              continue;
            }
          }
          await txn.insert('transactions', row);
          imported++;
        } else if (!_equal(existing.single, row)) {
          conflicts++;
        }
      }
      return ImportResult(imported, conflicts);
    });
  }
}

/// 解析完成的备份，导入前可供界面展示摘要。
class BackupData {
  BackupData(
    this.manifest,
    this.transactions,
    this.categories,
    this.rules,
    this.processed,
    this.settings,
  );
  final Map<String, Object?> manifest;
  final List<Map<String, Object?>> transactions,
      categories,
      rules,
      processed,
      settings;
}

/// 导入后的新增流水与冲突数量。
class ImportResult {
  ImportResult(this.imported, this.conflicts);
  final int imported, conflicts;
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
Map<String, Object?> _object(Object? value) {
  if (value is! Map) throw const FormatException('备份对象格式无效');
  return Map<String, Object?>.from(value);
}

List<Map<String, Object?>> _rows(Object? value) {
  if (value is! List) throw const FormatException('备份列表格式无效');
  return value.map(_object).toList();
}

Future<void> _checkColumns(
  Transaction txn,
  String table,
  List<Map<String, Object?>> rows,
) async {
  final info = await txn.rawQuery('PRAGMA table_info($table)');
  final columns = info.map((r) => r['name'] as String).toSet();
  for (final row in rows) {
    if (row.keys.toSet().length != columns.length ||
        !columns.containsAll(row.keys)) {
      throw FormatException('$table 字段不完整或包含未知字段');
    }
    for (final column in info) {
      final value = row[column['name']];
      if (value == null && column['notnull'] == 1) {
        throw FormatException('$table 的 ${column['name']} 不能为空');
      }
      if (value != null &&
          ((column['type'] == 'INTEGER' && value is! int) ||
              (column['type'] == 'TEXT' && value is! String))) {
        throw FormatException('$table 的 ${column['name']} 类型无效');
      }
    }
  }
}

/// 检查数据类型之外的关联、日期及周期不变量。
void _validateBackup(BackupData backup) {
  if (backup.manifest['transaction_count'] != backup.transactions.length) {
    throw const FormatException('流水数量不符');
  }
  final categories = {
    for (final category in backup.categories) category['id']: category,
  };
  final rules = {for (final rule in backup.rules) rule['id']: rule};
  final transactionIds = <Object?>{};
  final occurrences = <String>{};
  final transactionOccurrences = <String>{};
  final settingKeys = <String>{};
  if (categories.length != backup.categories.length ||
      rules.length != backup.rules.length) {
    throw const FormatException('分类或规则标识重复');
  }
  for (final setting in backup.settings) {
    final key = setting['key'] as String;
    if (key.isEmpty || !settingKeys.add(key)) {
      throw const FormatException('设置名称为空或重复');
    }
    if (key == 'recent_category_colors') {
      final colors = jsonDecode(setting['value'] as String);
      if (colors is! List ||
          colors.length > 8 ||
          colors.any(
            (value) => value is! int || value < 0 || value > 0xffffffff,
          )) {
        throw const FormatException('最近使用颜色设置无效');
      }
    }
  }
  for (final category in backup.categories) {
    if ((category['id'] as String).isEmpty ||
        (category['name'] as String).trim().isEmpty ||
        (category['icon_key'] as String).isEmpty) {
      throw const FormatException('分类信息无效');
    }
  }
  for (final rule in backup.rules) {
    final mode = rule['month_day_mode'];
    final dom = rule['day_of_month'];
    final moy = rule['month_of_year'];
    if ((rule['id'] as String).isEmpty ||
        categories[rule['category_id']]?['type'] != rule['type'] ||
        (rule['anchor_index'] as int) > (rule['next_index'] as int) ||
        DateTime.tryParse(rule['anchor_local'] as String) == null ||
        !['exact', 'first', 'last'].contains(mode) ||
        (dom != null && (dom is! int || dom < 1 || dom > 31)) ||
        (moy != null && (moy is! int || moy < 1 || moy > 12)) ||
        (rule['end_date'] != null &&
            DateTime.tryParse(rule['end_date'] as String) == null)) {
      throw const FormatException('自动记账规则无效');
    }
  }
  for (final item in backup.processed) {
    final rule = rules[item['rule_id']];
    final key = '${item['rule_id']}:${item['occurrence_index']}';
    if (rule == null ||
        (item['occurrence_index'] as int) < 0 ||
        (item['occurrence_index'] as int) >= (rule['next_index'] as int) ||
        !occurrences.add(key)) {
      throw const FormatException('自动记账期次无效');
    }
  }
  for (final row in backup.transactions) {
    if ((row['id'] as String).isEmpty ||
        !transactionIds.add(row['id']) ||
        categories[row['category_id']]?['type'] != row['type'] ||
        DateTime.tryParse(row['occurred_local'] as String) == null ||
        (row['edited_local'] != null &&
            DateTime.tryParse(row['edited_local'] as String) == null)) {
      throw const FormatException('流水标识、分类或日期无效');
    }
    final ruleId = row['rule_id'];
    if (ruleId != null) {
      final key = '$ruleId:${row['occurrence_index']}';
      if (row['occurrence_index'] is! int ||
          (row['occurrence_index'] as int) < 0 ||
          row['recurrence_snapshot'] is! String ||
          !transactionOccurrences.add(key)) {
        throw const FormatException('自动记账流水无效');
      }
      final snapshot = _object(
        jsonDecode(row['recurrence_snapshot'] as String),
      );
      if (!['day', 'week', 'month', 'year'].contains(snapshot['unit']) ||
          snapshot['interval'] is! int ||
          (snapshot['interval'] as int) <= 0 ||
          snapshot['anchor'] is! String ||
          DateTime.tryParse(snapshot['anchor'] as String) == null) {
        throw const FormatException('自动记账周期说明无效');
      }
      if (backup.manifest['full'] == true &&
          rules.containsKey(ruleId) &&
          !occurrences.contains(key)) {
        throw const FormatException('自动记账流水的期次缺失');
      }
    } else if (row['occurrence_index'] != null ||
        row['recurrence_snapshot'] != null) {
      throw const FormatException('普通流水的周期字段无效');
    }
  }
}

bool _equal(Map<String, Object?> a, Map<String, Object?> b) =>
    a.length == b.length && a.keys.every((k) => a[k] == b[k]);
