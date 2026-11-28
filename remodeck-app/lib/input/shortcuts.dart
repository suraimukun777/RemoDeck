import 'package:flutter/material.dart';

/// A one-tap shortcut. [labelKey] is an id resolved via `kShortcutLabels`.
/// [keys] are protocol key names (PROTOCOL §6.2–6.3): one key is sent as
/// `key_press`, several as `key_combo`.
class Shortcut {
  const Shortcut(this.labelKey, this.icon, this.keys);
  final String labelKey;
  final IconData icon;
  final List<String> keys;
}

/// Shortcuts for the Mac's OS; `macos` uses `cmd`, anything else `ctrl`.
List<Shortcut> shortcutsFor(String? os) {
  final m = os == 'macos' ? 'cmd' : 'ctrl';
  return [
    Shortcut('copy', Icons.copy, [m, 'c']),
    Shortcut('paste', Icons.paste, [m, 'v']),
    Shortcut('cut', Icons.content_cut, [m, 'x']),
    Shortcut('undo', Icons.undo, [m, 'z']),
    Shortcut('redo', Icons.redo, [m, 'shift', 'z']),
    Shortcut('select_all', Icons.select_all, [m, 'a']),
    Shortcut('save', Icons.save, [m, 's']),
    Shortcut('find', Icons.search, [m, 'f']),
    Shortcut('new_tab', Icons.add_box_outlined, [m, 't']),
    Shortcut('close_tab', Icons.tab_unselected, [m, 'w']),
    const Shortcut('app_switch', Icons.swap_horiz, ['app_switch']),
    const Shortcut('desktop_left', Icons.arrow_back, ['ctrl', 'left']),
    const Shortcut('desktop_right', Icons.arrow_forward, ['ctrl', 'right']),
    const Shortcut('mission_control', Icons.dashboard, ['mission_control']),
  ];
}
