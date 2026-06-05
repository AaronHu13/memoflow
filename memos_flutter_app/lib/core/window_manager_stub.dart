import 'package:flutter/widgets.dart';

/// Stub for window_manager package after desktop removal.
/// DragToMoveArea renders as a transparent pass-through on mobile.
class DragToMoveArea extends StatelessWidget {
  const DragToMoveArea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Stub mixin for WindowListener from window_manager package.
mixin WindowListener {
  void onWindowFocus() {}
  void onWindowBlur() {}
  void onWindowMaximize() {}
  void onWindowUnmaximize() {}
  void onWindowMinimize() {}
  void onWindowRestore() {}
  void onWindowResize() {}
  void onWindowMove() {}
  void onWindowClose() {}
  void onWindowMoved() {}
  void onWindowResized() {}
  void onWindowEnterFullScreen() {}
  void onWindowLeaveFullScreen() {}
  void onWindowEvent(String eventName) {}
  void onWindowDocked() {}
  void onWindowUndocked() {}
}

/// Stub WindowManager singleton that does nothing on mobile.
final windowManager = _WindowManagerStub();

class _WindowManagerStub {
  Future<bool> isVisible() async => true;
  Future<bool> isMaximized() async => false;
  Future<void> setSkipTaskbar(bool skip) async {}
  Future<void> hide() async {}
  Future<void> show() async {}
  Future<void> focus() async {}
  Future<void> minimize() async {}
  Future<void> maximize() async {}
  Future<void> unmaximize() async {}
  void addListener(dynamic listener) {}
  void removeListener(dynamic listener) {}
}
