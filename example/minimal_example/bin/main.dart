import 'package:app_data_migrations/app_data_migrations.dart';

// 框架自带测试 helpers 在 test/helpers/ 下，但作为示例我们要自己实现简单版。
class InMemoryStateRepository implements MigrationStateRepository {
  final Set<String> _applied = {};
  @override
  Future<List<String>> loadApplied() async => _applied.toList();
  @override
  Future<void> markApplied(String id) async => _applied.add(id);
}

class NoOpMigrationLock implements MigrationLock {
  @override
  Future<T> synchronized<T>(Future<T> Function() action) => action();
}

class V001PrintSomething implements Migration {
  const V001PrintSomething();
  @override
  String get id => 'v001';
  @override
  String get description => '示例 v001';
  @override
  Future<void> up() async {
    print('[v001] 执行迁移：打印欢迎信息');
  }
}

class V002PrintAnother implements Migration {
  const V002PrintAnother();
  @override
  String get id => 'v002';
  @override
  String get description => '示例 v002';
  @override
  Future<void> up() async {
    print('[v002] 执行迁移：再打印一行');
  }
}

Future<void> main() async {
  final repo = InMemoryStateRepository();
  final runner = MigrationRunner(
    repository: repo,
    migrations: const [V001PrintSomething(), V002PrintAnother()],
    lock: NoOpMigrationLock(),
  );

  print('=== 第一次 run() ===');
  final r1 = await runner.run();
  print('应用 ${r1.applied.length} / 跳过 ${r1.skipped.length} / 耗时 ${r1.elapsed}');

  print('\n=== 第二次 run() ===');
  final r2 = await runner.run();
  print('应用 ${r2.applied.length} / 跳过 ${r2.skipped.length} / 耗时 ${r2.elapsed}');
}
