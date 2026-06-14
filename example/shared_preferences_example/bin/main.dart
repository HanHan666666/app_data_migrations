import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';

/// 简化的 KV 存储，API 与 `SharedPreferences` 等价。
///
/// 实际项目里换成真正的 `SharedPreferences` 即可，下面所有调用形式保持一致。
class MapKeyValueStore {
  final Map<String, Object> _data = {};

  String? getString(String key) => _data[key] as String?;
  Future<void> setString(String key, String value) async {
    _data[key] = value;
  }

  Future<void> remove(String key) async {
    _data.remove(key);
  }

  List<String>? getStringList(String key) =>
      (_data[key] as List<dynamic>?)?.cast<String>();
  Future<void> setStringList(String key, List<String> value) async {
    _data[key] = value;
  }
}

class SharedPrefsRepo implements MigrationStateRepository {
  SharedPrefsRepo(this.prefs);
  final MapKeyValueStore prefs;
  static const _key = 'example.migration.applied';

  @override
  Future<List<String>> loadApplied() async =>
      prefs.getStringList(_key) ?? const [];

  @override
  Future<void> markApplied(String id) async {
    final cur = prefs.getStringList(_key) ?? const [];
    if (cur.contains(id)) return;
    await prefs.setStringList(_key, [...cur, id]);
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

class V001RenameThemeKey implements Migration {
  V001RenameThemeKey(this.prefs);
  final MapKeyValueStore prefs;

  @override
  String get id => 'v001';
  @override
  String get description => '重命名 theme_mode → app.theme.mode';

  @override
  Future<void> up() async {
    final old = prefs.getString('theme_mode');
    if (old == null) {
      print('[v001] 旧 key 不存在，跳过');
      return;
    }
    await prefs.setString('app.theme.mode', old);
    await prefs.remove('theme_mode');
    print('[v001] 已重命名 theme_mode=$old → app.theme.mode');
  }
}

Future<void> main() async {
  final prefs = MapKeyValueStore();
  // 模拟旧版本数据
  if (prefs.getString('theme_mode') == null &&
      prefs.getString('app.theme.mode') == null) {
    await prefs.setString('theme_mode', 'dark');
    print('初始化：模拟旧版本写入 theme_mode=dark');
  }

  final lockFile = File('${Directory.systemTemp.path}/example.migration.lock');
  final runner = MigrationRunner(
    repository: SharedPrefsRepo(prefs),
    migrations: [V001RenameThemeKey(prefs)],
    lock: FileLockImpl(lockFile),
  );

  final result = await runner.run();
  print('应用 ${result.applied.length} / 跳过 ${result.skipped.length}');
  print('当前 theme_mode=${prefs.getString('theme_mode')}');
  print('当前 app.theme.mode=${prefs.getString('app.theme.mode')}');

  // 清理临时锁文件
  if (await lockFile.exists()) {
    await lockFile.delete();
  }
}
