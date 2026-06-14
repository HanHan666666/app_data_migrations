import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_exceptions.dart';
import 'package:app_data_migrations/src/migration_lock.dart';
import 'package:app_data_migrations/src/migration_runner.dart';
import 'package:test/test.dart';

import 'helpers/in_memory_state_repository.dart';
import 'helpers/noop_migration_lock.dart';

/// 测试用的假迁移脚本。
class _FakeMigration implements Migration {
  _FakeMigration(this.id, this.description, {this.behavior});

  @override
  final String id;

  @override
  final String description;

  /// 自定义行为；抛异常表示失败。
  final Future<void> Function()? behavior;

  /// up() 是否被调用过。
  bool invoked = false;

  @override
  Future<void> up() async {
    invoked = true;
    if (behavior != null) {
      await behavior!();
    }
  }
}

void main() {
  group('MigrationRunner', () {
    test('空注册表直接返回空结果', () async {
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: const [],
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();
      expect(result.applied, isEmpty);
      expect(result.skipped, isEmpty);
    });

    test('全新应用，所有迁移按顺序执行', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration('v002', 'second'),
        _FakeMigration('v003', 'third'),
      ];
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();

      expect(result.applied.map((r) => r.id), ['v001', 'v002', 'v003']);
      expect(migrations.every((m) => m.invoked), isTrue);
      expect(await repo.loadApplied(), containsAll(['v001', 'v002', 'v003']));
    });

    test('部分已应用，只执行未应用的', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration('v002', 'second'),
        _FakeMigration('v003', 'third'),
      ];
      final repo = InMemoryStateRepository(initial: ['v001']);
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();

      expect(result.applied.map((r) => r.id), ['v002', 'v003']);
      expect(result.skipped, ['v001']);
      expect(migrations[0].invoked, isFalse); // v001 被跳过
      expect(migrations[1].invoked, isTrue);
      expect(migrations[2].invoked, isTrue);
    });

    test('全部已应用，全部跳过', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration('v002', 'second'),
      ];
      final repo = InMemoryStateRepository(initial: ['v001', 'v002']);
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();

      expect(result.applied, isEmpty);
      expect(result.skipped, ['v001', 'v002']);
      expect(migrations.every((m) => m.invoked), isFalse);
    });

    test('单点失败抛 MigrationFailedException 并停止后续', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration(
          'v002',
          'second',
          behavior: () async {
            throw StateError('boom');
          },
        ),
        _FakeMigration('v003', 'third'),
      ];
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      await expectLater(
        runner.run(),
        throwsA(
          isA<MigrationFailedException>()
              .having((e) => e.failedMigrationId, 'failedMigrationId', 'v002')
              .having(
                (e) => e.failedMigrationDescription,
                'failedMigrationDescription',
                'second',
              )
              .having((e) => e.cause, 'cause', isA<StateError>()),
        ),
      );

      // v001 已应用，v003 没执行
      expect(await repo.loadApplied(), ['v001']);
      expect(migrations[0].invoked, isTrue);
      expect(migrations[1].invoked, isTrue);
      expect(migrations[2].invoked, isFalse);
    });

    test('lock=null 时不阻塞（仅靠 Mutex 进程内串行）', () async {
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: [_FakeMigration('v001', 'first')],
        lock: null,
      );

      final result = await runner.run();
      expect(result.applied.map((r) => r.id), ['v001']);
    });

    test('注入自定义 lock，synchronized 被调用一次', () async {
      final repo = InMemoryStateRepository();
      var lockCallCount = 0;
      final countingLock = _CountingLock(() => lockCallCount++);
      final runner = MigrationRunner(
        repository: repo,
        migrations: [
          _FakeMigration('v001', 'first'),
          _FakeMigration('v002', 'second'),
        ],
        lock: countingLock,
      );

      await runner.run();
      expect(lockCallCount, 1); // 整次 run() 持锁一次
    });
  });
}

/// 计数 lock，验证 run() 调用 lock.synchronized 的次数。
class _CountingLock implements MigrationLock {
  _CountingLock(this.onEnter);

  final void Function() onEnter;

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    onEnter();
    return action();
  }
}
