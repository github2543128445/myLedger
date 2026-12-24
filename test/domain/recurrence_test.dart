import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/domain/recurrence.dart';

void main() {
  test('按月指定日期时，遇无该日期的短月跳过不记账', () {
    final anchor = DateTime(2024, 1, 31, 12, 30);
    expect(
      recurrenceAt(anchor, RecurrenceUnit.month, 1, 0, dayOfMonth: 31),
      DateTime(2024, 1, 31, 12, 30),
    );
    expect(
      recurrenceAt(anchor, RecurrenceUnit.month, 1, 1, dayOfMonth: 31),
      isNull,
    );
    expect(
      recurrenceAt(anchor, RecurrenceUnit.month, 1, 2, dayOfMonth: 31),
      DateTime(2024, 3, 31, 12, 30),
    );
    expect(
      recurrenceAt(anchor, RecurrenceUnit.month, 1, 3, dayOfMonth: 31),
      isNull,
    );
    // 平年 2 月无 29、30 日均跳过
    final nonLeap = DateTime(2025, 1, 29, 9, 0);
    expect(
      recurrenceAt(nonLeap, RecurrenceUnit.month, 1, 1, dayOfMonth: 29),
      isNull,
    );
    expect(
      recurrenceAt(nonLeap, RecurrenceUnit.month, 1, 1, dayOfMonth: 30),
      isNull,
    );
  });

  test('按月支持每月第一天与每月最后一天特殊选择', () {
    final anchor = DateTime(2024, 1, 31, 10, 0);
    expect(
      recurrenceAt(
        anchor,
        RecurrenceUnit.month,
        1,
        1,
        monthDayMode: MonthDayMode.last,
      ),
      DateTime(2024, 2, 29, 10, 0),
    );
    expect(
      recurrenceAt(
        anchor,
        RecurrenceUnit.month,
        1,
        3,
        monthDayMode: MonthDayMode.last,
      ),
      DateTime(2024, 4, 30, 10, 0),
    );
    expect(
      recurrenceAt(
        anchor,
        RecurrenceUnit.month,
        1,
        1,
        monthDayMode: MonthDayMode.first,
      ),
      DateTime(2024, 2, 1, 10, 0),
    );
  });

  test('按年指定具体日期，闰日非闰年跳过', () {
    final leap = DateTime(2024, 2, 29, 8, 30);
    expect(
      recurrenceAt(
        leap,
        RecurrenceUnit.year,
        1,
        1,
        monthOfYear: 2,
        dayOfMonth: 29,
      ),
      isNull,
    );
    expect(
      recurrenceAt(
        leap,
        RecurrenceUnit.year,
        1,
        4,
        monthOfYear: 2,
        dayOfMonth: 29,
      ),
      DateTime(2028, 2, 29, 8, 30),
    );
    expect(
      recurrenceAt(
        DateTime(2024, 6, 18, 9, 0),
        RecurrenceUnit.year,
        1,
        2,
        monthOfYear: 6,
        dayOfMonth: 18,
      ),
      DateTime(2026, 6, 18, 9, 0),
    );
    expect(
      () => recurrenceAt(leap, RecurrenceUnit.day, 0, 0),
      throwsArgumentError,
    );
  });
}
