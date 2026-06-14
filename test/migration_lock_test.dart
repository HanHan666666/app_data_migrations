import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_runner.dart';
import 'package:test/test.dart';

import 'helpers/in_memory_state_repository.dart';
import 'helpers/noop_migration_lock.dart';

class _OkMigration implements Migration {
  _OkMigration(this.id);
  @override
  final String id;
  @override
  String get description => 'ok';
  @override
  Future<void> up() async {}
}

void main() {
  test('NoOpMigrationLock 不阻塞，迁移正常执行', () async {
    final runner = MigrationRunner(
      repository: InMemoryStateRepository(),
      migrations: [_OkMigration('v001')],
      lock: NoOpMigrationLock(),
    );
    final result = await runner.run();
    expect(result.applied.length, 1);
  });

  test('NoOpMigrationLock.action 抛异常时正常冒泡', () async {
    final lock = NoOpMigrationLock();
    await expectLater(
      lock.synchronized(() async {
        throw StateError('boom');
      }),
      throwsA(isA<StateError>()),
    );
  });
}
