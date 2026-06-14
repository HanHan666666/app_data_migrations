# Changelog

## 0.1.0

首次发布。

### 特性

- `Migration`：迁移脚本契约接口
- `MigrationStateRepository`：状态仓库抽象（业务层注入实现）
- `MigrationLock`：跨进程并发锁抽象（业务层注入实现）
- `MigrationRunner`：调度器，自动按顺序执行所有未应用的迁移
- `MigrationResult`：执行结果，含本次应用与跳过的迁移列表
- `MigrationFailedException`：单点失败的统一异常类型
- `MigrationIdConflictException`：注册表 id 冲突的异常类型
- 进程内 `Mutex`：基于 `Completer` 实现的内部锁

### 文档

- 完整中文文档（10 篇）
- 4 个独立示例（minimal / shared_preferences / hive / file）
