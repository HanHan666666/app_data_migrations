import 'package:app_data_migrations/src/migration_lock.dart';

/// 空操作 [MigrationLock]，仅用于测试。
///
/// 直接执行 action，不做任何加锁。
class NoOpMigrationLock implements MigrationLock {
  @override
  Future<T> synchronized<T>(Future<T> Function() action) {
    return action();
  }
}
