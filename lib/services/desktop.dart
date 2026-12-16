import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:hotkey_manager/hotkey_manager.dart';

/// System-wide hotkeys (work even when another app, e.g. OBS/Zoom, has focus).
/// All use Ctrl+Alt+<key>.
class DesktopHotkeys {
  final List<HotKey> _keys = [];

  Future<void> register(Map<PhysicalKeyboardKey, VoidCallback> map) async {
    if (!Platform.isWindows) return;
    for (final e in map.entries) {
      final k = HotKey(
        key: e.key,
        modifiers: [HotKeyModifier.control, HotKeyModifier.alt],
        scope: HotKeyScope.system,
      );
      try {
        await hotKeyManager.register(k, keyDownHandler: (_) => e.value());
        _keys.add(k);
      } catch (_) {}
    }
  }

  Future<void> dispose() async {
    for (final k in _keys) {
      try {
        await hotKeyManager.unregister(k);
      } catch (_) {}
    }
    _keys.clear();
  }
}
