/// 跨进程并发锁抽象。
///
/// 业务层必须提供实现，典型方案是基于 `dart:io` 的文件锁。
/// 框架不强制实现细节，业务层可使用：
/// - 文件锁（推荐，跨 Linux / macOS / Windows 通用）
/// - 命名信号量（平台特定）
/// - 系统服务（D-Bus 等）
///
/// 业务层可以选择不注入 lock（向 [MigrationRunner] 传入 null），
/// 此时仅依赖框架内部的 _Mutex 做进程内串行，无法阻止多窗口并发。
abstract interface class MigrationLock {
  /// 在持锁状态下执行 [action]，action 完成后自动释放锁。
  ///
  /// 实现必须保证：
  /// - 跨进程互斥（同一时间只有一个进程能进入 action）
  /// - 异常时正确释放锁
  /// - 阻塞等待而非直接失败（除非超出业务约定的超时）
  Future<T> synchronized<T>(Future<T> Function() action);
}
