/// Stub for local_notifier package after desktop removal.
/// These types are used in Windows-only code paths that never execute on mobile.

enum ShortcutPolicy { requireCreate, ignore }

class LocalNotification {
  LocalNotification({
    this.title = '',
    this.body = '',
    this.silent = false,
  });

  final String title;
  final String body;
  final bool silent;

  void Function()? onClick;
  void Function(dynamic reason)? onClose;

  Future<void> show() async {}
  Future<void> destroy() async {}
}

final localNotifier = _LocalNotifierStub();

class _LocalNotifierStub {
  Future<void> setup({
    String appName = '',
    ShortcutPolicy shortcutPolicy = ShortcutPolicy.ignore,
  }) async {}
}
