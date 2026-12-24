import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/domain/money.dart';

void main() {
  test('金额以分精确解析和计算', () {
    expect(parseMoneyExpression('12.34'), 1234);
    expect(parseMoneyExpression('0.01'), 1);
    expect(parseMoneyExpression('0.10+0.20'), 30);
    expect(parseMoneyExpression('20-7.66'), 1234);
    expect(formatMoney(1234), '12.34');
    expect(formatMoney(-1), '-0.01');
  });
  test('拒绝不完整、超精度和非正数金额', () {
    for (final value in ['', '1+', '1.234', '1-2', '0', '1..2']) {
      expect(() => parseMoneyExpression(value), throwsFormatException);
    }
  });
}
