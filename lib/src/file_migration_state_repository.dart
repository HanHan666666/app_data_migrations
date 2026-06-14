import 'dart:convert';
import 'dart:io';

import 'package:app_data_migrations/src/migration_state_repository.dart';

/// 基于 JSON 文件实现的 [MigrationStateRepository]。
///
/// 适用于需要在应用启动最早期执行迁移、且不依赖 SharedPreferences / Hive
/// 等业务存储的场景。Repository 文件由业务层指定路径，建议放在符合
/// XDG 标准的应用数据目录下（Linux：`$XDG_DATA_HOME/<app-id>/`）。
///
/// 文件格式：
/// ```json
/// { "applied": ["v001", "v002"] }
/// ```
///
/// 幂等性：[markApplied] 内部去重，多次调用同一 id 不会重复追加。
class FileMigrationStateRepository implements MigrationStateRepository {
  /// 构造函数。
  ///
  /// - [stateFile]：状态文件路径，业务层负责解析（建议放在应用数据目录下）
  FileMigrationStateRepository(this.stateFile);

  /// 状态 JSON 文件路径。
  final File stateFile;

  /// JSON 顶层 key，存储已应用的 id 列表。
  static const _appliedKey = 'applied';

  Future<Map<String, dynamic>> _read() async {
    if (!await stateFile.exists()) return <String, dynamic>{};
    final raw = await stateFile.readAsString();
    if (raw.isEmpty) return <String, dynamic>{};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } on FormatException {
      // 文件损坏视为空状态，避免迁移框架无法启动。
      return <String, dynamic>{};
    }
  }

  Future<void> _write(Map<String, dynamic> data) async {
    if (!await stateFile.exists()) {
      await stateFile.parent.create(recursive: true);
    }
    await stateFile.writeAsString(jsonEncode(data));
  }

  @override
  Future<List<String>> loadApplied() async {
    final data = await _read();
    final list = data[_appliedKey];
    if (list is! List) return const <String>[];
    return list.cast<String>();
  }

  @override
  Future<void> markApplied(String id) async {
    final data = await _read();
    final current =
        (data[_appliedKey] as List?)?.cast<String>() ?? const <String>[];
    if (current.contains(id)) return;
    data[_appliedKey] = <String>[...current, id];
    await _write(data);
  }
}
