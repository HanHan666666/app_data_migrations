import 'dart:convert';
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';

class FileRepo implements MigrationStateRepository {
  FileRepo(this.file);
  final File file;

  Future<Map<String, dynamic>> _read() async {
    if (!await file.exists()) return <String, dynamic>{};
    final raw = await file.readAsString();
    if (raw.isEmpty) return <String, dynamic>{};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<List<String>> loadApplied() async {
    final data = await _read();
    final list = data['applied'] as List<dynamic>?;
    if (list == null) return const [];
    return list.cast<String>();
  }

  @override
  Future<void> markApplied(String id) async {
    final data = await _read();
    final list =
        (data['applied'] as List<dynamic>?)?.cast<String>() ?? const [];
    if (list.contains(id)) return;
    data['applied'] = [...list, id];
    await file.writeAsString(jsonEncode(data));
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

class V001TouchMarker implements Migration {
  const V001TouchMarker(this.marker);
  final File marker;

  @override
  String get id => 'v001';
  @override
  String get description => '创建迁移完成标记文件';

  @override
  Future<void> up() async {
    await marker.writeAsString('done\n');
    print('[v001] 已创建标记文件 ${marker.path}');
  }
}

Future<void> main() async {
  final tempDir = await Directory.systemTemp.createTemp('file_example_');
  final stateFile = File('${tempDir.path}/state.json');
  final lockFile = File('${tempDir.path}/.lock');
  final markerFile = File('${tempDir.path}/migrated.marker');

  final runner = MigrationRunner(
    repository: FileRepo(stateFile),
    migrations: [V001TouchMarker(markerFile)],
    lock: FileLockImpl(lockFile),
  );

  final result = await runner.run();
  print('应用 ${result.applied.length} / 跳过 ${result.skipped.length}');

  if (await stateFile.exists()) {
    print('state.json 内容: ${await stateFile.readAsString()}');
  }
  print('marker 存在: ${await markerFile.exists()}');

  await tempDir.delete(recursive: true);
}
