import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;

class HiveRepo implements MigrationStateRepository {
  HiveRepo(this.box);
  final Box<String> box;
  static const _key = 'applied_ids';

  @override
  Future<List<String>> loadApplied() async {
    final raw = box.get(_key, defaultValue: '')!;
    if (raw.isEmpty) return const [];
    return raw.split('\n');
  }

  @override
  Future<void> markApplied(String id) async {
    final cur = await loadApplied();
    if (cur.contains(id)) return;
    await box.put(_key, [...cur, id].join('\n'));
  }
}

class FileLockImpl implements MigrationLock {
  FileLockImpl(this.file);
  final File file;

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    if (!await file.exists()) {
      await file.parent.create(recursive: true);
      await file.create(recursive: true);
    }
    final raf = await file.open(mode: FileMode.write);
    try {
      await raf.lock(FileLock.blockingExclusive);
      return await action();
    } finally {
      try {
        await raf.unlock();
      } catch (_) {}
      await raf.close();
    }
  }
}

class V001ClearAppCache implements Migration {
  const V001ClearAppCache();
  @override
  String get id => 'v001';
  @override
  String get description => '清空 app_cache box';

  @override
  Future<void> up() async {
    if (!await Hive.boxExists('app_cache')) {
      print('[v001] app_cache box 不存在，跳过');
      return;
    }
    final box = await Hive.openBox('app_cache');
    await box.clear();
    await box.close();
    print('[v001] 已清空 app_cache box');
  }
}

Future<void> main() async {
  final tempDir = await Directory.systemTemp.createTemp('hive_example_');
  Hive.init(tempDir.path);

  final stateBox = await Hive.openBox<String>('migration_state');
  // 模拟旧数据
  final cacheBox = await Hive.openBox('app_cache');
  await cacheBox.put('foo', 'bar');
  await cacheBox.close();

  final lockFile = File(p.join(tempDir.path, '.migration.lock'));
  final runner = MigrationRunner(
    repository: HiveRepo(stateBox),
    migrations: const [V001ClearAppCache()],
    lock: FileLockImpl(lockFile),
  );

  final result = await runner.run();
  print('应用 ${result.applied.length} / 跳过 ${result.skipped.length}');

  await stateBox.close();
  await tempDir.delete(recursive: true);
}
