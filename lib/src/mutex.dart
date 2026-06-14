import 'dart:async';

/// 进程内并发锁，基于 `Completer` 实现。
///
/// **内部使用**：本类不在公共 API（`app_data_migrations.dart`）中导出，
/// 业务层不应直接使用。仅用于 [MigrationRunner] 内部，
/// 防御同一 Runner 实例上多次 await run() 的并发。
///
/// 不能阻止跨进程并发——跨进程并发由 [MigrationLock] 处理。
class Mutex {
  Completer<void>? _completer;

  /// 在持锁状态下执行 [action]，串行化所有调用。
  Future<T> synchronized<T>(Future<T> Function() action) async {
    while (_completer != null) {
      await _completer!.future;
    }
    _completer = Completer<void>();
    try {
      return await action();
    } finally {
      final c = _completer;
      _completer = null;
      c?.complete();
    }
  }
}
