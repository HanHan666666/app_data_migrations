# API 参考

本文档列出所有 public API，详细说明见各项的文档注释。

## Migration（abstract interface class）

迁移脚本契约。

```dart
abstract interface class Migration {
  String get id;
  String get description;
  Future<void> up();
}
```

| 字段/方法 | 类型 | 说明 |
|-----------|------|------|
| `id` | `String` | 全局唯一，建议 `v001` 格式。永不复用。 |
| `description` | `String` | 一句话描述，仅用于日志。 |
| `up()` | `Future<void>` | 执行迁移。抛异常会被框架包装为 `MigrationFailedException`。 |

## MigrationStateRepository（abstract interface class）

```dart
abstract interface class MigrationStateRepository {
  Future<List<String>> loadApplied();
  Future<void> markApplied(String id);
}
```

| 方法 | 返回 | 说明 |
|------|------|------|
| `loadApplied()` | `Future<List<String>>` | 已应用的 id 列表，顺序无关 |
| `markApplied(id)` | `Future<void>` | 标记 id 已应用，必须幂等 |

## FileMigrationStateRepository（class，框架内置）

```dart
class FileMigrationStateRepository implements MigrationStateRepository {
  FileMigrationStateRepository(File stateFile);
}
```

基于 JSON 文件的 Repository 实现。文件格式：

```json
{ "applied": ["v001", "v002"] }
```

| 参数 | 类型 | 说明 |
|------|------|------|
| `stateFile` | `File` | 状态文件路径，建议放在符合 XDG 标准的应用数据目录下 |

特性：
- 不依赖 SharedPreferences / Hive，可在应用启动最早期执行
- 文件不存在时视为空状态
- 文件损坏（JSON 解析失败）时回退到空状态，不阻塞迁移启动
- `markApplied` 内部去重，幂等

## MigrationLock（abstract interface class）

```dart
abstract interface class MigrationLock {
  Future<T> synchronized<T>(Future<T> Function() action);
}
```

| 方法 | 返回 | 说明 |
|------|------|------|
| `synchronized(action)` | `Future<T>` | 在持锁状态下执行 action，自动释放 |

## MigrationRunner（class）

```dart
class MigrationRunner {
  MigrationRunner({
    required MigrationStateRepository repository,
    required List<Migration> migrations,
    MigrationLock? lock,
  });

  Future<MigrationResult> run();
}
```

**构造参数**：

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| `repository` | `MigrationStateRepository` | 是 | 状态仓库 |
| `migrations` | `List<Migration>` | 是 | 注册表 |
| `lock` | `MigrationLock?` | 否 | 跨进程锁。null 表示不阻止跨进程并发 |

**方法**：

| 方法 | 返回 | 异常 | 说明 |
|------|------|------|------|
| `run()` | `Future<MigrationResult>` | `MigrationIdConflictException` `MigrationFailedException` | 执行迁移 |

## MigrationResult（class）

```dart
class MigrationResult {
  final List<MigrationRecord> applied;
  final List<String> skipped;
  final Duration elapsed;
  bool get isEmpty;
}
```

| 字段 | 类型 | 说明 |
|------|------|------|
| `applied` | `List<MigrationRecord>` | 本次新应用的记录，按顺序 |
| `skipped` | `List<String>` | 跳过的 id |
| `elapsed` | `Duration` | 整体耗时 |
| `isEmpty` | `bool` | 是否本次没应用任何迁移 |

## MigrationRecord（class）

```dart
class MigrationRecord {
  final String id;
  final String description;
  final Duration elapsed;
}
```

## MigrationFailedException（class）

```dart
class MigrationFailedException implements Exception {
  final String failedMigrationId;
  final String failedMigrationDescription;
  final Object? cause;
  final StackTrace? stackTrace;
}
```

## MigrationIdConflictException（class）

```dart
class MigrationIdConflictException implements Exception {
  final String conflictingId;
  final List<String> allIds;
}
```
