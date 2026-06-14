/// 迁移过程失败的统一异常。
///
/// 业务层捕获此异常后决定 UI 兜底（例如弹窗「清理所有数据」）。
/// 框架在 [MigrationRunner.run] 内部捕获 Migration.up() 抛出的任意异常，
/// 包装为本类型后向上冒泡，立即停止后续迁移。
class MigrationFailedException implements Exception {
  /// 构造函数。
  const MigrationFailedException({
    required this.failedMigrationId,
    required this.failedMigrationDescription,
    required this.cause,
    required this.stackTrace,
  });

  /// 失败的迁移脚本 id（对应 [Migration.id]）。
  final String failedMigrationId;

  /// 失败的迁移脚本描述（对应 [Migration.description]），仅用于日志展示。
  final String failedMigrationDescription;

  /// up() 抛出的原始异常。
  final Object? cause;

  /// 原始异常的堆栈。
  final StackTrace? stackTrace;

  @override
  String toString() {
    return 'MigrationFailedException(id: $failedMigrationId, '
        'description: $failedMigrationDescription, cause: $cause)';
  }
}

/// 注册表内部 id 重复时抛出。
///
/// 通常意味着业务层在手动注册时复制粘贴出错。
/// 此异常在 run() 入口就抛出，不会执行任何迁移。
class MigrationIdConflictException implements Exception {
  /// 构造函数。
  const MigrationIdConflictException({
    required this.conflictingId,
    required this.allIds,
  });

  /// 冲突的 id。
  final String conflictingId;

  /// 注册表中所有 id（用于调试展示）。
  final List<String> allIds;

  @override
  String toString() {
    return 'MigrationIdConflictException: id "$conflictingId" 出现多次。'
        ' 全部 id: $allIds';
  }
}
