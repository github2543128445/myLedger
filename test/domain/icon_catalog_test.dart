import 'package:flutter_test/flutter_test.dart';
import 'package:my_accounting/categories.dart';
import 'package:my_accounting/icon_catalog.dart';
import 'package:my_accounting/icon_labels.dart';

void main() {
  test('离线图标覆盖参考分类和生活场景，键不重复', () {
    final all = extendedIconGroups.values
        .expand((group) => group.keys)
        .toList();
    expect(all.length, all.toSet().length);
    expect(allCategoryIcons.length, greaterThanOrEqualTo(400));
    for (final key in [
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
      '宠物包',
      '工资',
      '兼职',
      '理财',
      '礼金',
      '报销',
      '奖金',
      '其它收入',
      '爱心信封',
    ]) {
      expect(allCategoryIcons.containsKey(key), isTrue, reason: key);
    }
    expect(
      extendedIconGroups.keys,
      containsAll(['食物餐饮', '交通出行', '家居生活', '家庭人物宠物']),
    );
    for (final key in all) {
      expect(
        RegExp(r'[\u4e00-\u9fff]').hasMatch(iconDisplayName(key)),
        isTrue,
        reason: key,
      );
    }
    expect(iconMatches('material:ramen_dining', '食物餐饮', '拉面'), isTrue);
    expect(iconMatches('material:pets', '家庭人物宠物', '猫'), isTrue);
    expect(iconMatches('material:subway', '交通出行', '地铁'), isTrue);
  });
}
