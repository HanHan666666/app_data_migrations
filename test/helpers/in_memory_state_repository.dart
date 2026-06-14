import 'package:app_data_migrations/src/migration_state_repository.dart';

/// 内存版 [MigrationStateRepository]，仅用于测试。
///
/// 不做持久化，进程退出即丢失。
class InMemoryStateRepository implements MigrationStateRepository {
  InMemoryStateRepository({List<String>? initial})
      : _applied = {...?initial};

  final Set<String> _applied;

  @override
  Future<List<String>> loadApplied() async {
    return _applied.toList();
  }

  @override
  Future<void> markApplied(String id) async {
    _applied.add(id);
  }
}
