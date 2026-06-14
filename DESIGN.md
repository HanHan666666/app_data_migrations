# app_data_migrations 设计规格

> 状态：草案（待评审）
> 创建：2026-06-14
> 作者：HanHan666666
> 关联项目：flutter-linglong-store

---

## 1. 背景与目标

### 1.1 背景

玲珑应用商店（flutter-linglong-store）在不断迭代过程中，会出现一些**与版本绑定的数据迁移需求**：

- SharedPreferences 中的 key 重命名、废弃键清理
- Hive box 结构变更、缓存重建
- 本地缓存文件格式升级
- 旧版本残留数据的格式归一化

当前项目只有一个 `AppDataDirectoryMigration`，用于把旧 application-id 的整个数据目录搬到新目录，**无法处理"某个版本发布时需要做哪些数据修补"这类细粒度、版本化的迁移逻辑**。

### 1.2 目标

构建一个**通用的版本数据迁移框架**，具备：

- 类似 Flyway 的 V 脚本机制：每个迁移是一个独立单元，按既定顺序执行
- 跨版本升级能力：从任意旧版本升到任意新版本，自动执行所有未应用的迁移
- 失败可定位：迁移失败时业务层能拿到失败的迁移 ID 并决定 UI 兜底
- 框架与业务彻底解耦：框架不感知存储介质，不感知业务语义

### 1.3 非目标

- 不支持降级回滚（仅升级方向）
- 不内置任何具体存储实现（SharedPreferences / Hive 等由业务层注入）
- 不提供 UI（异常抛出后由业务层展示）
- 不做跨进程锁（跨进程并发由业务层的单实例机制保证，框架只做进程内并发控制）

---

## 2. 核心概念

| 概念 | 说明 |
|------|------|
| **Migration** | 单个迁移脚本契约，提供 `id` / `description` / `up()` |
| **MigrationStateRepository** | "已应用迁移"状态的持久化抽象，由业务层注入实现 |
| **MigrationRunner** | 调度器，按注册顺序执行所有未应用的 Migration，单点失败抛异常 |
| **MigrationResult** | 一次 run() 的执行结果，包含本次应用的迁移记录与跳过的 ID 列表 |
| **MigrationFailedException** | 迁移失败的统一异常类型，包含失败的迁移 ID、描述、原始异常 |
| **注册表** | 手动维护的 `List<Migration>`，业务层在每个 V 脚本新增时追加一行 |
| **MigrationLock** | 跨进程并发锁抽象，由业务层注入实现（典型：文件锁）。解决多窗口/多进程同时启动时迁移竞态 |
| **_Mutex** | 框架内部进程内并发锁（基于 `Completer`），防御性保证同一 Runner 实例的 `run()` 串行 |

---

## 3. 已确认的设计决策

| 决策点 | 选择 | 理由 |
|--------|------|------|
| 迁移版本号语义 | 独立连续整数 V1/V2/V3 | 与 pubspec 语义版本解耦，灵活、可补迁移 |
| 失败策略 | 框架抛异常，业务层负责 UI | 关注点分离，框架不感知 UI |
| 注册方式 | 手动注册表 | Dart 无运行时反射，手动注册最简单可靠 |
| 状态存储 | 抽象接口 + 依赖注入 | 控制反转，可测试性最高 |
| 进程内并发控制 | 框架内部自带 `_Mutex`（基于 `Completer` 实现） | 防御性保证同一 Runner 实例多次调用 run() 串行；不引入第三方依赖 |
| 跨进程并发控制 | 抽象 `MigrationLock` 接口 + 业务注入实现（典型：文件锁） | 多窗口/多进程场景必须；框架依赖 `dart:io` 但不引入业务 SDK |
| 包类型 | 纯 Dart package | 任何 Dart 项目可用，不绑定 Flutter |
| 仓库名 / 包名 | `app_data_migrations` | 语义中立，pub.dev 友好 |
| 可见性 / License | Public + MIT | 与本项目一致，社区友好 |
| pub.dev verified publisher | 设置 | 提升可信度，便于后续包管理 |
| 本项目依赖方式 | 开发期 path → 发版后切 pub | 开发期迭代快，发版后稳定 |
| 首发版本 | 0.1.0 | 早期迭代声明，API 可能调整 |
| pub.dev 发布 | 用户手动 OAuth 授权 | Claude 无法代替 OAuth 流程 |
| Example 拆分 | 拆为 4 个独立子示例（minimal / shared_preferences / hive / file） | 覆盖典型场景，便于按需查阅 |

---

## 4. 架构概览

```plantuml
@startuml
skinparam componentStyle rectangle
skinparam defaultFontName "Noto Sans CJK SC"
skinparam shadowing false
skinparam roundCorner 6

package "业务层（flutter-linglong-store 等）" as Biz {
  component "main.dart\n启动入口" as Main
  component "SharedPrefsMigrationStateRepository\n（业务层 Repository 实现）" as RepoImpl
  component "FileMigrationLock\n（业务层文件锁实现）" as LockImpl
  component "注册表\nList<Migration>" as Registry
  component "异常兜底 UI\n（弹窗「清理所有数据」）" as Fallback
}

package "框架层 app_data_migrations" as Framework {
  component "MigrationRunner\n调度器" as Runner
  component "_Mutex\n进程内防御性锁" as InternalLock
  interface "Migration\n迁移脚本契约" as MigrationIface
  interface "MigrationStateRepository\n状态持久化抽象" as RepoIface
  interface "MigrationLock\n跨进程并发锁抽象" as LockIface
}

Main --> Runner : 构造并调用 run()
Main --> RepoImpl : 构造
Main --> LockImpl : 构造
Main --> Registry : 维护
Main --> Fallback : on MigrationFailedException

RepoImpl ..|> RepoIface : 实现
LockImpl ..|> LockIface : 实现
Runner --> RepoIface : 依赖注入
Runner --> LockIface : 依赖注入
Runner --> InternalLock : 内部串行化
Runner --> MigrationIface : 顺序执行

note right of Framework
  框架层零业务依赖：
  不 import shared_preferences / hive / path / dart:io / Flutter SDK
end note

note right of LockIface
  业务层负责跨进程锁实现
  典型：FileMigrationLock（基于 dart:io File.lock）
  解决多窗口/多进程同时启动的迁移竞态
end note

note right of InternalLock
  框架自带，基于 Completer
  仅防御同一进程内多次 run() 并发
end note
@enduml
```

**关键约束**：
- 框架层零业务依赖，不 import `shared_preferences` / `hive` / `path` / `dart:io` / Flutter SDK
- 框架层只做：注册表校验 → 读取已应用 → 加进程内锁 + 跨进程锁 → 顺序执行 → 写入已应用 → 失败抛异常
- 跨进程锁实现归业务层（典型：文件锁），框架只定义抽象
- V 脚本内部使用什么存储，框架不感知

---

## 5. 接口契约

### 5.1 Migration

```dart
/// 单个迁移脚本契约。
///
/// 命名约定：实现类命名为 `V{三位数字}_{snake_case 描述}`，
/// 例如 `V001ClearLegacySearchCache`、`V002MigrateOldSettingsKeys`。
///
/// 铁律：`id` 一旦发布并写入任何用户的 applied 列表后，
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
```

### 5.2 MigrationStateRepository

```dart
/// 「已应用迁移」状态的持久化抽象。
///
/// 框架不规定存储介质。典型实现：
/// - SharedPreferences（键 `app.migration.applied`，值为 List<String>）
/// - Hive box
/// - 独立 JSON 文件
/// - 单元测试用的内存实现
///
/// 实现要求：
/// 1. loadApplied() 必须返回已应用的 id 列表，顺序无关（框架自行排序）
/// 2. markApplied(id) 必须幂等：对同一 id 多次调用，状态一致
/// 3. 持久化失败时抛出业务异常，框架会将其原样冒泡（不在框架内吞掉）
abstract interface class MigrationStateRepository {
  Future<List<String>> loadApplied();
  Future<void> markApplied(String id);
}
```

### 5.3 MigrationRunner

```dart
/// 迁移调度器。
class MigrationRunner {
  /// 构造函数。
  ///
  /// - [repository]：状态持久化抽象，业务层注入
  /// - [migrations]：业务层手动维护的注册表，按列表顺序执行
  /// - [lock]：跨进程并发锁抽象，业务层注入实现（典型：文件锁）
  ///   传入 null 时仅依赖框架内部的 `_Mutex`，不阻止多窗口并发
  MigrationRunner({
    required MigrationStateRepository repository,
    required List<Migration> migrations,
    MigrationLock? lock,
  });

  /// 执行所有未应用的迁移。
  ///
  /// 流程：
  /// 1. **获取进程内锁 `_Mutex`**（防御性，保证同一 Runner 实例多次调用串行）
  /// 2. **获取跨进程锁 `MigrationLock`**（业务层注入；多窗口场景下其他进程会阻塞等待）
  /// 3. 校验 [migrations] 的 id 无重复（重复抛 [MigrationIdConflictException]）
  /// 4. 读取 `repository.loadApplied()`
  /// 5. 按注册顺序遍历 [migrations]：
  ///    - id 在 applied 列表中 → 跳过，记入 result.skipped
  ///    - id 不在 applied 中 → 调用 `up()`
  ///      - 成功 → 调用 `repository.markApplied(id)`，记入 result.applied
  ///      - 失败 → 抛 [MigrationFailedException]，停止后续
  /// 6. **释放跨进程锁**，**释放进程内锁**，返回 [MigrationResult]
  ///
  /// 重试语义：单点失败时已 markApplied 的迁移不会回滚（与 Flyway 一致），
  /// 下次启动重新调用 `run()` 即可从失败点继续。
  ///
  /// 多窗口语义：业务层注入文件锁实现后，多个应用进程同时启动时，
  /// 第二个进程的 run() 会阻塞在锁获取阶段，直到第一个进程完成迁移。
  /// 锁释放后第二个进程读取最新 applied 状态，发现全部已应用，全部跳过。
  Future<MigrationResult> run();
}
```

### 5.3.1 MigrationLock（跨进程并发锁抽象）

```dart
/// 跨进程并发锁抽象。
///
/// 业务层必须提供实现，典型方案是基于 `dart:io` 的文件锁：
/// ```dart
/// class FileMigrationLock implements MigrationLock {
///   FileMigrationLock(this.lockFile);
///   final File lockFile;
///
///   @override
///   Future<T> synchronized<T>(Future<T> Function() action) async {
///     final raf = await lockFile.open(mode: FileMode.write);
///     try {
///       await raf.lock(FileLock.blockingExclusive); // POSIX flock
///       return await action();
///     } finally {
///       await raf.unlock();
///       await raf.close();
///     }
///   }
/// }
/// ```
///
/// 框架不强制实现细节，业务层可使用：
/// - 文件锁（推荐，跨 Linux / macOS / Windows 通用）
/// - 命名信号量（平台特定）
/// - 系统服务（D-Bus 等）
///
/// 业务层可以选择不注入 lock（传入 null），此时仅依赖框架内部的 _Mutex
/// 做进程内串行，无法阻止多窗口并发。
abstract interface class MigrationLock {
  /// 在持锁状态下执行 [action]，action 完成后自动释放锁。
  ///
  /// 实现必须保证：
  /// - 跨进程互斥（同一时间只有一个进程能进入 action）
  /// - 异常时正确释放锁
  /// - 阻塞等待而非直接失败（除非超出业务约定的超时）
  Future<T> synchronized<T>(Future<T> Function() action);
}
```

### 5.3.2 _Mutex（进程内防御性锁）

```dart
/// 进程内并发锁，基于 `Completer` 实现。
///
/// 仅在框架内部使用（私有类），不暴露给业务层。
/// 保证同一 MigrationRunner 实例上并发的 run() 调用串行执行，
/// 防御业务代码错误地多次 await run()。
///
/// 不能阻止跨进程并发——跨进程并发由 [MigrationLock] 处理。
class _Mutex {
  Future<T> synchronized<T>(Future<T> Function() action);
}
```

### 5.4 MigrationResult

```dart
/// 一次 run() 的执行结果。
@immutable
class MigrationResult {
  /// 本次新应用的迁移记录，按执行顺序排列。
  final List<MigrationRecord> applied;

  /// 本次跳过的迁移 id（已在 applied 列表中）。
  final List<String> skipped;

  /// 整体执行耗时。
  final Duration elapsed;

  bool get isEmpty => applied.isEmpty;
}

@immutable
class MigrationRecord {
  final String id;
  final String description;
  final Duration elapsed;
}
```

### 5.5 异常类型

```dart
/// 迁移过程失败的统一异常。
///
/// 业务层捕获此异常后决定 UI 兜底（本项目约定：弹窗「清理所有数据」）。
class MigrationFailedException implements Exception {
  final String failedMigrationId;
  final String failedMigrationDescription;
  final Object? cause;          // up() 抛出的原始异常
  final StackTrace? stackTrace;

  String toString();
}

/// 注册表内部 id 重复时抛出。
///
/// 通常意味着业务层在手动注册时复制粘贴出错。
/// 此异常在 run() 入口就抛出，不会执行任何迁移。
class MigrationIdConflictException implements Exception {
  final String conflictingId;
  final List<String> allIds;
}
```

---

## 6. 执行流程（以 flutter-linglong-store 为例）

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"
skinparam shadowing false

start

:1. AppDataDirectoryMigration.migrateForCurrentUser();
:2. AppLogger.init();
:3. SingleInstance.ensure(arguments);
if (首次实例?) then (否)
  :exit(0);
  stop
endif
:4. WindowService.init();
:5. PreferencesService.init();
  **SharedPreferences 就绪**;

partition "迁移执行点" {
  :6. 构造 SharedPrefsMigrationStateRepository(prefs);
  :7. 构造 FileMigrationLock(
     path: dataDir/.migration.lock);
  :8. 构造 MigrationRunner(repo, migrations, lock);
  :9. try { result = await runner.run(); }
  if (迁移成功?) then (是)
    :AppLogger.info(
      应用 N / 跳过 M);
  else (否 MigrationFailedException)
    :AppLogger.error(failedMigrationId, cause);
    :业务层兜底 UI（弹窗「清理所有数据」）;
    :exit(1);
    stop
  endif
}

:10. ApiClient.init(...);
:11. CacheService.init();
:12. WindowService.show();
:13. runApp(ProviderScope(...));

stop
@enduml
```

**为什么放在第 5 步之后**：
- 此时 SharedPreferences 已就绪 → 业务层注入的实现可用
- 数据目录已迁移完成 → 文件锁可写入新数据目录
- 日志已就绪 → 失败时可以记录详细信息
- ApiClient / CacheService 还未初始化 → 迁移可以修改它们即将读取的存储

### 6.1 Runner.run() 内部流程

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"
skinparam shadowing false

start

:获取 _Mutex 进程内锁;
if (业务层注入了 lock?) then (是)
  :进入 MigrationLock.synchronized;
  note right
    多窗口/多进程场景下
    其他进程会阻塞在此处
  end note
else (否)
  :仅进程内保护;
endif

:校验 migrations id 无重复;
if (存在重复?) then (是)
  :释放所有锁;
  :抛 MigrationIdConflictException;
  stop
endif

:applied = await repository.loadApplied();
note right
  此处读到的 applied 是
  其他进程已写入的最新状态
end note

:result = MigrationResult.empty();
:startTime = now;

repeat :遍历 migrations（注册顺序）
  if (migration.id ∈ applied?) then (是)
    :result.skipped.add(id);
  else (否)
    :record = Stopwatch.start();
    try {
      :await migration.up();
      :await repository.markApplied(id);
      :result.applied.add(record);
    } catch (e) {
      :释放所有锁;
      :抛 MigrationFailedException(
        failedMigrationId: id,
        cause: e);
      stop
    }
  endif
repeat while (还有迁移?) is (是)
->否;

:result.elapsed = now - startTime;
:释放所有锁;
:return result;

stop
@enduml
```

### 6.2 多窗口并发场景示意

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"
skinparam shadowing false

concise "进程 A（首个窗口）" as A
concise "进程 B（第二个窗口）" as B
concise "文件锁状态" as Lock

@0
A is "启动中" #LightBlue
Lock is "未锁定" #White

@20
A is "执行迁移" #Orange
Lock is "EXCLUSIVE" #Red
B is "启动中" #LightBlue

@50
B is "阻塞等锁" #Yellow

@100
A is "迁移完成" #Green
Lock is "未锁定" #White
B is "持锁→读取 applied" #Orange

@120
B is "全部跳过" #Green
Lock is "未锁定" #White

@140
A is "runApp" #LightBlue
B is "runApp" #LightBlue
@enduml
```

**跨版本执行示例**：
- 用户从 v3.0 升级到 v3.4，本地 applied 列表 = `["v001", "v002"]`
- 注册表 = `[V001(...), V002(...), V003(...), V004(...)]`
- Runner 跳过 v001/v002，按顺序执行 v003 → v004
- 每个 `up()` 成功后立即 `markApplied(id)`
- 若 v004 失败：v003 已应用，下次启动只重试 v004

---

## 7. 仓库结构

```
app_data_migrations/                    # GitHub 仓库根
├── DESIGN.md                           # 本设计文档
├── README.md                           # 中文项目门面（含 30 秒上手）
├── README_EN.md                        # 英文版（可选）
├── LICENSE                             # MIT
├── CHANGELOG.md                        # 版本变更记录
├── pubspec.yaml                        # 纯 Dart package 元数据
├── analysis_options.yaml               # 代码风格配置
├── .gitignore
├── lib/
│   ├── app_data_migrations.dart        # 唯一公共导出
│   └── src/
│       ├── migration.dart              # 迁移脚本契约
│       ├── migration_state_repository.dart  # 状态仓库抽象
│       ├── migration_lock.dart         # 跨进程锁抽象
│       ├── migration_runner.dart       # 调度器
│       ├── migration_result.dart       # 结果模型
│       ├── migration_exceptions.dart   # 异常类型
│       └── _mutex.dart                 # 进程内私有锁实现
├── doc/                                # 详细中文文档
│   ├── 01-快速开始.md
│   ├── 02-核心概念.md
│   ├── 03-迁移脚本编写指南.md
│   ├── 04-状态仓库实现指南.md
│   ├── 05-跨进程锁实现指南.md
│   ├── 06-错误处理与回滚策略.md
│   ├── 07-测试迁移脚本.md
│   ├── 08-集成到 Flutter 项目.md
│   ├── 09-API 参考.md
│   └── 10-常见问题.md
├── example/
│   ├── minimal_example/                # 最小可运行（用 InMemoryRepository）
│   │   ├── README.md
│   │   ├── pubspec.yaml
│   │   └── bin/main.dart
│   ├── shared_preferences_example/     # SharedPreferences 完整示例
│   │   ├── README.md
│   │   ├── pubspec.yaml
│   │   └── bin/main.dart
│   ├── hive_example/                   # Hive 状态仓库 + 文件锁示例
│   │   ├── README.md
│   │   ├── pubspec.yaml
│   │   └── bin/main.dart
│   └── file_example/                   # 文件状态仓库 + 文件锁示例
│       ├── README.md
│       ├── pubspec.yaml
│       └── bin/main.dart
└── test/
    ├── migration_runner_test.dart
    ├── migration_id_conflict_test.dart
    ├── migration_lock_test.dart        # 跨进程锁契约测试（用 NoOpLock + 假锁验证流程）
    ├── in_memory_state_repository_test.dart
    └── helpers/
        ├── in_memory_state_repository.dart
        └── noop_migration_lock.dart
```

---

## 8. 本项目集成结构

```
flutter-linglong-store/lib/core/migrations/
├── migrations.dart                                      # 业务手动注册表
├── shared_prefs_migration_state_repository.dart         # 业务侧状态仓库实现
├── file_migration_lock.dart                             # 业务侧文件锁实现（基于 dart:io）
└── scripts/                                             # 具体迁移脚本
    ├── v001_xxx.dart                                    # 占位（首版空注册表）
    └── v002_xxx.dart
```

`flutter-linglong-store/pubspec.yaml` 新增依赖：

```yaml
# 开发期
dependencies:
  app_data_migrations:
    path: ../app_data_migrations

# 发版后切换为
dependencies:
  app_data_migrations: ^0.1.0
```

---

## 9. 文档要求（重点）

### 9.1 README.md（仓库门面）

- 一句话定位："轻量级 Dart 应用数据迁移框架，灵感来自 Flyway"
- 30 秒快速上手代码块
- 特性列表
- 安装方式
- 链接到 `doc/` 详细文档
- License

### 9.2 doc/ 目录中文详细文档

每篇文档字数与深度要求：

| 文档 | 内容要点 | 目标读者 |
|------|---------|---------|
| 01-快速开始.md | 5 分钟最小可运行示例，三步：实现 Repository → 实现 Migration → 调用 run() | 首次使用者 |
| 02-核心概念.md | 解释 Migration / Repository / Runner / Lock / Result 概念与协作关系 | 想理解原理的开发者 |
| 03-迁移脚本编写指南.md | 命名约定、id 永不复用规则、幂等性、实战示例 3 个（key 重命名 / Hive 重建 / 文件迁移） | 实际写 V 脚本的开发者 |
| 04-状态仓库实现指南.md | SharedPreferences / Hive / 文件三种实现的完整代码示例 | 需要自定义存储的开发者 |
| 05-跨进程锁实现指南.md | 为什么需要锁、文件锁（dart:io）完整代码、超时与异常处理、跨平台注意事项 | 多窗口场景开发者 |
| 06-错误处理与回滚策略.md | 异常类型、业务兜底做法、重启重试、清理所有数据的标准流程 | 上线运维 |
| 07-测试迁移脚本.md | 使用 in_memory_state_repository、noop_migration_lock、golden test 的完整套路 | 追求质量的开发者 |
| 08-集成到 Flutter 项目.md | 完整的 main.dart 改造案例（用 flutter-linglong-store 作为示例），启动顺序建议 | Flutter 项目接入者 |
| 09-API 参考.md | 每个 public API 的签名、参数、返回值、异常、示例 | 日常查询 |
| 10-常见问题.md | Q&A 形式：能否撤销、能否并发、能否跳号、能不能改 id、多窗口怎么办等 | 排错 |

### 9.3 example/

四个独立子示例，覆盖典型场景：

| 示例 | 用途 |
|------|------|
| `minimal_example/` | 用框架自带的 `InMemoryStateRepository` + 不加锁的最小演示，了解框架基本流程 |
| `shared_preferences_example/` | 完整生产场景：SharedPreferences 状态仓库 + 文件锁 + 3 个示例 V 脚本 |
| `hive_example/` | Hive box 状态仓库 + 文件锁 |
| `file_example/` | JSON 文件状态仓库 + 文件锁 |

每个示例都包含：
- README.md：场景说明与运行步骤
- pubspec.yaml：可独立 `dart pub get` 与 `dart run`
- bin/main.dart：完整可运行代码，带注释

---

## 10. 测试策略

### 10.1 框架层（app_data_migrations 仓库内）

| 测试文件 | 覆盖场景 |
|---------|---------|
| `migration_runner_test.dart` | 全新应用所有迁移、部分已应用、跨版本执行、单点失败抛异常并停止、空注册表、顺序保持、`lock=null` 与注入 lock 两种路径 |
| `migration_id_conflict_test.dart` | id 重复时立即抛 `MigrationIdConflictException`，不执行任何迁移 |
| `migration_lock_test.dart` | `NoOpMigrationLock` 不阻塞；自定义假锁能记录 synchronized 调用次数与顺序 |
| `mutex_test.dart` | `_Mutex` 进程内并发串行化、异常路径下正确释放 |
| `in_memory_state_repository_test.dart` | markApplied 幂等性、loadApplied 顺序无关 |

测试目标：行覆盖率 ≥ 90%。

### 10.2 业务层（flutter-linglong-store 内）

| 测试文件 | 覆盖场景 |
|---------|---------|
| `test/unit/core/migrations/shared_prefs_migration_state_repository_test.dart` | loadApplied / markApplied 幂等、键名约定、空值兜底 |
| `test/unit/core/migrations/file_migration_lock_test.dart` | 文件锁获取/释放、跨进程互斥（用子进程模拟） |
| `test/unit/core/migrations/migration_runner_integration_test.dart` | 假 V 脚本验证 main.dart 接入路径 |

---

## 11. 实施步骤（高层概览）

> 详细分步计划由 `writing-plans` 阶段产出，本节仅给方向。

1. **创建 app_data_migrations 仓库**
   - `git init`、写 LICENSE / .gitignore / pubspec.yaml
   - 写 README.md 门面（占位，等代码完成后回填）
   - 创建 GitHub 仓库 `HanHan666666/app_data_migrations`，推送 master

2. **实现框架核心代码**
   - 按 5.1 ~ 5.5 实现接口与类型（含 `MigrationLock` 抽象）
   - 写单元测试，行覆盖率达标

3. **写文档**
   - doc/01 ~ doc/10 全部中文文档（含 05-跨进程锁实现指南）
   - example/ 四个独立子示例
   - 回填 README.md 的 30 秒上手

4. **打 v0.1.0 tag、推送**
   - `git tag v0.1.0 && git push origin v0.1.0`
   - `dart pub publish --dry-run` 验证
   - 设置 pub.dev verified publisher（需要用户在 pub.dev 完成域名验证）
   - 提示用户执行 `dart pub publish`（需要 OAuth）

5. **本项目集成**
   - flutter-linglong-store/pubspec.yaml 添加 path 依赖
   - 创建 `lib/core/migrations/` 目录
   - 实现 `SharedPrefsMigrationStateRepository`
   - 实现 `FileMigrationLock`（基于 `dart:io` 文件锁）
   - 改造 main.dart 接入点
   - 写业务层异常兜底 UI（弹窗「清理所有数据」）
   - 写业务层测试

6. **本项目发版前切换为 pub.dev 依赖**
   - 验证 pub.dev 包可正常 `pub get`
   - pubspec.yaml 切换为 `app_data_migrations: ^0.1.0`

---

## 12. 边界与约束

| 约束 | 说明 |
|------|------|
| 单向迁移 | 仅支持升级方向，不支持回滚 undo |
| 进程内并发安全 | 框架自带 `_Mutex`，同一 Runner 实例多次调用 run() 串行 |
| 跨进程并发安全 | 业务层注入 `MigrationLock` 实现（典型文件锁）；不注入则不保证 |
| id 永不复用 | 已发布的 V{id} 实现类不得删除或重命名，需要"取消"必须新增 V{id+1} 反向操作 |
| 单点失败不回滚 | 已 markApplied 的不会撤销；下次启动从失败点继续 |
| **V 脚本必须幂等** | 框架不检测新装，新装用户也会执行所有 V。详见 `doc/03-迁移脚本编写指南.md` 与 `doc/10-常见问题.md` Q15 |
| 框架零业务依赖 | 不引入 shared_preferences / hive / path_provider / flutter；仅依赖 `dart:io`（标准库） |
| 桌面/移动端优先 | 依赖 `dart:io` 文件 API，不支持 Flutter Web；典型场景：Linux / macOS / Windows / Android / iOS 桌面或 CLI |
| Dart SDK 下限 | `sdk: '>=3.0.0 <4.0.0'`，确保 `interface class` 可用 |

---

## 13. 开放问题（待 writing-plans 阶段细化）

- 文件锁的具体超时时间（默认值或参数化）
- 文件锁实现是否需要在框架 example 中提供 dart:io 之外的备选实现
- pub.dev verified publisher 用哪个域名（个人 / 组织）
- CHANGELOG.md 的初版详细程度

这些在实施计划阶段决定，不影响本设计通过。
