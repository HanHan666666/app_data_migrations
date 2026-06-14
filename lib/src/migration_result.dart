/// 单个迁移脚本的执行记录，由 [MigrationRunner.run] 写入 [MigrationResult.applied]。
class MigrationRecord {
  /// 构造函数。
  const MigrationRecord({
    required this.id,
    required this.description,
    required this.elapsed,
  });

  /// 迁移脚本 id（对应 [Migration.id]）。
  final String id;

  /// 迁移脚本描述。
  final String description;

  /// 本次 up() 执行耗时。
  final Duration elapsed;

  @override
  String toString() => 'MigrationRecord($id, $elapsed)';
}

/// 一次 [MigrationRunner.run] 的执行结果。
class MigrationResult {
  /// 构造函数。
  const MigrationResult({
    required this.applied,
    required this.skipped,
    required this.elapsed,
  });

  /// 本次新应用的迁移记录，按执行顺序排列。
  final List<MigrationRecord> applied;

  /// 本次跳过的迁移 id（已在 applied 列表中）。
  final List<String> skipped;

  /// 整体 run() 执行耗时。
  final Duration elapsed;

  /// 是否本次没有应用任何迁移。
  bool get isEmpty => applied.isEmpty;

  @override
  String toString() => 'MigrationResult(applied: ${applied.length}, '
      'skipped: ${skipped.length}, elapsed: $elapsed)';
}
