/// 将元为单位的加减表达式精确转换为分。
int parseMoneyExpression(String expression) {
  final parts = expression.split(RegExp(r'(?=[+-])'));
  if (parts.isEmpty ||
      expression.isEmpty ||
      !RegExp(r'^\d+(?:\.\d{1,2})?(?:[+-]\d+(?:\.\d{1,2})?)*$')
          .hasMatch(expression)) {
    throw const FormatException('请输入完整的金额表达式，最多保留两位小数');
  }
  var total = BigInt.zero;
  for (final part in parts) {
    final negative = part.startsWith('-');
    final number = part.startsWith('-') || part.startsWith('+')
        ? part.substring(1)
        : part;
    final decimal = number.split('.');
    final cents =
        BigInt.parse(decimal.first) * BigInt.from(100) +
        BigInt.parse(decimal.length == 2 ? decimal[1].padRight(2, '0') : '0');
    total += negative ? -cents : cents;
  }
  if (total <= BigInt.zero || total > BigInt.parse('9223372036854775807')) {
    throw const FormatException('金额必须大于零且不超过存储范围');
  }
  return total.toInt();
}

/// 将整数分格式化为两位小数的元。
String formatMoney(int cents) {
  final absolute = BigInt.from(cents).abs();
  final sign = cents < 0 ? '-' : '';
  return '$sign${absolute ~/ BigInt.from(100)}.${(absolute % BigInt.from(100)).toString().padLeft(2, '0')}';
}
