# Changelog

## 0.2.0

### 破坏性变更

- 框架引入 `dart:io` 依赖，不再支持 Flutter Web（桌面端 / 移动端 / 纯 Dart 均可用）

### 新增

- `FileMigrationStateRepository`：框架内置基于 JSON 文件的 [MigrationStateRepository] 实现，让迁移可在应用启动最早期（早于 SharedPreferences / Hive 初始化）执行，统一管理"目录迁移"与"业务级数据修补"等不同层次的迁移

### 文档

- README / DESIGN / doc/04 / doc/09 更新，强调内置 FileRepository 的使用场景
- 新增 doc/04 章节："何时用 FileRepository vs 自定义 Repository"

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
