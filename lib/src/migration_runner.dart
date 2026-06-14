import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_exceptions.dart';
import 'package:app_data_migrations/src/migration_lock.dart';
import 'package:app_data_migrations/src/migration_result.dart';
import 'package:app_data_migrations/src/migration_state_repository.dart';
import 'package:app_data_migrations/src/mutex.dart';

/// 迁移调度器。
///
/// 使用方式：
/// ```dart
/// final runner = MigrationRunner(
///   repository: myRepo,
///   migrations: [V001X(), V002Y()],
///   lock: FileMigrationLock(File('/path/to/.migration.lock')),
/// );
/// final result = await runner.run();
/// ```
///
/// 详细语义见 [DESIGN.md](../../DESIGN.md) 第 5.3 节。
class MigrationRunner {
  /// 构造函数。
  ///
  /// - [repository]：状态持久化抽象，业务层注入
  /// - [migrations]：业务层手动维护的注册表，按列表顺序执行
  /// - [lock]：跨进程并发锁抽象，业务层注入实现（典型：文件锁）。
  ///   传入 null 时仅依赖框架内部的 [Mutex]，不阻止多窗口并发
  MigrationRunner({
    required MigrationStateRepository repository,
    required List<Migration> migrations,
    MigrationLock? lock,
  })  : _repository = repository,
        _migrations = List.unmodifiable(migrations),
        _lock = lock;

  final MigrationStateRepository _repository;
  final List<Migration> _migrations;
  final MigrationLock? _lock;
  final Mutex _mutex = Mutex();

  /// 执行所有未应用的迁移。
  ///
  /// 流程见 [DESIGN.md] 第 6.1 节。
  Future<MigrationResult> run() async {
    return _mutex.synchronized(() async {
      if (_lock != null) {
        return _lock!.synchronized(_runInternal);
      }
      return _runInternal();
    });
  }

  Future<MigrationResult> _runInternal() async {
    _assertNoIdConflicts();

    final applied = await _repository.loadApplied();
    final appliedSet = applied.toSet();

    final newApplied = <MigrationRecord>[];
    final skipped = <String>[];
    final overall = Stopwatch()..start();

    for (final migration in _migrations) {
      if (appliedSet.contains(migration.id)) {
        skipped.add(migration.id);
        continue;
      }
      final sw = Stopwatch()..start();
      try {
        await migration.up();
      } on MigrationFailedException {
        rethrow;
      } catch (e, st) {
        throw MigrationFailedException(
          failedMigrationId: migration.id,
          failedMigrationDescription: migration.description,
          cause: e,
          stackTrace: st,
        );
      }
      sw.stop();
      await _repository.markApplied(migration.id);
      newApplied.add(
        MigrationRecord(
          id: migration.id,
          description: migration.description,
          elapsed: sw.elapsed,
        ),
      );
    }

    overall.stop();
    return MigrationResult(
      applied: newApplied,
      skipped: skipped,
      elapsed: overall.elapsed,
    );
  }

  /// 校验注册表 id 无重复。重复时抛 [MigrationIdConflictException]。
  void _assertNoIdConflicts() {
    final seen = <String>{};
    for (final m in _migrations) {
      if (!seen.add(m.id)) {
        throw MigrationIdConflictException(
          conflictingId: m.id,
          allIds: _migrations.map((e) => e.id).toList(),
        );
      }
    }
  }
}
