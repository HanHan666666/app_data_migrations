import 'dart:io';

import 'package:app_data_migrations/src/file_migration_state_repository.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory tempDir;
  late File stateFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('file_repo_test_');
    stateFile = File(p.join(tempDir.path, 'state.json'));
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('FileMigrationStateRepository', () {
    test('初始无文件时 loadApplied 返回空列表', () async {
      final repo = FileMigrationStateRepository(stateFile);
      expect(await repo.loadApplied(), isEmpty);
    });

    test('markApplied 后能读到', () async {
      final repo = FileMigrationStateRepository(stateFile);
      await repo.markApplied('v001');
      await repo.markApplied('v002');
      final applied = await repo.loadApplied();
      expect(applied, containsAll(['v001', 'v002']));
      expect(applied.length, 2);
    });

    test('markApplied 幂等', () async {
      final repo = FileMigrationStateRepository(stateFile);
      await repo.markApplied('v001');
      await repo.markApplied('v001');
      expect((await repo.loadApplied()).length, 1);
    });

    test('文件持久化到磁盘', () async {
      final repo = FileMigrationStateRepository(stateFile);
      await repo.markApplied('v001');

      // 用新实例读，验证持久化
      final repo2 = FileMigrationStateRepository(stateFile);
      expect(await repo2.loadApplied(), ['v001']);
    });

    test('文件损坏时回退到空状态', () async {
      await stateFile.parent.create(recursive: true);
      await stateFile.writeAsString('not a valid json {{{');
      final repo = FileMigrationStateRepository(stateFile);
      expect(await repo.loadApplied(), isEmpty);
    });

    test('markApplied 后能继续追加新 id', () async {
      final repo = FileMigrationStateRepository(stateFile);
      await repo.markApplied('v001');

      final repo2 = FileMigrationStateRepository(stateFile);
      await repo2.markApplied('v002');

      final applied = await repo2.loadApplied();
      expect(applied, containsAll(['v001', 'v002']));
    });

    test('文件不存在时 markApplied 自动创建父目录', () async {
      final nestedFile = File(p.join(tempDir.path, 'nested', 'dir', 'state.json'));
      final repo = FileMigrationStateRepository(nestedFile);
      await repo.markApplied('v001');
      expect(await nestedFile.exists(), isTrue);
      expect(await repo.loadApplied(), ['v001']);
    });
  });
}
