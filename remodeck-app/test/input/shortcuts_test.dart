import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/input/shortcuts.dart';

void main() {
  test('mac shortcuts use cmd, others use ctrl', () {
    expect(shortcutsFor('macos').firstWhere((s) => s.labelKey == 'copy').keys, [
      'cmd',
      'c',
    ]);
    expect(
      shortcutsFor('windows').firstWhere((s) => s.labelKey == 'copy').keys,
      ['ctrl', 'c'],
    );
    expect(shortcutsFor(null).first.keys, ['ctrl', 'c']);
  });

  test('fixed shortcuts do not depend on os', () {
    final s = shortcutsFor('macos');
    List<String> k(String id) => s.firstWhere((x) => x.labelKey == id).keys;
    expect(k('app_switch'), ['app_switch']);
    expect(k('mission_control'), ['mission_control']);
    expect(k('desktop_left'), ['ctrl', 'left']);
    expect(k('desktop_right'), ['ctrl', 'right']);
    expect(s.length, 14);
  });
}
