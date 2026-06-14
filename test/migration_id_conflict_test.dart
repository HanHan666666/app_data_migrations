import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_exceptions.dart';
import 'package:app_data_migrations/src/migration_runner.dart';
import 'package:test/test.dart';

import 'helpers/in_memory_state_repository.dart';
import 'helpers/noop_migration_lock.dart';

class _DummyMigration implements Migration {
  _DummyMigration(this.id);
  @override
  final String id;
  @override
  String get description => 'dummy';
  @override
  Future<void> up() async {}
}

void main() {
  test('注册表中 id 重复，run() 立即抛 MigrationIdConflictException', () async {
    final runner = MigrationRunner(
      repository: InMemoryStateRepository(),
      migrations: [
        _DummyMigration('v001'),
        _DummyMigration('v002'),
        _DummyMigration('v001'), // 重复
      ],
      lock: NoOpMigrationLock(),
    );

    await expectLater(
      runner.run(),
      throwsA(
        isA<MigrationIdConflictException>()
            .having((e) => e.conflictingId, 'conflictingId', 'v001'),
      ),
    );
  });

  test('冲突时不执行任何迁移', () async {
    var invokedCount = 0;
    final runner = MigrationRunner(
      repository: InMemoryStateRepository(),
      migrations: [
        _CountingMigration('v001', () => invokedCount++),
        _CountingMigration('v001', () => invokedCount++),
      ],
      lock: NoOpMigrationLock(),
    );

    await expectLater(runner.run(), throwsA(isA<MigrationIdConflictException>()));
    expect(invokedCount, 0);
  });
}

class _CountingMigration implements Migration {
  _CountingMigration(this.id, this.onUp);
  @override
  final String id;
  final void Function() onUp;
  @override
  String get description => 'counting';
  @override
  Future<void> up() async {
    onUp();
  }
}
