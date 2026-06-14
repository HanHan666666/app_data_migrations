/// 「已应用迁移」状态的持久化抽象。
///
/// 框架不规定存储介质。典型实现：
/// - SharedPreferences（键 `app.migration.applied`，值为 List<String>）
/// - Hive box
/// - 独立 JSON 文件
/// - 单元测试用的内存实现
///
/// 实现要求：
/// 1. [loadApplied] 必须返回已应用的 id 列表，顺序无关（框架自行排序）
/// 2. [markApplied] 必须幂等：对同一 id 多次调用，状态一致
/// 3. 持久化失败时抛出业务异常，框架会将其原样冒泡（不在框架内吞掉）
abstract interface class MigrationStateRepository {
  /// 加载已应用的迁移 id 列表。
  Future<List<String>> loadApplied();

  /// 标记单个迁移为已应用。
  ///
  /// 实现必须保证幂等：对同一 id 多次调用结果一致。
  Future<void> markApplied(String id);
}
