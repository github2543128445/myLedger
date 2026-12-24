import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'schema.dart';
import '../domain/recurrence.dart';

import 'dart:convert';

/// 负责本地账单的持久化，所有金额均以分为单位。
class Ledger {
  Ledger(this.db);
  final Database db;
  static const _uuid = Uuid();

  /// 创建或打开数据库，并在首次创建时提供默认分类。
  static Future<Ledger> open({
    DatabaseFactory? factory,
    String? databasePath,
  }) async {
    final f = factory ?? databaseFactory;
    final location =
        databasePath ??
        path.join(await f.getDatabasesPath(), 'my_accounting.db');
    final db = await f.openDatabase(
      location,
      options: OpenDatabaseOptions(
        version: 3,
        singleInstance: databasePath != inMemoryDatabasePath,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await db.execute(
              'ALTER TABLE recurrence_rules ADD COLUMN anchor_index INTEGER NOT NULL DEFAULT 0 CHECK(anchor_index >= 0)',
            );
          }
          if (oldVersion < 3) {
            await db.execute(
              "ALTER TABLE recurrence_rules ADD COLUMN month_day_mode TEXT NOT NULL DEFAULT 'exact' CHECK(month_day_mode IN ('exact', 'first', 'last'))",
            );
            await db.execute(
              'ALTER TABLE recurrence_rules ADD COLUMN day_of_month INTEGER',
            );
            await db.execute(
              'ALTER TABLE recurrence_rules ADD COLUMN month_of_year INTEGER',
            );
            await db.execute(
              'ALTER TABLE transactions ADD COLUMN edited_local TEXT',
            );
          }
        },
        onCreate: (db, version) async {
          for (final sql in schemaStatements) {
            await db.execute(sql);
          }
          for (final type in ['expense', 'income']) {
            final names = type == 'expense'
                ? [
                    '餐饮',
                    '交通',
                    '服饰',
                    '日用品',
                    '住房',
                    '通讯',
                    '娱乐',
                    '运动',
                    '医疗',
                    '社交',
                    '电子设备',
                    '投资',
                    '其它支出',
                    '与她',
                    '旅游',
                  ]
                : ['工资', '兼职', '理财', '礼金', '报销', '奖金', '其它收入'];
            for (var i = 0; i < names.length; i++) {
              await db.insert('categories', {
                'id': _uuid.v4(),
                'type': type,
                'name': names[i],
                'icon_kind': 'builtin',
                'icon_key': names[i],
                'color': type == 'expense' ? 0xffef6253 : 0xff35c77a,
                'sort_order': i,
                'hidden': 0,
              });
            }
          }
        },
      ),
    );
    return Ledger(db);
  }

  /// 返回可用于新增流水的分类，包含历史分类时可关闭过滤。
  Future<List<Map<String, Object?>>> categories(
    String type, {
    bool includeHidden = false,
  }) => db.query(
    'categories',
    where: includeHidden ? 'type = ?' : 'type = ? AND hidden = 0',
    whereArgs: [type],
    orderBy: 'sort_order, rowid',
  );

  /// 新增或编辑分类，历史流水通过分类 ID 同步显示更新。
  Future<String> saveCategory({
    String? id,
    required String type,
    required String name,
    required String iconKind,
    required String iconKey,
    required int color,
  }) async {
    if (name.trim().isEmpty || iconKey.trim().isEmpty) {
      throw ArgumentError('分类名称和图标不能为空');
    }
    final data = {
      'type': type,
      'name': name.trim(),
      'icon_kind': iconKind,
      'icon_key': iconKey,
      'color': color,
    };
    if (id == null) {
      id = _uuid.v4();
      final order = Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COALESCE(MAX(sort_order), -1) + 1 FROM categories WHERE type = ?',
          [type],
        ),
      )!;
      await db.insert('categories', {
        ...data,
        'id': id,
        'sort_order': order,
        'hidden': 0,
      });
    } else {
      final count = await db.update(
        'categories',
        data,
        where: 'id = ? AND type = ?',
        whereArgs: [id, type],
      );
      if (count != 1) throw StateError('分类不存在');
    }
    return id;
  }

  /// 被流水或规则引用的分类隐藏，未引用的分类直接删除。
  Future<void> deleteCategory(String id) => db.transaction((txn) async {
    final count = Sqflite.firstIntValue(
      await txn.rawQuery(
        '''
      SELECT (SELECT COUNT(*) FROM transactions WHERE category_id = ?) +
             (SELECT COUNT(*) FROM recurrence_rules WHERE category_id = ?)
    ''',
        [id, id],
      ),
    )!;
    if (count > 0) {
      await txn.update(
        'categories',
        {'hidden': 1},
        where: 'id = ?',
        whereArgs: [id],
      );
    } else {
      await txn.delete('categories', where: 'id = ?', whereArgs: [id]);
    }
  });

  /// 按界面顺序原子更新分类排序。
  Future<void> reorderCategories(List<String> ids) =>
      db.transaction((txn) async {
        for (var i = 0; i < ids.length; i++) {
          await txn.update(
            'categories',
            {'sort_order': i},
            where: 'id = ?',
            whereArgs: [ids[i]],
          );
        }
      });

  /// 读取最近用于分类的颜色，顺序从最近到最早。
  Future<List<int>> recentCategoryColors() async {
    final rows = await db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['recent_category_colors'],
    );
    if (rows.isEmpty) return [];
    return (jsonDecode(rows.single['value'] as String) as List).cast<int>();
  }

  /// 保存最近使用的分类颜色，供之后的取色操作使用。
  Future<void> rememberCategoryColor(int color) => db.transaction((txn) async {
    final rows = await txn.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['recent_category_colors'],
    );
    final colors = rows.isEmpty
        ? <int>[]
        : (jsonDecode(rows.single['value'] as String) as List)
              .cast<int>()
              .toList();
    colors.remove(color);
    colors.insert(0, color);
    await txn.insert('settings', {
      'key': 'recent_category_colors',
      'value': jsonEncode(colors.take(8).toList()),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });

  /// 查询指定日期范围，末尾为排他边界。
  Future<List<Map<String, Object?>>> entries(DateTime start, DateTime end) =>
      db.rawQuery(
        '''
    SELECT t.*, c.name AS category_name, c.icon_kind, c.icon_key, c.color
    FROM transactions t JOIN categories c ON c.id = t.category_id
    WHERE t.occurred_local >= ? AND t.occurred_local < ?
    ORDER BY t.occurred_local DESC, t.created_at DESC
  ''',
        [start.toIso8601String(), end.toIso8601String()],
      );

  /// 按 ID 查询单条流水及其分类信息，用于详情页编辑后刷新。
  Future<Map<String, Object?>?> entryById(String id) async {
    final rows = await db.rawQuery(
      '''
    SELECT t.*, c.name AS category_name, c.icon_kind, c.icon_key, c.color
    FROM transactions t JOIN categories c ON c.id = t.category_id
    WHERE t.id = ?
  ''',
      [id],
    );
    return rows.isEmpty ? null : rows.single;
  }

  /// 按备注、分类、日期及金额组合检索，包含隐藏分类的历史流水。
  Future<List<Map<String, Object?>>> searchEntries({
    String keyword = '',
    String? categoryId,
    DateTime? start,
    DateTime? end,
    int? minCents,
    int? maxCents,
  }) {
    final clauses = <String>[];
    final args = <Object>[];
    if (keyword.isNotEmpty) {
      clauses.add('instr(t.note, ?) > 0');
      args.add(keyword);
    }
    if (categoryId != null) {
      clauses.add('t.category_id = ?');
      args.add(categoryId);
    }
    if (start != null) {
      clauses.add('t.occurred_local >= ?');
      args.add(DateTime(start.year, start.month, start.day).toIso8601String());
    }
    if (end != null) {
      clauses.add('t.occurred_local < ?');
      args.add(DateTime(end.year, end.month, end.day + 1).toIso8601String());
    }
    if (minCents != null) {
      clauses.add('t.amount_cents >= ?');
      args.add(minCents);
    }
    if (maxCents != null) {
      clauses.add('t.amount_cents <= ?');
      args.add(maxCents);
    }
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';
    return db.rawQuery(
      '''SELECT t.*, c.name AS category_name, c.icon_kind, c.icon_key, c.color
      FROM transactions t JOIN categories c ON c.id = t.category_id $where
      ORDER BY t.occurred_local DESC, t.created_at DESC''',
      args,
    );
  }

  /// 保存新流水或更新已有流水。编辑已有流水时会记录修改日期，与自动记账规则解耦展示。
  Future<String> saveEntry({
    String? id,
    required String type,
    required int cents,
    required String categoryId,
    required String note,
    required DateTime occurred,
    DateTime? editedAt,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final data = <String, Object?>{
      'type': type,
      'amount_cents': cents,
      'category_id': categoryId,
      'note': note,
      'occurred_local': occurred.toIso8601String(),
      'offset_minutes': occurred.timeZoneOffset.inMinutes,
      'updated_at': now,
    };
    if (id == null) {
      id = _uuid.v4();
      await db.insert('transactions', {
        ...data,
        'id': id,
        'created_at': now,
        'edited_local': null,
      });
    } else {
      final count = await db.update(
        'transactions',
        {
          ...data,
          'edited_local': (editedAt ?? DateTime.now()).toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      if (count != 1) throw StateError('流水不存在');
    }
    return id;
  }

  /// 删除指定流水并返回原数据，供短暂撤销时恢复。
  Future<Map<String, Object?>> deleteEntry(String id) =>
      db.transaction((txn) async {
        final rows = await txn.query(
          'transactions',
          where: 'id = ?',
          whereArgs: [id],
        );
        if (rows.length != 1) throw StateError('流水不存在');
        await txn.delete('transactions', where: 'id = ?', whereArgs: [id]);
        return rows.single;
      });

  /// 恢复刚删除的流水并保留原始标识和时间。
  Future<void> restoreEntry(Map<String, Object?> row) async {
    await db.insert('transactions', row);
  }

  /// 新建规则并原子补记起始时间至当前的到期流水；当 [recordImmediately] 为真且当前未补记出流水时，立刻按当前时间记一笔。
  Future<String> createRule({
    required String type,
    required int cents,
    required String categoryId,
    required String note,
    required DateTime anchor,
    required RecurrenceUnit unit,
    required int interval,
    MonthDayMode monthDayMode = MonthDayMode.exact,
    int? dayOfMonth,
    int? monthOfYear,
    DateTime? endDate,
    bool recordImmediately = false,
    DateTime? now,
  }) async {
    if (interval <= 0 || cents <= 0) throw ArgumentError('金额和周期间隔必须大于零');
    if (dayOfMonth != null && (dayOfMonth < 1 || dayOfMonth > 31)) {
      throw ArgumentError('日期必须在 1 到 31 之间');
    }
    if (monthOfYear != null && (monthOfYear < 1 || monthOfYear > 12)) {
      throw ArgumentError('月份必须在 1 到 12 之间');
    }
    if (endDate != null &&
        DateTime(
          endDate.year,
          endDate.month,
          endDate.day,
        ).isBefore(DateTime(anchor.year, anchor.month, anchor.day))) {
      throw ArgumentError('结束日期不能早于起始日期');
    }
    final resolvedMode = unit == RecurrenceUnit.month
        ? monthDayMode
        : MonthDayMode.exact;
    final resolvedDay = switch (unit) {
      RecurrenceUnit.month =>
        resolvedMode == MonthDayMode.exact ? (dayOfMonth ?? anchor.day) : null,
      RecurrenceUnit.year => dayOfMonth ?? anchor.day,
      _ => null,
    };
    final resolvedMonth = unit == RecurrenceUnit.year
        ? (monthOfYear ?? anchor.month)
        : null;
    final id = _uuid.v4();
    final currentTime = now ?? DateTime.now();
    final timestamp = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      await txn.insert('recurrence_rules', {
        'id': id,
        'type': type,
        'amount_cents': cents,
        'category_id': categoryId,
        'note': note,
        'anchor_local': anchor.toIso8601String(),
        'anchor_offset_minutes': anchor.timeZoneOffset.inMinutes,
        'unit': unit.name,
        'interval_count': interval,
        'month_day_mode': resolvedMode.name,
        'day_of_month': resolvedDay,
        'month_of_year': resolvedMonth,
        'end_date': endDate == null
            ? null
            : DateTime(
                endDate.year,
                endDate.month,
                endDate.day,
              ).toIso8601String(),
        'state': 'active',
        'next_index': 0,
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      final rule = (await txn.query(
        'recurrence_rules',
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      final generated = await _advanceRule(
        txn,
        rule,
        currentTime,
        generate: true,
      );
      if (recordImmediately && generated == 0) {
        await txn.insert('transactions', {
          'id': _uuid.v4(),
          'type': type,
          'amount_cents': cents,
          'category_id': categoryId,
          'note': note,
          'occurred_local': currentTime.toIso8601String(),
          'offset_minutes': currentTime.timeZoneOffset.inMinutes,
          'created_at': timestamp,
          'updated_at': timestamp,
          'edited_local': null,
          'rule_id': null,
          'occurrence_index': null,
          'recurrence_snapshot': null,
        });
      }
    });
    return id;
  }

  /// 在同一事务内生成到期流水并推进期次，重复运行不会重复生成。
  Future<void> catchUp({DateTime? now}) => db.transaction((txn) async {
    final rules = await txn.query(
      'recurrence_rules',
      where: "state = 'active'",
    );
    for (final rule in rules) {
      await _advanceRule(txn, rule, now ?? DateTime.now(), generate: true);
    }
  });

  Future<int> _advanceRule(
    Transaction txn,
    Map<String, Object?> rule,
    DateTime now, {
    required bool generate,
  }) async {
    final anchor = DateTime.parse(rule['anchor_local'] as String);
    final unit = RecurrenceUnit.values.byName(rule['unit'] as String);
    final interval = rule['interval_count'] as int;
    final monthDayMode = MonthDayMode.values.byName(
      (rule['month_day_mode'] as String?) ?? 'exact',
    );
    final dayOfMonth = rule['day_of_month'] as int?;
    final monthOfYear = rule['month_of_year'] as int?;
    final end = rule['end_date'] == null
        ? null
        : DateTime.parse(rule['end_date'] as String);
    final anchorIndex = rule['anchor_index'] as int;
    var index = rule['next_index'] as int;
    var state = rule['state'] as String;
    var generatedCount = 0;
    while (true) {
      final slotOffset = index - anchorIndex;
      final due = recurrenceSlotAt(
        anchor,
        unit,
        interval,
        slotOffset,
        monthDayMode: monthDayMode,
        dayOfMonth: dayOfMonth,
        monthOfYear: monthOfYear,
      );
      if (due == null) {
        if (end != null &&
            nextValidOccurrence(
                  anchor,
                  unit,
                  interval,
                  slotOffset,
                  monthDayMode: monthDayMode,
                  dayOfMonth: dayOfMonth,
                  monthOfYear: monthOfYear,
                  endDate: end,
                ) ==
                null) {
          state = 'ended';
          break;
        }
        final ceiling = recurrenceSlotCeiling(
          anchor,
          unit,
          interval,
          slotOffset,
          monthOfYear: monthOfYear,
        );
        if (ceiling.isAfter(now)) break;
        index++;
        continue;
      }
      if (end != null && DateTime(due.year, due.month, due.day).isAfter(end)) {
        state = 'ended';
        break;
      }
      if (due.isAfter(now)) break;
      if (generate) {
        await txn.insert('processed_occurrences', {
          'rule_id': rule['id'],
          'occurrence_index': index,
        });
        final timestamp = DateTime.now().toUtc().toIso8601String();
        await txn.insert('transactions', {
          'id': _uuid.v4(),
          'type': rule['type'],
          'amount_cents': rule['amount_cents'],
          'category_id': rule['category_id'],
          'note': rule['note'],
          'occurred_local': due.toIso8601String(),
          'offset_minutes': due.timeZoneOffset.inMinutes,
          'created_at': timestamp,
          'updated_at': timestamp,
          'edited_local': null,
          'rule_id': rule['id'],
          'occurrence_index': index,
          'recurrence_snapshot': jsonEncode({
            'unit': unit.name,
            'interval': interval,
            'anchor': anchor.toIso8601String(),
            'month_day_mode': monthDayMode.name,
            'day_of_month': dayOfMonth,
            'month_of_year': monthOfYear,
            'end_date': rule['end_date'],
          }),
        });
        generatedCount++;
      }
      index++;
    }
    if (state == 'active' &&
        end != null &&
        nextValidOccurrence(
              anchor,
              unit,
              interval,
              index - anchorIndex,
              monthDayMode: monthDayMode,
              dayOfMonth: dayOfMonth,
              monthOfYear: monthOfYear,
              endDate: end,
            ) ==
            null) {
      state = 'ended';
    }
    await txn.update(
      'recurrence_rules',
      {'next_index': index, 'state': state},
      where: 'id = ?',
      whereArgs: [rule['id']],
    );
    return generatedCount;
  }

  /// 列出未删除的规则，使用 LEFT JOIN 确保历史或旧数据规则均可见。
  Future<List<Map<String, Object?>>> rules() => db.rawQuery('''
    SELECT r.*, COALESCE(c.name, '未知分类') AS category_name, c.icon_kind, c.icon_key, c.color
    FROM recurrence_rules r
    LEFT JOIN categories c ON c.id = r.category_id
    WHERE r.state != 'deleted'
    ORDER BY r.created_at DESC
  ''');

  /// 修改规则前先结算旧规则，新的锚点与周期只影响之后的期次。
  Future<void> updateRule({
    required String id,
    required String type,
    required int cents,
    required String categoryId,
    required String note,
    required DateTime anchor,
    required RecurrenceUnit unit,
    required int interval,
    MonthDayMode monthDayMode = MonthDayMode.exact,
    int? dayOfMonth,
    int? monthOfYear,
    DateTime? endDate,
    DateTime? now,
  }) async {
    final currentTime = now ?? DateTime.now();
    if (interval <= 0 || cents <= 0) throw ArgumentError('金额和周期间隔必须大于零');
    if (dayOfMonth != null && (dayOfMonth < 1 || dayOfMonth > 31)) {
      throw ArgumentError('日期必须在 1 到 31 之间');
    }
    if (monthOfYear != null && (monthOfYear < 1 || monthOfYear > 12)) {
      throw ArgumentError('月份必须在 1 到 12 之间');
    }
    if (endDate != null &&
        DateTime(
          endDate.year,
          endDate.month,
          endDate.day,
        ).isBefore(DateTime(anchor.year, anchor.month, anchor.day))) {
      throw ArgumentError('结束日期不能早于起始日期');
    }
    final resolvedMode = unit == RecurrenceUnit.month
        ? monthDayMode
        : MonthDayMode.exact;
    final resolvedDay = switch (unit) {
      RecurrenceUnit.month =>
        resolvedMode == MonthDayMode.exact ? (dayOfMonth ?? anchor.day) : null,
      RecurrenceUnit.year => dayOfMonth ?? anchor.day,
      _ => null,
    };
    final resolvedMonth = unit == RecurrenceUnit.year
        ? (monthOfYear ?? anchor.month)
        : null;
    await db.transaction((txn) async {
      var rule = (await txn.query(
        'recurrence_rules',
        where: 'id = ?',
        whereArgs: [id],
      )).single;
      if (rule['state'] == 'deleted') throw StateError('规则已删除');
      final existingMode = (rule['month_day_mode'] as String?) ?? 'exact';
      final scheduleChanged =
          rule['anchor_local'] != anchor.toIso8601String() ||
          rule['unit'] != unit.name ||
          rule['interval_count'] != interval ||
          existingMode != resolvedMode.name ||
          rule['day_of_month'] != resolvedDay ||
          rule['month_of_year'] != resolvedMonth;
      if (scheduleChanged && !anchor.isAfter(currentTime)) {
        throw ArgumentError('修改周期时，新的起始时间必须晚于当前时间');
      }
      if (rule['state'] == 'active') {
        await _advanceRule(txn, rule, currentTime, generate: true);
        rule = (await txn.query(
          'recurrence_rules',
          where: 'id = ?',
          whereArgs: [id],
        )).single;
      }
      await txn.update(
        'recurrence_rules',
        {
          'type': type,
          'amount_cents': cents,
          'category_id': categoryId,
          'note': note,
          'anchor_local': anchor.toIso8601String(),
          'anchor_offset_minutes': anchor.timeZoneOffset.inMinutes,
          'anchor_index': scheduleChanged
              ? rule['next_index']
              : rule['anchor_index'],
          'unit': unit.name,
          'interval_count': interval,
          'month_day_mode': resolvedMode.name,
          'day_of_month': resolvedDay,
          'month_of_year': resolvedMonth,
          'end_date': endDate == null
              ? null
              : DateTime(
                  endDate.year,
                  endDate.month,
                  endDate.day,
                ).toIso8601String(),
          'state': rule['state'] == 'paused' ? 'paused' : 'active',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  /// 暂停或恢复规则，恢复时跳过暂停期间的期次。
  Future<void> setRulePaused(String id, bool paused, {DateTime? now}) =>
      db.transaction((txn) async {
        final rule = (await txn.query(
          'recurrence_rules',
          where: 'id = ?',
          whereArgs: [id],
        )).single;
        final state = rule['state'] as String;
        if (paused && state == 'active') {
          await _advanceRule(txn, rule, now ?? DateTime.now(), generate: true);
          await txn.update(
            'recurrence_rules',
            {'state': 'paused'},
            where: "id = ? AND state = 'active'",
            whereArgs: [id],
          );
        } else if (!paused && state == 'paused') {
          await _advanceRule(txn, rule, now ?? DateTime.now(), generate: false);
          await txn.update(
            'recurrence_rules',
            {'state': 'active'},
            where: "id = ? AND state = 'paused'",
            whereArgs: [id],
          );
        } else {
          throw StateError('规则状态不允许此操作');
        }
      });

  /// 删除规则时保留历史流水和期次信息。
  Future<void> deleteRule(String id) async {
    await db.update(
      'recurrence_rules',
      {'state': 'deleted'},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
