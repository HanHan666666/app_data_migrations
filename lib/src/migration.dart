/// 单个迁移脚本契约。
///
/// 命名约定：实现类命名为 `V{三位数字}_{snake_case 描述}`，
/// 例如 `V001ClearLegacySearchCache`、`V002MigrateOldSettingsKeys`。
///
/// 铁律：[id] 一旦发布并写入任何用户的 applied 列表后，
/// 永久不得复用、不得修改、不得删除其实现类。
/// 否则会导致已升级用户在新版本里再次"漏掉"该迁移。
abstract interface class Migration {
  /// 全局唯一且稳定的迁移标识。建议格式：`v001`、`v002`...
  String get id;

  /// 一句话描述，仅用于日志、调试和文档展示，不参与业务逻辑。
  String get description;

  /// 执行迁移。
  ///
  /// 框架调用时机：该 Migration 已确认未在 applied 列表中，且按注册顺序轮到它。
  /// 抛出任何异常都会被 [MigrationRunner] 捕获并包装为
  /// [MigrationFailedException]，立即停止后续迁移。
  ///
  /// 幂等性建议：实现应尽量保证重复执行不报错。
  /// 因为单点失败后，下次启动可能会重试本 Migration。
  Future<void> up();
}
