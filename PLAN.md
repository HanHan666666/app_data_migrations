# app_data_migrations Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 实现一个纯 Dart 的轻量级版本数据迁移框架（灵感来自 Flyway），发布到 GitHub + pub.dev，并集成到 flutter-linglong-store。

**Architecture:** 框架层只做调度（注册表校验 → 加进程内/跨进程锁 → 顺序执行 → 写入 applied → 失败抛异常），零业务依赖（不 import shared_preferences / hive / path / dart:io / flutter）。业务层注入 `MigrationStateRepository`（状态存储）与 `MigrationLock`（跨进程锁）的具体实现。

**Tech Stack:** 纯 Dart（sdk >=3.0.0 <4.0.0）；测试用 `dart test`；零运行时三方依赖；example 中按需引入 `shared_preferences` / `hive` / `path`。

**Spec:** `DESIGN.md`（同目录）。

---

## File Structure

### app_data_migrations 仓库（独立项目，路径 `../app_data_migrations`）

```
app_data_migrations/
├── DESIGN.md                                    # 已存在
├── PLAN.md                                      # 本文档
├── README.md                                    # 中文门面（含 30 秒上手）
├── LICENSE                                      # MIT
├── CHANGELOG.md                                 # 版本变更记录
├── pubspec.yaml                                 # 纯 Dart package 元数据
├── analysis_options.yaml
├── .gitignore
├── lib/
│   ├── app_data_migrations.dart                 # 唯一公共导出
│   └── src/
│       ├── migration.dart                       # 迁移脚本契约
│       ├── migration_state_repository.dart      # 状态仓库抽象
│       ├── migration_lock.dart                  # 跨进程锁抽象
│       ├── migration_runner.dart                # 调度器
│       ├── migration_result.dart                # 结果模型
│       ├── migration_exceptions.dart            # 异常类型
│       └── _mutex.dart                          # 进程内私有锁实现
├── doc/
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
│   ├── minimal_example/                         # InMemoryRepository + NoOpLock
│   ├── shared_preferences_example/              # SharedPreferences + 文件锁
│   ├── hive_example/                            # Hive + 文件锁
│   └── file_example/                            # JSON 文件 + 文件锁
└── test/
    ├── migration_runner_test.dart
    ├── migration_id_conflict_test.dart
    ├── migration_lock_test.dart
    ├── mutex_test.dart
    ├── in_memory_state_repository_test.dart
    └── helpers/
        ├── in_memory_state_repository.dart
        └── noop_migration_lock.dart
```

### flutter-linglong-store 集成（路径 `../flutter-linglong-store`）

```
flutter-linglong-store/
├── pubspec.yaml                                                  # 新增 path 依赖
├── lib/
│   ├── main.dart                                                 # 改造接入点
│   └── core/migrations/
│       ├── migrations.dart                                       # 业务手动注册表
│       ├── shared_prefs_migration_state_repository.dart          # 业务侧状态仓库
│       ├── file_migration_lock.dart                              # 业务侧文件锁
│       └── scripts/                                              # 具体 V 脚本目录（首版空）
└── test/
    └── unit/core/migrations/
        ├── shared_prefs_migration_state_repository_test.dart
        ├── file_migration_lock_test.dart
        └── migration_runner_integration_test.dart
```

---

## Phase 1: 仓库骨架

### Task 1: 创建 app_data_migrations 仓库骨架

**Files:**
- Create: `app_data_migrations/.gitignore`
- Create: `app_data_migrations/LICENSE`
- Create: `app_data_migrations/pubspec.yaml`
- Create: `app_data_migrations/analysis_options.yaml`
- Create: `app_data_migrations/README.md`（占位）

- [ ] **Step 1: 初始化 git 仓库**

```bash
cd /home/han/code/app_data_migrations
git init -b master
```

Expected: `Initialized empty Git repository in /home/han/code/app_data_migrations/.git/`

- [ ] **Step 2: 写 .gitignore**

文件 `app_data_migrations/.gitignore`：

```gitignore
# Dart / Flutter
.dart_tool/
.flutter-plugins
.flutter-plugins-dependencies
.packages
.pub-cache/
.pub/
build/
*.iml
.idea/
.vscode/
*.log

# 平台产物
linux/flutter/ephemeral/
macos/Flutter/ephemeral/
windows/flutter/ephemeral/

# 测试覆盖率
coverage/
lcov.info

# 临时文件
*.swp
.DS_Store
```

- [ ] **Step 3: 写 LICENSE（MIT）**

文件 `app_data_migrations/LICENSE`：

```
MIT License

Copyright (c) 2024-2026 HanHan666666

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

- [ ] **Step 4: 写 pubspec.yaml**

文件 `app_data_migrations/pubspec.yaml`：

```yaml
name: app_data_migrations
description: 轻量级 Dart 应用数据迁移框架，灵感来自 Flyway。按注册顺序自动执行未应用的数据迁移脚本，支持跨进程并发控制。
version: 0.1.0
repository: https://github.com/HanHan666666/app_data_migrations
issue_tracker: https://github.com/HanHan666666/app_data_migrations/issues
topics:
  - migration
  - database
  - flyway
  - storage

environment:
  sdk: '>=3.0.0 <4.0.0'

dev_dependencies:
  lints: ^4.0.0
  test: ^1.25.0
```

- [ ] **Step 5: 写 analysis_options.yaml**

文件 `app_data_migrations/analysis_options.yaml`：

```yaml
include: package:lints/recommended.yaml

linter:
  rules:
    - prefer_single_quotes
    - require_trailing_commas
    - sort_constructors_first

analyzer:
  exclude:
    - 'example/**'
```

- [ ] **Step 6: 写占位 README.md**

文件 `app_data_migrations/README.md`：

```markdown
# app_data_migrations

> ⚠️ 本文档为占位版本，框架代码完成后会回填完整内容。

轻量级 Dart 应用数据迁移框架，灵感来自 Flyway。

详细设计见 [DESIGN.md](DESIGN.md)，实施计划见 [PLAN.md](PLAN.md)。

## License

MIT
```

- [ ] **Step 7: 创建 GitHub 远程仓库**

```bash
gh repo create HanHan666666/app_data_migrations \
  --public \
  --description "轻量级 Dart 应用数据迁移框架，灵感来自 Flyway" \
  --clone=false
```

Expected: `✓ Created repository HanHan666666/app_data_migrations on github.com`

- [ ] **Step 8: 首次提交并推送**

```bash
cd /home/han/code/app_data_migrations
git add .gitignore LICENSE pubspec.yaml analysis_options.yaml README.md DESIGN.md PLAN.md
git commit -m "chore: 仓库初始化，添加设计文档与脚手架"
git remote add origin https://github.com/HanHan666666/app_data_migrations.git
git push -u origin master
```

Expected: 推送成功，DESIGN.md / PLAN.md / 脚手架文件全部上 GitHub。

---

## Phase 2: 框架核心代码（TDD）

### Task 2: 异常类型 + 结果模型（数据类）

**Files:**
- Create: `app_data_migrations/lib/src/migration_exceptions.dart`
- Create: `app_data_migrations/lib/src/migration_result.dart`

- [ ] **Step 1: 写异常类型**

文件 `app_data_migrations/lib/src/migration_exceptions.dart`：

```dart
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
  const MigrationIdConflictException({required this.conflictingId, required this.allIds});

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
```

- [ ] **Step 2: 写结果模型**

文件 `app_data_migrations/lib/src/migration_result.dart`：

```dart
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
```

- [ ] **Step 3: 验证编译**

Run: `cd /home/han/code/app_data_migrations && dart analyze lib/src/migration_exceptions.dart lib/src/migration_result.dart`
Expected: `No issues found!`

- [ ] **Step 4: 提交**

```bash
cd /home/han/code/app_data_migrations
git add lib/src/migration_exceptions.dart lib/src/migration_result.dart
git commit -m "feat: 添加异常类型与结果模型"
```

---

### Task 3: 三个核心抽象接口（Migration / Repository / Lock）

**Files:**
- Create: `app_data_migrations/lib/src/migration.dart`
- Create: `app_data_migrations/lib/src/migration_state_repository.dart`
- Create: `app_data_migrations/lib/src/migration_lock.dart`

- [ ] **Step 1: 写 Migration 接口**

文件 `app_data_migrations/lib/src/migration.dart`：

```dart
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
```

- [ ] **Step 2: 写 MigrationStateRepository 接口**

文件 `app_data_migrations/lib/src/migration_state_repository.dart`：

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
```

- [ ] **Step 3: 写 MigrationLock 接口**

文件 `app_data_migrations/lib/src/migration_lock.dart`：

```dart
/// 跨进程并发锁抽象。
///
/// 业务层必须提供实现，典型方案是基于 `dart:io` 的文件锁。
/// 框架不强制实现细节，业务层可使用：
/// - 文件锁（推荐，跨 Linux / macOS / Windows 通用）
/// - 命名信号量（平台特定）
/// - 系统服务（D-Bus 等）
///
/// 业务层可以选择不注入 lock（向 [MigrationRunner] 传入 null），
/// 此时仅依赖框架内部的 _Mutex 做进程内串行，无法阻止多窗口并发。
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

- [ ] **Step 4: 验证编译**

Run: `cd /home/han/code/app_data_migrations && dart analyze lib/src/`
Expected: `No issues found!`

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/app_data_migrations
git add lib/src/migration.dart lib/src/migration_state_repository.dart lib/src/migration_lock.dart
git commit -m "feat: 添加 Migration / Repository / Lock 三个核心抽象接口"
```

---

### Task 4: 进程内 _Mutex（TDD）

**Files:**
- Create: `app_data_migrations/lib/src/_mutex.dart`
- Create: `app_data_migrations/test/mutex_test.dart`

- [ ] **Step 1: 写失败测试**

文件 `app_data_migrations/test/mutex_test.dart`：

```dart
import 'dart:async';

import 'package:app_data_migrations/src/_mutex.dart';
import 'package:test/test.dart';

void main() {
  group('_Mutex', () {
    test('串行执行多个 synchronized 调用，按到达顺序执行', () async {
      final mutex = _Mutex();
      final order = <int>[];

      final futures = [
        mutex.synchronized(() async {
          order.add(1);
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }),
        mutex.synchronized(() async {
          order.add(2);
        }),
        mutex.synchronized(() async {
          order.add(3);
        }),
      ];

      await Future.wait(futures);
      expect(order, [1, 2, 3]);
    });

    test('action 抛异常时锁被正确释放，后续调用可继续', () async {
      final mutex = _Mutex();

      await expectLater(
        mutex.synchronized(() async {
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );

      // 锁应已释放，再次进入不阻塞。
      var entered = false;
      await mutex.synchronized(() async {
        entered = true;
      });
      expect(entered, isTrue);
    });

    test('返回值正确传递', () async {
      final mutex = _Mutex();
      final result = await mutex.synchronized(() async => 42);
      expect(result, 42);
    });
  });
}
```

- [ ] **Step 2: 运行测试确认失败**

Run: `cd /home/han/code/app_data_migrations && dart test test/mutex_test.dart`
Expected: FAIL，错误信息类似 `Error when trying to load 'package:app_data_migrations/src/_mutex.dart'` 或 `_Mutex is not defined`。

- [ ] **Step 3: 写最小实现**

文件 `app_data_migrations/lib/src/_mutex.dart`：

```dart
/// 进程内并发锁，基于 `Completer` 实现。
///
/// 仅在框架内部使用（私有类），不暴露给业务层。
/// 保证同一 MigrationRunner 实例上并发的 run() 调用串行执行，
/// 防御业务代码错误地多次 await run()。
///
/// 不能阻止跨进程并发——跨进程并发由 [MigrationLock] 处理。
class _Mutex {
  Completer<void>? _completer;

  /// 在持锁状态下执行 [action]，串行化所有调用。
  Future<T> synchronized<T>(Future<T> Function() action) async {
    while (_completer != null) {
      await _completer!.future;
    }
    _completer = Completer<void>();
    try {
      return await action();
    } finally {
      final c = _completer;
      _completer = null;
      c?.complete();
    }
  }
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `cd /home/han/code/app_data_migrations && dart test test/mutex_test.dart`
Expected: PASS（3 个测试全部通过）。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/app_data_migrations
git add lib/src/_mutex.dart test/mutex_test.dart
git commit -m "feat: 添加进程内 _Mutex 实现"
```

---

### Task 5: 测试 helpers（InMemoryStateRepository + NoOpMigrationLock）

**Files:**
- Create: `app_data_migrations/test/helpers/in_memory_state_repository.dart`
- Create: `app_data_migrations/test/helpers/noop_migration_lock.dart`

- [ ] **Step 1: 写 InMemoryStateRepository**

文件 `app_data_migrations/test/helpers/in_memory_state_repository.dart`：

```dart
import 'package:app_data_migrations/src/migration_state_repository.dart';

/// 内存版 [MigrationStateRepository]，仅用于测试。
///
/// 不做持久化，进程退出即丢失。
class InMemoryStateRepository implements MigrationStateRepository {
  InMemoryStateRepository({List<String>? initial}) : _applied = {...?initial};

  final Set<String> _applied;

  @override
  Future<List<String>> loadApplied() async {
    return _applied.toList();
  }

  @override
  Future<void> markApplied(String id) async {
    _applied.add(id);
  }
}
```

- [ ] **Step 2: 写 NoOpMigrationLock**

文件 `app_data_migrations/test/helpers/noop_migration_lock.dart`：

```dart
import 'package:app_data_migrations/src/migration_lock.dart';

/// 空操作 [MigrationLock]，仅用于测试。
///
/// 直接执行 action，不做任何加锁。
class NoOpMigrationLock implements MigrationLock {
  @override
  Future<T> synchronized<T>(Future<T> Function() action) {
    return action();
  }
}
```

- [ ] **Step 3: 写测试覆盖 helpers 自身**

文件 `app_data_migrations/test/in_memory_state_repository_test.dart`：

```dart
import 'package:test/test.dart';

import 'helpers/in_memory_state_repository.dart';

void main() {
  group('InMemoryStateRepository', () {
    test('初始无已应用', () async {
      final repo = InMemoryStateRepository();
      expect(await repo.loadApplied(), isEmpty);
    });

    test('markApplied 后能读到', () async {
      final repo = InMemoryStateRepository();
      await repo.markApplied('v001');
      await repo.markApplied('v002');
      final applied = await repo.loadApplied();
      expect(applied, containsAll(['v001', 'v002']));
      expect(applied.length, 2);
    });

    test('markApplied 幂等', () async {
      final repo = InMemoryStateRepository();
      await repo.markApplied('v001');
      await repo.markApplied('v001'); // 重复调用不报错，不增加
      expect((await repo.loadApplied()).length, 1);
    });

    test('支持初始 applied', () async {
      final repo = InMemoryStateRepository(initial: ['v001']);
      expect(await repo.loadApplied(), ['v001']);
    });
  });
}
```

- [ ] **Step 4: 运行测试确认通过**

Run: `cd /home/han/code/app_data_migrations && dart test test/in_memory_state_repository_test.dart`
Expected: PASS（4 个测试全部通过）。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/app_data_migrations
git add test/helpers/ test/in_memory_state_repository_test.dart
git commit -m "test: 添加 InMemoryStateRepository 与 NoOpMigrationLock 测试 helpers"
```

---

### Task 6: MigrationRunner 主体（TDD）

**Files:**
- Create: `app_data_migrations/test/migration_runner_test.dart`
- Create: `app_data_migrations/test/migration_id_conflict_test.dart`
- Create: `app_data_migrations/test/migration_lock_test.dart`
- Create: `app_data_migrations/lib/src/migration_runner.dart`

- [ ] **Step 1: 写 MigrationRunner 完整测试**

文件 `app_data_migrations/test/migration_runner_test.dart`：

```dart
import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_exceptions.dart';
import 'package:app_data_migrations/src/migration_lock.dart';
import 'package:app_data_migrations/src/migration_runner.dart';
import 'package:app_data_migrations/src/migration_state_repository.dart';
import 'package:test/test.dart';

import 'helpers/in_memory_state_repository.dart';
import 'helpers/noop_migration_lock.dart';

/// 测试用的假迁移脚本。
class _FakeMigration implements Migration {
  _FakeMigration(this.id, this.description, {this.behavior});

  @override
  final String id;

  @override
  final String description;

  /// 自定义行为；抛异常表示失败。
  final Future<void> Function()? behavior;

  /// up() 是否被调用过。
  bool invoked = false;

  @override
  Future<void> up() async {
    invoked = true;
    if (behavior != null) {
      await behavior!();
    }
  }
}

void main() {
  group('MigrationRunner', () {
    test('空注册表直接返回空结果', () async {
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: const [],
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();
      expect(result.applied, isEmpty);
      expect(result.skipped, isEmpty);
    });

    test('全新应用，所有迁移按顺序执行', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration('v002', 'second'),
        _FakeMigration('v003', 'third'),
      ];
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();

      expect(result.applied.map((r) => r.id), ['v001', 'v002', 'v003']);
      expect(migrations.every((m) => m.invoked), isTrue);
      expect(await repo.loadApplied(), containsAll(['v001', 'v002', 'v003']));
    });

    test('部分已应用，只执行未应用的', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration('v002', 'second'),
        _FakeMigration('v003', 'third'),
      ];
      final repo = InMemoryStateRepository(initial: ['v001']);
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();

      expect(result.applied.map((r) => r.id), ['v002', 'v003']);
      expect(result.skipped, ['v001']);
      expect(migrations[0].invoked, isFalse); // v001 被跳过
      expect(migrations[1].invoked, isTrue);
      expect(migrations[2].invoked, isTrue);
    });

    test('全部已应用，全部跳过', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration('v002', 'second'),
      ];
      final repo = InMemoryStateRepository(initial: ['v001', 'v002']);
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      final result = await runner.run();

      expect(result.applied, isEmpty);
      expect(result.skipped, ['v001', 'v002']);
      expect(migrations.every((m) => m.invoked), isFalse);
    });

    test('单点失败抛 MigrationFailedException 并停止后续', () async {
      final migrations = [
        _FakeMigration('v001', 'first'),
        _FakeMigration(
          'v002',
          'second',
          behavior: () async {
            throw StateError('boom');
          },
        ),
        _FakeMigration('v003', 'third'),
      ];
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: migrations,
        lock: NoOpMigrationLock(),
      );

      await expectLater(
        runner.run(),
        throwsA(
          isA<MigrationFailedException>()
              .having((e) => e.failedMigrationId, 'failedMigrationId', 'v002')
              .having(
                (e) => e.failedMigrationDescription,
                'failedMigrationDescription',
                'second',
              )
              .having((e) => e.cause, 'cause', isA<StateError>()),
        ),
      );

      // v001 已应用，v003 没执行
      expect(await repo.loadApplied(), ['v001']);
      expect(migrations[0].invoked, isTrue);
      expect(migrations[1].invoked, isTrue);
      expect(migrations[2].invoked, isFalse);
    });

    test('lock=null 时不阻塞（仅靠 _Mutex 进程内串行）', () async {
      final repo = InMemoryStateRepository();
      final runner = MigrationRunner(
        repository: repo,
        migrations: [_FakeMigration('v001', 'first')],
        lock: null,
      );

      final result = await runner.run();
      expect(result.applied.map((r) => r.id), ['v001']);
    });

    test('注入自定义 lock，synchronized 被调用一次', () async {
      final repo = InMemoryStateRepository();
      var lockCallCount = 0;
      final countingLock = _CountingLock(() => lockCallCount++);
      final runner = MigrationRunner(
        repository: repo,
        migrations: [_FakeMigration('v001', 'first'), _FakeMigration('v002', 'second')],
        lock: countingLock,
      );

      await runner.run();
      expect(lockCallCount, 1); // 整次 run() 持锁一次
    });
  });
}

/// 计数 lock，验证 run() 调用 lock.synchronized 的次数。
class _CountingLock implements MigrationLock {
  _CountingLock(this.onEnter);

  final void Function() onEnter;

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    onEnter();
    return action();
  }
}
```

- [ ] **Step 2: 写 id 冲突测试**

文件 `app_data_migrations/test/migration_id_conflict_test.dart`：

```dart
import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_exceptions.dart';
import 'package:app_data_migrations/src/migration_runner.dart';
import 'package:test/test.dart';

import 'helpers/in_memory_state_repository.dart';
import 'helpers/noop_migration_lock.dart';

class _DummyMigration implements Migration {
  _DummyMigration(this.id);
  @override
  final String id;
  @override
  String get description => 'dummy';
  @override
  Future<void> up() async {}
}

void main() {
  test('注册表中 id 重复，run() 立即抛 MigrationIdConflictException', () async {
    final runner = MigrationRunner(
      repository: InMemoryStateRepository(),
      migrations: [
        _DummyMigration('v001'),
        _DummyMigration('v002'),
        _DummyMigration('v001'), // 重复
      ],
      lock: NoOpMigrationLock(),
    );

    await expectLater(
      runner.run(),
      throwsA(
        isA<MigrationIdConflictException>()
            .having((e) => e.conflictingId, 'conflictingId', 'v001'),
      ),
    );
  });

  test('冲突时不执行任何迁移', () async {
    var invokedCount = 0;
    final countingMigration = _CountingMigration('v001', () => invokedCount++);
    final runner = MigrationRunner(
      repository: InMemoryStateRepository(),
      migrations: [countingMigration, _CountingMigration('v001', () => invokedCount++)],
      lock: NoOpMigrationLock(),
    );

    await expectLater(runner.run(), throwsA(isA<MigrationIdConflictException>()));
    expect(invokedCount, 0);
  });
}

class _CountingMigration implements Migration {
  _CountingMigration(this.id, this.onUp);
  @override
  final String id;
  final void Function() onUp;
  @override
  String get description => 'counting';
  @override
  Future<void> up() async {
    onUp();
  }
}
```

- [ ] **Step 3: 写 lock 测试**

文件 `app_data_migrations/test/migration_lock_test.dart`：

```dart
import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_runner.dart';
import 'package:test/test.dart';

import 'helpers/in_memory_state_repository.dart';
import 'helpers/noop_migration_lock.dart';

class _OkMigration implements Migration {
  _OkMigration(this.id);
  @override
  final String id;
  @override
  String get description => 'ok';
  @override
  Future<void> up() async {}
}

void main() {
  test('NoOpMigrationLock 不阻塞，迁移正常执行', () async {
    final runner = MigrationRunner(
      repository: InMemoryStateRepository(),
      migrations: [_OkMigration('v001')],
      lock: NoOpMigrationLock(),
    );
    final result = await runner.run();
    expect(result.applied.length, 1);
  });

  test('NoOpMigrationLock.action 抛异常时正常冒泡', () async {
    final lock = NoOpMigrationLock();
    await expectLater(
      lock.synchronized(() async {
        throw StateError('boom');
      }),
      throwsA(isA<StateError>()),
    );
  });
}
```

- [ ] **Step 4: 运行所有测试确认失败**

Run: `cd /home/han/code/app_data_migrations && dart test test/migration_runner_test.dart test/migration_id_conflict_test.dart test/migration_lock_test.dart`
Expected: FAIL（`MigrationRunner` 未定义）。

- [ ] **Step 5: 写 MigrationRunner 实现**

文件 `app_data_migrations/lib/src/migration_runner.dart`：

```dart
import 'package:app_data_migrations/src/_mutex.dart';
import 'package:app_data_migrations/src/migration.dart';
import 'package:app_data_migrations/src/migration_exceptions.dart';
import 'package:app_data_migrations/src/migration_lock.dart';
import 'package:app_data_migrations/src/migration_result.dart';
import 'package:app_data_migrations/src/migration_state_repository.dart';

/// 迁移调度器。
///
/// 使用方式：
/// ```dart
/// final runner = MigrationRunner(
///   repository: myRepo,
///   migrations: [V001X(), V002Y()],
///   lock: FileMigrationLock(File('/path/to/.migration.lock')),
/// );
/// final result = await runner.run();
/// ```
///
/// 详细语义见 [DESIGN.md](../../DESIGN.md) 第 5.3 节。
class MigrationRunner {
  /// 构造函数。
  ///
  /// - [repository]：状态持久化抽象，业务层注入
  /// - [migrations]：业务层手动维护的注册表，按列表顺序执行
  /// - [lock]：跨进程并发锁抽象，业务层注入实现（典型：文件锁）。
  ///   传入 null 时仅依赖框架内部的 [_Mutex]，不阻止多窗口并发
  MigrationRunner({
    required MigrationStateRepository repository,
    required List<Migration> migrations,
    MigrationLock? lock,
  })  : _repository = repository,
        _migrations = List.unmodifiable(migrations),
        _lock = lock;

  final MigrationStateRepository _repository;
  final List<Migration> _migrations;
  final MigrationLock? _lock;
  final _Mutex _mutex = _Mutex();

  /// 执行所有未应用的迁移。
  ///
  /// 流程见 [DESIGN.md] 第 6.1 节。
  Future<MigrationResult> run() async {
    return _mutex.synchronized(() async {
      if (_lock != null) {
        return _lock!.synchronized(_runInternal);
      }
      return _runInternal();
    });
  }

  Future<MigrationResult> _runInternal() async {
    _assertNoIdConflicts();

    final applied = await _repository.loadApplied();
    final appliedSet = applied.toSet();

    final newApplied = <MigrationRecord>[];
    final skipped = <String>[];
    final overall = Stopwatch()..start();

    for (final migration in _migrations) {
      if (appliedSet.contains(migration.id)) {
        skipped.add(migration.id);
        continue;
      }
      final sw = Stopwatch()..start();
      try {
        await migration.up();
      } on MigrationFailedException {
        rethrow;
      } catch (e, st) {
        throw MigrationFailedException(
          failedMigrationId: migration.id,
          failedMigrationDescription: migration.description,
          cause: e,
          stackTrace: st,
        );
      }
      sw.stop();
      await _repository.markApplied(migration.id);
      newApplied.add(
        MigrationRecord(
          id: migration.id,
          description: migration.description,
          elapsed: sw.elapsed,
        ),
      );
    }

    overall.stop();
    return MigrationResult(
      applied: newApplied,
      skipped: skipped,
      elapsed: overall.elapsed,
    );
  }

  /// 校验注册表 id 无重复。重复时抛 [MigrationIdConflictException]。
  void _assertNoIdConflicts() {
    final seen = <String>{};
    for (final m in _migrations) {
      if (!seen.add(m.id)) {
        throw MigrationIdConflictException(
          conflictingId: m.id,
          allIds: _migrations.map((e) => e.id).toList(),
        );
      }
    }
  }
}
```

- [ ] **Step 6: 运行所有测试确认通过**

Run: `cd /home/han/code/app_data_migrations && dart test`
Expected: PASS（所有测试用例通过）。

- [ ] **Step 7: 检查测试覆盖率**

Run: `cd /home/han/code/app_data_migrations && dart test --coverage=coverage && dart run coverage:format_coverage -i coverage -l`
Expected: 总行覆盖率 ≥ 90%。

- [ ] **Step 8: 提交**

```bash
cd /home/han/code/app_data_migrations
git add lib/src/migration_runner.dart test/migration_runner_test.dart test/migration_id_conflict_test.dart test/migration_lock_test.dart
git commit -m "feat: 实现 MigrationRunner 调度器，覆盖完整测试用例"
```

---

### Task 7: 公共导出 + dart analyze 全量验证

**Files:**
- Create: `app_data_migrations/lib/app_data_migrations.dart`

- [ ] **Step 1: 写公共导出**

文件 `app_data_migrations/lib/app_data_migrations.dart`：

```dart
/// 轻量级 Dart 应用数据迁移框架。
///
/// 灵感来自 Flyway。详细使用文档见 `doc/` 目录。
///
/// 快速上手：
/// ```dart
/// import 'package:app_data_migrations/app_data_migrations.dart';
///
/// final runner = MigrationRunner(
///   repository: myRepository,
///   migrations: [V001Init(), V002AddIndex()],
///   lock: FileMigrationLock(File('/path/.lock')),
/// );
/// final result = await runner.run();
/// ```
library app_data_migrations;

export 'src/migration.dart';
export 'src/migration_state_repository.dart';
export 'src/migration_lock.dart';
export 'src/migration_runner.dart';
export 'src/migration_result.dart';
export 'src/migration_exceptions.dart';
```

- [ ] **Step 2: 全量 analyze + test**

Run: `cd /home/han/code/app_data_migrations && dart analyze && dart test`
Expected: analyze `No issues found!`；test 全部通过。

- [ ] **Step 3: 提交**

```bash
cd /home/han/code/app_data_migrations
git add lib/app_data_migrations.dart
git commit -m "feat: 添加公共导出库"
```

---

## Phase 3: 文档

### Task 8: 回填 README.md

**Files:**
- Modify: `app_data_migrations/README.md`

- [ ] **Step 1: 写完整 README**

完整覆盖文件 `app_data_migrations/README.md`：

````markdown
# app_data_migrations

> 轻量级 Dart 应用数据迁移框架，灵感来自 [Flyway](https://flywaydb.org/)。

为 Flutter / Dart 应用提供版本化的数据迁移能力：每次发版需要做的数据修补（key 重命名、Hive box 重建、文件格式升级等），写成独立的 V 脚本，框架按注册顺序自动执行未应用的脚本。

## 特性

- ✅ 纯 Dart，零运行时依赖（不依赖 Flutter / shared_preferences / hive / dart:io）
- ✅ 跨进程并发控制（业务层注入文件锁实现）
- ✅ 失败可定位（业务层捕获 `MigrationFailedException` 决定 UI 兜底）
- ✅ 完整可测试（框架自带 `InMemoryStateRepository` / `NoOpMigrationLock`）
- ✅ 跨版本自动补齐（从任意旧版升级，自动执行所有未应用的迁移）

## 安装

```yaml
dependencies:
  app_data_migrations: ^0.1.0
```

开发期可用 git tag 或本地 path 依赖：

```yaml
dependencies:
  app_data_migrations:
    git:
      url: https://github.com/HanHan666666/app_data_migrations.git
      ref: v0.1.0
```

## 30 秒快速上手

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

// 1. 实现 Migration
class V001ClearLegacyCache implements Migration {
  @override
  String get id => 'v001';
  @override
  String get description => '清理 v0.x 残留的旧缓存键';
  @override
  Future<void> up() async {
    // 你的迁移逻辑
  }
}

// 2. 准备 Repository（业务侧基于 SharedPreferences / Hive / 文件等）
final repository = MyRepository();

// 3. 准备 Lock（业务侧基于文件锁，可选）
final lock = MyFileLock(File('/path/.migration.lock'));

// 4. 调用 run
final runner = MigrationRunner(
  repository: repository,
  migrations: [V001ClearLegacyCache()],
  lock: lock,
);
try {
  final result = await runner.run();
  print('应用 ${result.applied.length} / 跳过 ${result.skipped.length}');
} on MigrationFailedException catch (e) {
  // 业务层兜底：弹窗「清理所有数据」并退出
  print('迁移失败: ${e.failedMigrationId}');
  exit(1);
}
```

## 文档

详细文档位于 [`doc/`](doc/) 目录：

- [快速开始](doc/01-快速开始.md)
- [核心概念](doc/02-核心概念.md)
- [迁移脚本编写指南](doc/03-迁移脚本编写指南.md)
- [状态仓库实现指南](doc/04-状态仓库实现指南.md)
- [跨进程锁实现指南](doc/05-跨进程锁实现指南.md)
- [错误处理与回滚策略](doc/06-错误处理与回滚策略.md)
- [测试迁移脚本](doc/07-测试迁移脚本.md)
- [集成到 Flutter 项目](doc/08-集成到 Flutter 项目.md)
- [API 参考](doc/09-API 参考.md)
- [常见问题](doc/10-常见问题.md)

## 示例

四个独立子示例位于 [`example/`](example/)：

| 示例 | 用途 |
|------|------|
| `minimal_example/` | 内存仓库 + 空锁，最小可运行 |
| `shared_preferences_example/` | SharedPreferences + 文件锁 |
| `hive_example/` | Hive box + 文件锁 |
| `file_example/` | JSON 文件 + 文件锁 |

## 设计与计划

- [DESIGN.md](DESIGN.md)：完整设计文档
- [PLAN.md](PLAN.md)：实施计划

## License

MIT
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add README.md
git commit -m "docs: 回填完整 README，含 30 秒上手与文档索引"
```

---

### Task 9: 写 doc/01-快速开始.md

**Files:**
- Create: `app_data_migrations/doc/01-快速开始.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/01-快速开始.md`：

````markdown
# 快速开始

本指南带你在 5 分钟内跑通 app_data_migrations 的最小示例。完成后你将了解：
- 如何实现一个迁移脚本
- 如何准备状态仓库（用内存版本即可）
- 如何调用 Runner 执行迁移

## 前置条件

- Dart SDK >= 3.0.0
- 一个 Dart 项目（Flutter / 纯 Dart 都可）

## Step 1：添加依赖

`pubspec.yaml`：

```yaml
dependencies:
  app_data_migrations: ^0.1.0
```

执行：

```bash
dart pub get
```

## Step 2：实现一个迁移脚本

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

/// 把旧的 SharedPreferences key "theme_mode" 重命名为 "app.theme.mode"。
class V001RenameThemeKey implements Migration {
  @override
  String get id => 'v001'; // 全局唯一，永不复用

  @override
  String get description => '把旧 key theme_mode 重命名为 app.theme.mode';

  @override
  Future<void> up() async {
    // 实际项目里这里读写 SharedPreferences / Hive / 文件等
    print('执行 v001：重命名 theme_mode → app.theme.mode');
  }
}
```

**关键约定**：
- `id` 一旦发布永久不得复用、不得修改
- 类名建议格式 `V{三位数字}_{PascalCase 描述}`

## Step 3：实现状态仓库

生产环境用 SharedPreferences / Hive / 文件等；本例用最简单的内存实现：

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

class InMemoryRepository implements MigrationStateRepository {
  final Set<String> _applied = {};

  @override
  Future<List<String>> loadApplied() async => _applied.toList();

  @override
  Future<void> markApplied(String id) async {
    _applied.add(id);
  }
}
```

## Step 4：调用 Runner

```dart
void main() async {
  final runner = MigrationRunner(
    repository: InMemoryRepository(),
    migrations: [V001RenameThemeKey()],
    lock: null, // 单进程示例不注入 lock
  );

  final result = await runner.run();
  print('应用 ${result.applied.length} 个 / 跳过 ${result.skipped.length} 个');
  print('耗时：${result.elapsed}');

  // 再次调用，所有迁移都已被应用
  final result2 = await runner.run();
  print('第二次：应用 ${result2.applied.length} 个 / 跳过 ${result2.skipped.length} 个');
}
```

预期输出：

```
执行 v001：重命名 theme_mode → app.theme.mode
应用 1 个 / 跳过 0 个
耗时：0:00:00.001234
第二次：应用 0 个 / 跳过 1 个
```

## 下一步

- 跨进程并发？看 [跨进程锁实现指南](05-跨进程锁实现指南.md)
- 失败如何处理？看 [错误处理与回滚策略](06-错误处理与回滚策略.md)
- 接入 Flutter 项目？看 [集成到 Flutter 项目](08-集成到 Flutter 项目.md)
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/01-快速开始.md
git commit -m "docs: 添加 doc/01-快速开始.md"
```

---

### Task 10: 写 doc/02-核心概念.md

**Files:**
- Create: `app_data_migrations/doc/02-核心概念.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/02-核心概念.md`：

````markdown
# 核心概念

本文解释 app_data_migrations 的核心概念与协作关系。建议先看完 [快速开始](01-快速开始.md) 再阅读本文。

## 五个核心概念

| 概念 | 角色 | 谁实现 |
|------|------|--------|
| **Migration** | 单个迁移脚本 | 业务层 |
| **MigrationStateRepository** | 已应用迁移的持久化 | 业务层（实现接口） |
| **MigrationLock** | 跨进程并发锁 | 业务层（实现接口，可空） |
| **MigrationRunner** | 调度器 | 框架 |
| **MigrationResult** | 一次 run() 的结果 | 框架 |

## 协作关系图

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"

class Migration {
  + id : String
  + description : String
  + up() : Future<void>
}

interface MigrationStateRepository {
  + loadApplied() : Future<List<String>>
  + markApplied(id) : Future<void>
}

interface MigrationLock {
  + synchronized<T>(action) : Future<T>
}

class MigrationRunner {
  + run() : Future<MigrationResult>
}

class MigrationResult {
  + applied : List<MigrationRecord>
  + skipped : List<String>
  + elapsed : Duration
}

MigrationRunner o-- MigrationStateRepository
MigrationRunner o-- MigrationLock
MigrationRunner o-- Migration
MigrationRunner ..> MigrationResult
@enduml
```

## 概念详解

### Migration

迁移脚本契约。每个 V 脚本就是一个实现了 `Migration` 接口的类。

**id 的铁律**：
- 全局唯一
- 一旦发布，永不复用
- 一旦发布，永不修改
- 一旦发布，永不删除（实现类要保留在代码库里，否则旧用户升级后状态不一致）

**为什么 id 不能复用**：假设 v001 在 1.0 版本发布，用户 A 升级到 1.0 时执行了 v001，状态记录 `["v001"]`。如果 1.5 版本把 v001 改名或复用给别的逻辑，用户 A 升级到 1.5 时框架看到 `["v001"]` 已经应用，会跳过新逻辑——数据状态错乱。

### MigrationStateRepository

记录"哪些 id 已应用"。可以理解为 Flyway 的 `schema_version` 表。

常见实现：
- SharedPreferences：`{"app.migration.applied": ["v001", "v002"]}`
- Hive：单个 box 存所有 applied id
- 文件：`migration_state.json`

要求：
- `loadApplied()` 返回 List，顺序无关
- `markApplied(id)` 幂等

### MigrationLock

跨进程并发锁。框架只定义接口，实现由业务层负责。

**为什么需要**：用户可能同时启动多个应用窗口（多进程）。如果两个进程同时跑迁移，可能：
- 同时读取 applied 列表（旧值）
- 同时执行 v001
- 同时写入 applied，互相覆盖

**典型实现**：基于 `dart:io` 的文件锁：

```dart
class FileMigrationLock implements MigrationLock {
  FileMigrationLock(this.lockFile);
  final File lockFile;

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    final raf = await lockFile.open(mode: FileMode.write);
    try {
      await raf.lock(FileLock.blockingExclusive);
      return await action();
    } finally {
      await raf.unlock();
      await raf.close();
    }
  }
}
```

详见 [跨进程锁实现指南](05-跨进程锁实现指南.md)。

### MigrationRunner

调度器。业务层构造一次，启动时调用 `run()` 即可。

### MigrationResult

执行结果，主要用于日志展示。

## 关键约束回顾

- 框架层零业务依赖：不 import 任何存储 SDK
- 进程内并发：框架自带 `_Mutex`
- 跨进程并发：业务层注入 `MigrationLock`
- 单点失败不回滚：已 markApplied 的不会撤销
- id 永不复用：见上文
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/02-核心概念.md
git commit -m "docs: 添加 doc/02-核心概念.md"
```

---

### Task 11: 写 doc/03-迁移脚本编写指南.md

**Files:**
- Create: `app_data_migrations/doc/03-迁移脚本编写指南.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/03-迁移脚本编写指南.md`：

````markdown
# 迁移脚本编写指南

本文详细介绍如何编写 V 脚本，包括命名约定、幂等性、实战示例。

## 命名约定

| 项 | 约定 | 示例 |
|----|------|------|
| 文件名 | `v{三位数字}_{snake_case}.dart` | `v001_rename_theme_key.dart` |
| 类名 | `V{三位数字}{PascalCase}` | `V001RenameThemeKey` |
| `id` 字段 | 小写 `v{三位数字}` | `v001` |
| `description` | 一句话中文描述 | `把旧 key theme_mode 重命名为 app.theme.mode` |

## 模板

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

class V001RenameThemeKey implements Migration {
  const V001RenameThemeKey();

  @override
  String get id => 'v001';

  @override
  String get description => '把旧 key theme_mode 重命名为 app.theme.mode';

  @override
  Future<void> up() async {
    // 实际迁移逻辑
  }
}
```

## 关键原则

### 1. id 一旦发布永不复用、永不修改、永不删除

详见 [核心概念](02-核心概念.md#migration) 的说明。

### 2. 幂等性

`up()` 应该尽量保证重复执行不报错。原因：单点失败后下次启动会重试本脚本。

**反面示例**（非幂等）：

```dart
@override
Future<void> up() async {
  // 假设旧 key 必然存在，直接读取
  final value = prefs.getString('theme_mode'); // null 时会抛
  await prefs.setString('app.theme.mode', value!);
}
```

**正面示例**（幂等）：

```dart
@override
Future<void> up() async {
  final oldValue = prefs.getString('theme_mode');
  if (oldValue == null) {
    // 已经迁移过或本来就没有，跳过
    return;
  }
  await prefs.setString('app.theme.mode', oldValue);
  await prefs.remove('theme_mode');
}
```

### 3. 单一职责

一个 V 脚本只做一件事。多件事拆成多个 V 脚本。

### 4. 不要在 up() 里调用框架本身

不要在 V 脚本里构造 `MigrationRunner` 或调用 `run()`——会无限递归。

## 实战示例

### 示例 1：SharedPreferences key 重命名

```dart
class V001RenameThemeKey implements Migration {
  const V001RenameThemeKey(this.prefs);
  final SharedPreferences prefs;

  @override
  String get id => 'v001';
  @override
  String get description => '重命名 theme_mode → app.theme.mode';

  @override
  Future<void> up() async {
    final old = prefs.getString('theme_mode');
    if (old == null) return;
    await prefs.setString('app.theme.mode', old);
    await prefs.remove('theme_mode');
  }
}
```

### 示例 2：Hive box 重建

```dart
class V002RebuildAppCacheBox implements Migration {
  const V002RebuildAppCacheBox();
  @override
  String get id => 'v002';
  @override
  String get description => '清空旧格式 app_cache box 并重建';

  @override
  Future<void> up() async {
    if (!await Hive.boxExists('app_cache')) return;
    final box = await Hive.openBox('app_cache');
    await box.clear();
    await box.close();
  }
}
```

### 示例 3：文件迁移

```dart
class V003MigrateSeedFile implements Migration {
  const V003MigrateSeedFile(this.dataDir);
  final Directory dataDir;
  @override
  String get id => 'v003';
  @override
  String get description => '把旧 seed_v1.json 重命名为 seed.json';

  @override
  Future<void> up() async {
    final oldFile = File('${dataDir.path}/seed_v1.json');
    final newFile = File('${dataDir.path}/seed.json');
    if (!await oldFile.exists()) return;
    if (await newFile.exists()) {
      // 新文件已存在，删除旧的即可
      await oldFile.delete();
      return;
    }
    await oldFile.rename(newFile.path);
  }
}
```

## 测试 V 脚本

详见 [测试迁移脚本](07-测试迁移脚本.md)。
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/03-迁移脚本编写指南.md
git commit -m "docs: 添加 doc/03-迁移脚本编写指南.md"
```

---

### Task 12: 写 doc/04-状态仓库实现指南.md

**Files:**
- Create: `app_data_migrations/doc/04-状态仓库实现指南.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/04-状态仓库实现指南.md`：

````markdown
# 状态仓库实现指南

`MigrationStateRepository` 负责记录"哪些迁移 id 已应用"。本文给出三种典型实现的完整代码。

## 接口回顾

```dart
abstract interface class MigrationStateRepository {
  Future<List<String>> loadApplied();
  Future<void> markApplied(String id);
}
```

## 实现一：SharedPreferences（推荐用于 Flutter App）

```dart
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_data_migrations/app_data_migrations.dart';

class SharedPrefsMigrationStateRepository implements MigrationStateRepository {
  SharedPrefsMigrationStateRepository(this.prefs);

  /// 持有外部传入的实例，避免重复 getInstance。
  final SharedPreferences prefs;

  /// 状态 key。建议带应用前缀避免与其他配置冲突。
  static const _key = 'app.migration.applied';

  @override
  Future<List<String>> loadApplied() async {
    return prefs.getStringList(_key) ?? const [];
  }

  @override
  Future<void> markApplied(String id) async {
    final current = prefs.getStringList(_key) ?? const [];
    if (current.contains(id)) return; // 幂等
    await prefs.setStringList(_key, [...current, id]);
  }
}
```

**使用**：

```dart
final prefs = await SharedPreferences.getInstance();
final repo = SharedPrefsMigrationStateRepository(prefs);
```

## 实现二：Hive box

```dart
import 'package:hive/hive.dart';
import 'package:app_data_migrations/app_data_migrations.dart';

class HiveMigrationStateRepository implements MigrationStateRepository {
  HiveMigrationStateRepository(this.box);

  /// 专用 box，建议名 `migration_state`。
  final Box<String> box;

  /// 内部 key，复用单个 box 存所有 applied id。
  /// 用 List<String> 序列化保存。
  static const _listKey = 'applied_ids';

  @override
  Future<List<String>> loadApplied() async {
    final raw = box.get(_listKey, defaultValue: '')!;
    if (raw.isEmpty) return const [];
    return raw.split('\n');
  }

  @override
  Future<void> markApplied(String id) async {
    final current = await loadApplied();
    if (current.contains(id)) return;
    await box.put(_listKey, [...current, id].join('\n'));
  }
}
```

## 实现三：JSON 文件

```dart
import 'dart:convert';
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';

class FileMigrationStateRepository implements MigrationStateRepository {
  FileMigrationStateRepository(this.file);

  final File file;

  Future<Map<String, dynamic>> _read() async {
    if (!await file.exists()) return const {};
    final raw = await file.readAsString();
    if (raw.isEmpty) return const {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> _write(Map<String, dynamic> data) async {
    if (!await file.exists()) {
      await file.parent.create(recursive: true);
    }
    await file.writeAsString(jsonEncode(data));
  }

  @override
  Future<List<String>> loadApplied() async {
    final data = await _read();
    final list = data['applied'] as List<dynamic>?;
    if (list == null) return const [];
    return list.cast<String>();
  }

  @override
  Future<void> markApplied(String id) async {
    final data = await _read();
    final list = (data['applied'] as List<dynamic>?)?.cast<String>() ?? const [];
    if (list.contains(id)) return;
    data['applied'] = [...list, id];
    await _write(data);
  }
}
```

## 实现四：测试用 InMemoryStateRepository

```dart
class InMemoryStateRepository implements MigrationStateRepository {
  InMemoryStateRepository({List<String>? initial}) : _applied = {...?initial};
  final Set<String> _applied;

  @override
  Future<List<String>> loadApplied() async => _applied.toList();

  @override
  Future<void> markApplied(String id) async => _applied.add(id);
}
```

## 选型建议

| 场景 | 推荐 |
|------|------|
| Flutter App（已有 SharedPreferences） | SharedPreferences |
| Flutter App（已有 Hive） | Hive |
| 单进程 CLI / Server | JSON 文件 |
| 单元测试 | InMemoryStateRepository |
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/04-状态仓库实现指南.md
git commit -m "docs: 添加 doc/04-状态仓库实现指南.md"
```

---

### Task 13: 写 doc/05-跨进程锁实现指南.md

**Files:**
- Create: `app_data_migrations/doc/05-跨进程锁实现指南.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/05-跨进程锁实现指南.md`：

````markdown
# 跨进程锁实现指南

本文解释为什么需要跨进程锁、如何用 `dart:io` 文件锁实现、以及在多窗口应用中如何配置。

## 为什么需要

Flutter 桌面端用户可能因各种原因同时启动多个窗口（多进程）。如果两个进程同时执行迁移，会发生：

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"

concise "进程 A" as A
concise "进程 B" as B

@0
A is "load applied=[]" #Orange
B is "load applied=[]" #Orange

@10
A is "执行 v001" #Orange
B is "执行 v001" #Orange

@30
A is "mark applied=[v001]" #Orange
B is "mark applied=[v001]" #Orange

note right
  v001 被两个进程各执行一次
  如果 v001 非幂等 → 数据损坏
end note
@enduml
```

解决方法：在进入迁移逻辑前获取跨进程互斥锁。

## 接口

```dart
abstract interface class MigrationLock {
  Future<T> synchronized<T>(Future<T> Function() action);
}
```

## 推荐实现：基于 dart:io 文件锁

```dart
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';

class FileMigrationLock implements MigrationLock {
  FileMigrationLock(this.lockFile, {this.timeout = const Duration(minutes: 5)});

  /// 锁文件路径，建议放在应用数据目录下。
  /// 例如：~/.local/share/<app-id>/.migration.lock
  final File lockFile;

  /// 等锁超时时间。超时抛 [Timeout] 异常。
  final Duration timeout;

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    // 确保锁文件存在
    if (!await lockFile.exists()) {
      await lockFile.parent.create(recursive: true);
      await lockFile.create(recursive: true);
    }

    final raf = await lockFile.open(mode: FileMode.write);
    try {
      // 阻塞等待独占锁（POSIX flock 等价物）
      await raf.lock(FileLock.blockingExclusive).timeout(timeout);
      return await action();
    } finally {
      try {
        await raf.unlock();
      } catch (_) {
        // 进程退出时 OS 自动释放锁，unlock 失败可忽略
      }
      await raf.close();
    }
  }
}
```

## 在 Flutter 项目里使用

```dart
// main.dart
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_data_migrations/app_data_migrations.dart';

void main() async {
  final prefs = await SharedPreferences.getInstance();
  final dataDir = Directory('/home/user/.local/share/com.example.myapp');

  final repo = SharedPrefsMigrationStateRepository(prefs);
  final lock = FileMigrationLock(File('${dataDir.path}/.migration.lock'));

  final runner = MigrationRunner(
    repository: repo,
    migrations: [...],
    lock: lock,
  );

  await runner.run();
}
```

## 跨平台注意事项

| 平台 | 文件锁支持 |
|------|-----------|
| Linux | ✅ POSIX flock |
| macOS | ✅ POSIX flock |
| Windows | ✅ LockFileEx（Dart SDK 内部映射） |
| Android / iOS | ⚠️ 应用沙箱内通常单实例，但仍建议加锁 |
| Web | ❌ 不支持，需自己实现或留空 |

## 锁文件位置建议

- Linux: `~/.local/share/<app-id>/.migration.lock`
- macOS: `~/Library/Application Support/<app-id>/.migration.lock`
- Windows: `%APPDATA%\<app-id>\.migration.lock`

通过 `path_provider` 获取应用支持目录：

```dart
final dir = await getApplicationSupportDirectory();
final lockFile = File('${dir.path}/.migration.lock');
```

## 不注入 lock 会怎样

如果传入 `lock: null`：
- 框架仍会用进程内 `_Mutex` 保证单进程多次调用串行
- 但不阻止多窗口（多进程）并发 → 不推荐用于桌面应用

## 测试时怎么办

测试时用框架自带的 `NoOpMigrationLock`（不做任何加锁）：

```dart
final runner = MigrationRunner(
  repository: repo,
  migrations: [...],
  lock: NoOpMigrationLock(),
);
```

或自己实现计数 lock 验证调用次数：

```dart
class CountingLock implements MigrationLock {
  int callCount = 0;
  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    callCount++;
    return action();
  }
}
```
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/05-跨进程锁实现指南.md
git commit -m "docs: 添加 doc/05-跨进程锁实现指南.md"
```

---

### Task 14: 写 doc/06-错误处理与回滚策略.md

**Files:**
- Create: `app_data_migrations/doc/06-错误处理与回滚策略.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/06-错误处理与回滚策略.md`：

````markdown
# 错误处理与回滚策略

本文解释框架抛出哪些异常、业务层如何兜底、以及失败重试的标准流程。

## 异常类型

框架定义两个异常：

### MigrationFailedException

`Migration.up()` 抛出任意异常时，框架包装为此类型。

字段：
- `failedMigrationId`：失败的迁移 id
- `failedMigrationDescription`：失败的迁移描述
- `cause`：原始异常
- `stackTrace`：原始堆栈

### MigrationIdConflictException

注册表中有重复 id 时立即抛出。不执行任何迁移。

字段：
- `conflictingId`：冲突的 id
- `allIds`：所有 id 列表

## 框架的行为

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"

start

:run() 进入;
:获取 _Mutex 进程内锁;
if (lock != null) then (是)
  :进入 MigrationLock.synchronized;
endif
:校验 id 无重复;
if (冲突?) then (是)
  :抛 MigrationIdConflictException;
  |业务层 catch|;
  :记录日志;
  stop
endif

:读取 applied;
repeat :按顺序遍历
  if (已应用?) then (是)
    :skipped.add(id);
  else (否)
    :try { up(); }
    if (成功?) then (是)
      :markApplied(id);
      :applied.add(record);
    else (否)
      :包装为 MigrationFailedException;
      :抛出;
      |业务层 catch|;
      :兜底 UI;
      stop
    endif
  endif
repeat while (更多?)

:释放锁;
:return result;

stop
@enduml
```

## 业务层标准兜底模板

```dart
try {
  final result = await runner.run();
  logger.info('迁移完成: ${result.applied.length} 应用 / ${result.skipped.length} 跳过');
} on MigrationIdConflictException catch (e) {
  // 注册表错误，是开发 bug，应该立即崩溃让开发者发现
  logger.error('注册表 id 冲突: ${e.conflictingId}', e, StackTrace.current);
  rethrow;
} on MigrationFailedException catch (e) {
  logger.error('迁移失败: ${e.failedMigrationId}', e.cause, e.stackTrace);
  await _showMigrationFailedDialog(e);
  exit(1);
}
```

## 兜底 UI 示例

```dart
Future<void> _showMigrationFailedDialog(MigrationFailedException e) async {
  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: const Text('数据迁移失败'),
      content: Text(
        '应用数据无法完成升级（失败于 ${e.failedMigrationId}）。'
        '为避免数据损坏，建议清理所有数据后重新启动。'
        '\n\n原始错误：${e.cause}',
      ),
      actions: [
        TextButton(
          onPressed: () => exit(1),
          child: const Text('退出'),
        ),
        FilledButton(
          onPressed: () async {
            await _clearAllData();
            exit(0); // 重启由用户手动触发
          },
          child: const Text('清理所有数据'),
        ),
      ],
    ),
  );
}
```

## 重启重试

单点失败时已 markApplied 的迁移不会回滚（与 Flyway 一致）。下次启动重新调用 `run()` 即可从失败点继续。

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"

participant "进程 A\n第 1 次启动" as A1
participant "进程 A\n第 2 次启动" as A2
participant "Repository" as Repo
participant "v001" as V1
participant "v002" as V2
participant "v003" as V3

A1 -> Repo: load applied=[]
A1 -> V1: up()
V1 --> A1: ok
A1 -> Repo: mark v001
A1 -> V2: up()
V2 --> A1: ✗ throw
note right of A1
  v001 已 markApplied
  v003 没执行
end note
A1 -> A1: 兜底 UI，exit

A2 -> Repo: load applied=[v001]
A2 -> V1: (skipped)
A2 -> V2: up()
V2 --> A2: ok（重试成功）
A2 -> Repo: mark v002
A2 -> V3: up()
V3 --> A2: ok
A2 -> Repo: mark v003
@enduml
```

## 清理所有数据

如果连续重试都无法完成（说明 v 脚本本身有 bug），最稳妥的兜底是清理所有数据：

```dart
Future<void> _clearAllData() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.clear();
  final dir = await getApplicationSupportDirectory();
  await dir.delete(recursive: true);
  // 用户手动重启后从零开始
}
```

## 异常不要 try/catch 后吞掉

错误示范：

```dart
try {
  await runner.run();
} catch (_) {
  // 静默吞掉，应用继续启动
}
```

会导致：
- 用户数据处于半迁移状态
- 业务逻辑读到不一致的数据
- 后续 bug 难以排查

框架默认行为是抛出，业务层必须显式决定如何兜底。
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/06-错误处理与回滚策略.md
git commit -m "docs: 添加 doc/06-错误处理与回滚策略.md"
```

---

### Task 15: 写 doc/07-测试迁移脚本.md

**Files:**
- Create: `app_data_migrations/doc/07-测试迁移脚本.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/07-测试迁移脚本.md`：

````markdown
# 测试迁移脚本

本文介绍如何测试 V 脚本、Repository、Lock，以及框架自带的测试 helpers。

## 框架自带的测试 helpers

### InMemoryStateRepository

内存版 `MigrationStateRepository`，不持久化，进程退出即丢失。

```dart
import 'package:test/test.dart';
import 'helpers/in_memory_state_repository.dart';

void main() {
  test('初始无 applied', () async {
    final repo = InMemoryStateRepository();
    expect(await repo.loadApplied(), isEmpty);
  });

  test('带初始 applied', () async {
    final repo = InMemoryStateRepository(initial: ['v001', 'v002']);
    final applied = await repo.loadApplied();
    expect(applied, containsAll(['v001', 'v002']));
  });
}
```

### NoOpMigrationLock

空操作 `MigrationLock`，不加锁。

```dart
final runner = MigrationRunner(
  repository: repo,
  migrations: [...],
  lock: NoOpMigrationLock(),
);
```

## 单元测试 V 脚本

V 脚本是普通 Dart 类，直接单元测试即可：

```dart
import 'package:test/test.dart';
import 'package:mockito/mockito.dart';

void main() {
  test('V001 重命名 theme_mode', () async {
    final prefs = MockSharedPreferences();
    when(prefs.getString('theme_mode')).thenReturn('dark');
    when(prefs.setString(any, any)).thenAnswer((_) async => true);
    when(prefs.remove(any)).thenAnswer((_) async => true);

    final migration = V001RenameThemeKey(prefs);
    await migration.up();

    verify(prefs.setString('app.theme.mode', 'dark')).called(1);
    verify(prefs.remove('theme_mode')).called(1);
  });

  test('V001 幂等：旧 key 不存在时不操作', () async {
    final prefs = MockSharedPreferences();
    when(prefs.getString('theme_mode')).thenReturn(null);

    final migration = V001RenameThemeKey(prefs);
    await migration.up();

    verifyNever(prefs.setString(any, any));
  });
}
```

## 集成测试 MigrationRunner

直接构造 Runner 跑完整流程：

```dart
test('Runner 跳过已应用，只执行新的', () async {
  final repo = InMemoryStateRepository(initial: ['v001']);
  final runner = MigrationRunner(
    repository: repo,
    migrations: [V001RenameThemeKey(prefs), V002ClearHiveCache(hive)],
    lock: NoOpMigrationLock(),
  );

  final result = await runner.run();
  expect(result.skipped, ['v001']);
  expect(result.applied.map((r) => r.id), ['v002']);
});
```

## 测试失败场景

```dart
test('V 脚本抛异常时 Runner 抛 MigrationFailedException', () async {
  final repo = InMemoryStateRepository();
  final failingMigration = _ThrowingMigration();
  final runner = MigrationRunner(
    repository: repo,
    migrations: [failingMigration],
    lock: NoOpMigrationLock(),
  );

  await expectLater(
    runner.run(),
    throwsA(
      isA<MigrationFailedException>()
          .having((e) => e.failedMigrationId, 'failedMigrationId', 'v001'),
    ),
  );
});

class _ThrowingMigration implements Migration {
  @override
  String get id => 'v001';
  @override
  String get description => 'always fails';
  @override
  Future<void> up() async {
    throw StateError('boom');
  }
}
```

## 测试 Lock 调用

```dart
test('lock.synchronized 被调用一次', () async {
  var lockCallCount = 0;
  final lock = _CountingLock(() => lockCallCount++);
  final runner = MigrationRunner(
    repository: InMemoryStateRepository(),
    migrations: [_OkMigration()],
    lock: lock,
  );

  await runner.run();
  expect(lockCallCount, 1);
});
```

## 测试覆盖率

```bash
dart test --coverage=coverage
dart run coverage:format_coverage -i coverage -l
```

目标行覆盖率 ≥ 90%。
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/07-测试迁移脚本.md
git commit -m "docs: 添加 doc/07-测试迁移脚本.md"
```

---

### Task 16: 写 doc/08-集成到 Flutter 项目.md

**Files:**
- Create: `app_data_migrations/doc/08-集成到 Flutter 项目.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/08-集成到 Flutter 项目.md`：

````markdown
# 集成到 Flutter 项目

本文以 flutter-linglong-store 为例，演示如何在 Flutter 项目里接入 app_data_migrations。

## 整体接入位置

```plantuml
@startuml
skinparam defaultFontName "Noto Sans CJK SC"
skinparam shadowing false

start

:1. 物理数据目录迁移;
:2. 日志初始化;
:3. 单实例检测;
:4. 窗口初始化;
:5. SharedPreferences 初始化;
partition "迁移执行点" {
  :6. 构造 Repository;
  :7. 构造 FileLock;
  :8. 构造 Runner;
  :9. try { runner.run() }
  if (成功?) then (是)
    :日志：完成;
  else (否)
    :兜底 UI：清理所有数据;
    :exit(1);
    stop
  endif
}
:10. ApiClient 初始化;
:11. CacheService 初始化;
:12. 显示窗口;
:13. runApp;

stop
@enduml
```

**关键**：迁移要放在 SharedPreferences 初始化之后（让 Repository 可用），ApiClient / CacheService 初始化之前（让迁移可以修改它们即将读取的数据）。

## 依赖

`pubspec.yaml`：

```yaml
dependencies:
  app_data_migrations: ^0.1.0
  shared_preferences: ^2.3.4
  path: ^1.9.1
```

## 文件结构

```
lib/
├── main.dart                                       # 改造
└── core/migrations/
    ├── migrations.dart                             # 注册表
    ├── shared_prefs_migration_state_repository.dart
    ├── file_migration_lock.dart
    └── scripts/
        └── v001_xxx.dart                           # V 脚本
```

## Step 1：实现 Repository

`lib/core/migrations/shared_prefs_migration_state_repository.dart`：

```dart
import 'package:app_data_migrations/app_data_migrations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SharedPrefsMigrationStateRepository
    implements MigrationStateRepository {
  SharedPrefsMigrationStateRepository(this.prefs);

  final SharedPreferences prefs;

  static const _key = 'app.migration.applied';

  @override
  Future<List<String>> loadApplied() async {
    return prefs.getStringList(_key) ?? const [];
  }

  @override
  Future<void> markApplied(String id) async {
    final current = prefs.getStringList(_key) ?? const [];
    if (current.contains(id)) return;
    await prefs.setStringList(_key, [...current, id]);
  }
}
```

## Step 2：实现 FileLock

`lib/core/migrations/file_migration_lock.dart`：

```dart
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';

class FileMigrationLock implements MigrationLock {
  FileMigrationLock(this.lockFile, {this.timeout = const Duration(minutes: 5)});

  final File lockFile;
  final Duration timeout;

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    if (!await lockFile.exists()) {
      await lockFile.parent.create(recursive: true);
      await lockFile.create(recursive: true);
    }
    final raf = await lockFile.open(mode: FileMode.write);
    try {
      await raf.lock(FileLock.blockingExclusive).timeout(timeout);
      return await action();
    } finally {
      try {
        await raf.unlock();
      } catch (_) {}
      await raf.close();
    }
  }
}
```

## Step 3：注册表

`lib/core/migrations/migrations.dart`：

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

/// 业务手动维护的迁移注册表。
///
/// 新增 V 脚本步骤：
/// 1. 在 scripts/ 目录创建 v00X_xxx.dart
/// 2. 在下方列表末尾追加一行
const List<Migration> appMigrations = [
  // 初始版本暂无迁移，保持空列表
];
```

## Step 4：改造 main.dart

```dart
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_data_migrations/app_data_migrations.dart';

// ... 其他 import

import 'core/migrations/migrations.dart';
import 'core/migrations/shared_prefs_migration_state_repository.dart';
import 'core/migrations/file_migration_lock.dart';
import 'core/storage/app_data_directory_migration.dart';

void main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. 物理目录迁移
  await AppDataDirectoryMigration.migrateForCurrentUser();

  // 2. 日志
  await AppLogger.init();

  // 3. 单实例
  final isFirstInstance = await SingleInstance.ensure(arguments);
  if (!isFirstInstance) {
    exit(0);
  }

  // 4. 窗口
  await WindowService.init();

  // 5. SharedPreferences
  await PreferencesService.init();
  final prefs = await SharedPreferences.getInstance();

  // === 迁移执行点 ===
  await _runMigrations(prefs);
  // === 迁移结束 ===

  // 6. ApiClient / CacheService / runApp
  // ...
}

Future<void> _runMigrations(SharedPreferences prefs) async {
  final dataDirPath = AppDataDirectoryMigration.resolveCurrentDataDirectoryPath();
  final lockFile = File('$dataDirPath/.migration.lock');
  final lock = FileMigrationLock(lockFile);
  final repo = SharedPrefsMigrationStateRepository(prefs);

  final runner = MigrationRunner(
    repository: repo,
    migrations: appMigrations,
    lock: lock,
  );

  try {
    final result = await runner.run();
    AppLogger.info(
      '迁移完成: 应用 ${result.applied.length} / 跳过 ${result.skipped.length}',
    );
  } on MigrationFailedException catch (e) {
    AppLogger.error('迁移失败: ${e.failedMigrationId}', e.cause, e.stackTrace);
    // 这里业务层 UI 兜底，由于 Flutter 还未 runApp，
    // 实际项目需要在 runApp 后再触发迁移，或先跑一个错误页面
    exit(1);
  }
}
```

> **注意**：如果在 runApp 之前抛出异常无法显示 UI，可以把迁移推迟到 runApp 之后第一个画面里执行。但本项目选择"启动失败 → 退出"的简单策略。

## Step 5：新增 V 脚本流程

1. 创建 `lib/core/migrations/scripts/v00X_xxx.dart`：

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

class V00XRenameSomething implements Migration {
  const V00XRenameSomething();

  @override
  String get id => 'v00X';
  @override
  String get description => '一句话描述';

  @override
  Future<void> up() async {
    // 迁移逻辑
  }
}
```

2. 在 `migrations.dart` 末尾追加：

```dart
const List<Migration> appMigrations = [
  V00XRenameSomething(),
];
```

3. commit。
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/08-集成到 Flutter 项目.md
git commit -m "docs: 添加 doc/08-集成到 Flutter 项目.md"
```

---

### Task 17: 写 doc/09-API 参考.md

**Files:**
- Create: `app_data_migrations/doc/09-API 参考.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/09-API 参考.md`：

````markdown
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
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add "doc/09-API 参考.md"
git commit -m "docs: 添加 doc/09-API 参考.md"
```

---

### Task 18: 写 doc/10-常见问题.md

**Files:**
- Create: `app_data_migrations/doc/10-常见问题.md`

- [ ] **Step 1: 写文档**

文件 `app_data_migrations/doc/10-常见问题.md`：

````markdown
# 常见问题

## Q1：能否撤销某个迁移？

不能。框架只支持升级方向，没有 down() / undo。如果需要"取消"某个已应用的迁移，正确做法是新增一个反向操作的 V{id+1} 脚本，而不是删除旧脚本。

## Q2：能否跳号？比如 v001 → v005，中间没有 v002/v003/v004？

可以。框架按注册顺序执行所有未应用的迁移，不要求 id 连续。但 id 一旦发布就不得复用，所以跳号后那些号段就永久废弃。

## Q3：能否改 id？

不能。id 一旦发布并写入用户的 applied 列表，修改会导致：
- 旧 id 还在 applied 里，没人会执行
- 新 id 没在 applied 里，所有用户都会"再执行一次"

直接造成数据状态错乱。

## Q4：能否删除已发布的 V 脚本？

不能删除实现类，但可以从注册表移除（不再执行）。已应用过的用户 applied 列表里残留 id 不会有问题（不在注册表里就被忽略）。

实际项目中建议：保留所有 V 脚本的实现类，注册表里只放仍需要的。

## Q5：多窗口怎么办？

业务层注入 `MigrationLock`（典型：文件锁），第二个进程会阻塞等锁直到第一个完成。详见 [跨进程锁实现指南](05-跨进程锁实现指南.md)。

## Q6：跨大版本升级怎么办？

无需特殊处理。框架按注册顺序执行所有未应用的 V 脚本，自动补齐所有中间版本。

例如：用户从 v1.0 升到 v3.0，本地 applied=`[v001]`，注册表=`[V001, V002, ..., V010]`，框架会执行 v002 ~ v010 共 9 个迁移。

## Q7：迁移失败后能否重试？

可以。下次启动调用 `run()` 会从失败点继续。已 markApplied 的不会回滚。

如果连续多次重试都失败，说明 V 脚本本身有 bug，最稳妥是清理所有数据从零开始。

## Q8：能否并发执行多个 Runner 实例？

不推荐。同一进程内框架有 `_Mutex` 保护，能串行化。跨进程必须用 `MigrationLock`。

## Q9：能否在 V 脚本里调用外部 API 或网络？

可以但不推荐。V 脚本应该聚焦于本地数据修补，不应该有副作用或外部依赖。如果确实需要，做好幂等性和超时。

## Q10：迁移执行太慢怎么办？

V 脚本是普通 Dart 代码，可以自由优化。常见做法：
- 用 `Stopwatch` 测量各脚本耗时
- 把耗时的同步操作（如大文件解析）拆到 isolate
- 把不必要的迁移合并或拆分

`MigrationRecord.elapsed` 字段会记录每个脚本的执行时间，方便定位瓶颈。

## Q11：状态仓库的 key 名怎么取？

建议带应用前缀避免冲突：`<app-id>.migration.applied`。例如 `com.dongpl.linglong-store.v2.migration.applied`。

## Q12：能否只用进程内锁，不注入文件锁？

可以。`MigrationLock?` 是可选的，传 null 时框架只用 `_Mutex`，单进程场景下足够。但桌面应用多窗口场景不安全。

## Q13：如何在 CI 里跑迁移？

V 脚本是普通 Dart 代码，CI 里跑 `dart test` 即可。集成测试可参考 [测试迁移脚本](07-测试迁移脚本.md)。

## Q14：框架支持 Web 吗？

支持运行，但 `MigrationLock` 需要业务层自行实现（Web 没有文件系统）。一般 Web 应用不需要迁移框架，因为状态都在服务端。
````

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add doc/10-常见问题.md
git commit -m "docs: 添加 doc/10-常见问题.md"
```

---

## Phase 4: 示例

### Task 19: 写 CHANGELOG.md

**Files:**
- Create: `app_data_migrations/CHANGELOG.md`

- [ ] **Step 1: 写 CHANGELOG**

文件 `app_data_migrations/CHANGELOG.md`：

```markdown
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
- 进程内 `_Mutex`：基于 `Completer` 实现的私有锁

### 文档

- 完整中文文档（10 篇）
- 4 个独立示例（minimal / shared_preferences / hive / file）
```

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/app_data_migrations
git add CHANGELOG.md
git commit -m "docs: 添加 CHANGELOG.md 记录 v0.1.0"
```

---

### Task 20: 写 minimal_example

**Files:**
- Create: `app_data_migrations/example/minimal_example/pubspec.yaml`
- Create: `app_data_migrations/example/minimal_example/README.md`
- Create: `app_data_migrations/example/minimal_example/bin/main.dart`

- [ ] **Step 1: 写 pubspec**

文件 `app_data_migrations/example/minimal_example/pubspec.yaml`：

```yaml
name: minimal_example
description: app_data_migrations 最小可运行示例（内存仓库 + 空锁）。
publish_to: none

environment:
  sdk: '>=3.0.0 <4.0.0'

dependencies:
  app_data_migrations:
    path: ../../

dev_dependencies:
  lints: ^4.0.0
```

- [ ] **Step 2: 写 README**

文件 `app_data_migrations/example/minimal_example/README.md`：

```markdown
# minimal_example

最小可运行示例：使用内存仓库（`InMemoryStateRepository`）+ 空锁（`NoOpMigrationLock`）。

## 运行

```bash
cd example/minimal_example
dart pub get
dart run bin/main.dart
```

预期输出两次 run() 的结果：第一次应用所有迁移，第二次全部跳过。
```

- [ ] **Step 3: 写 main.dart**

文件 `app_data_migrations/example/minimal_example/bin/main.dart`：

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

// 框架自带测试 helpers 在 test/helpers/ 下，但作为示例我们要自己实现简单版。
class InMemoryStateRepository implements MigrationStateRepository {
  final Set<String> _applied = {};
  @override
  Future<List<String>> loadApplied() async => _applied.toList();
  @override
  Future<void> markApplied(String id) async => _applied.add(id);
}

class NoOpMigrationLock implements MigrationLock {
  @override
  Future<T> synchronized<T>(Future<T> Function() action) => action();
}

class V001PrintSomething implements Migration {
  @override
  String get id => 'v001';
  @override
  String get description => '示例 v001';
  @override
  Future<void> up() async {
    print('[v001] 执行迁移：打印欢迎信息');
  }
}

class V002PrintAnother implements Migration {
  @override
  String get id => 'v002';
  @override
  String get description => '示例 v002';
  @override
  Future<void> up() async {
    print('[v002] 执行迁移：再打印一行');
  }
}

Future<void> main() async {
  final repo = InMemoryStateRepository();
  final runner = MigrationRunner(
    repository: repo,
    migrations: const [V001PrintSomething(), V002PrintAnother()],
    lock: NoOpMigrationLock(),
  );

  print('=== 第一次 run() ===');
  final r1 = await runner.run();
  print('应用 ${r1.applied.length} / 跳过 ${r1.skipped.length} / 耗时 ${r1.elapsed}');

  print('\n=== 第二次 run() ===');
  final r2 = await runner.run();
  print('应用 ${r2.applied.length} / 跳过 ${r2.skipped.length} / 耗时 ${r2.elapsed}');
}
```

- [ ] **Step 4: 本地验证**

Run: `cd /home/han/code/app_data_migrations/example/minimal_example && dart pub get && dart run bin/main.dart`
Expected: 看到两次 run() 输出，第一次应用 2 个，第二次跳过 2 个。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/app_data_migrations
git add example/minimal_example/
git commit -m "example: 添加 minimal_example"
```

---

### Task 21: 写 shared_preferences_example

**Files:**
- Create: `app_data_migrations/example/shared_preferences_example/pubspec.yaml`
- Create: `app_data_migrations/example/shared_preferences_example/README.md`
- Create: `app_data_migrations/example/shared_preferences_example/bin/main.dart`

- [ ] **Step 1: 写 pubspec**

文件 `app_data_migrations/example/shared_preferences_example/pubspec.yaml`：

```yaml
name: shared_preferences_example
description: app_data_migrations SharedPreferences 完整示例（含文件锁）。
publish_to: none

environment:
  sdk: '>=3.0.0 <4.0.0'

dependencies:
  app_data_migrations:
    path: ../../
  shared_preferences: ^2.3.4

dev_dependencies:
  lints: ^4.0.0
```

- [ ] **Step 2: 写 README**

文件 `app_data_migrations/example/shared_preferences_example/README.md`：

```markdown
# shared_preferences_example

完整生产场景示例：SharedPreferences 状态仓库 + 文件锁 + 真实 V 脚本（重命名 key）。

## 运行

```bash
cd example/shared_preferences_example
dart pub get
dart run bin/main.dart
```

第一次运行会执行 V001（重命名 theme_mode → app.theme.mode）。
第二次运行会跳过 V001。
```

- [ ] **Step 3: 写 main.dart**

文件 `app_data_migrations/example/shared_preferences_example/bin/main.dart`：

```dart
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SharedPrefsRepo implements MigrationStateRepository {
  SharedPrefsRepo(this.prefs);
  final SharedPreferences prefs;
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
  final SharedPreferences prefs;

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
  final prefs = await SharedPreferences.getInstance();
  // 模拟旧版本数据
  if (prefs.getString('theme_mode') == null && prefs.getString('app.theme.mode') == null) {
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
}
```

- [ ] **Step 4: 本地验证**

Run: `cd /home/han/code/app_data_migrations/example/shared_preferences_example && dart pub get && dart run bin/main.dart`
Expected: 第一次运行执行 V001，第二次运行跳过 V001。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/app_data_migrations
git add example/shared_preferences_example/
git commit -m "example: 添加 shared_preferences_example"
```

---

### Task 22: 写 hive_example

**Files:**
- Create: `app_data_migrations/example/hive_example/pubspec.yaml`
- Create: `app_data_migrations/example/hive_example/README.md`
- Create: `app_data_migrations/example/hive_example/bin/main.dart`

- [ ] **Step 1: 写 pubspec**

文件 `app_data_migrations/example/hive_example/pubspec.yaml`：

```yaml
name: hive_example
description: app_data_migrations Hive 状态仓库示例。
publish_to: none

environment:
  sdk: '>=3.0.0 <4.0.0'

dependencies:
  app_data_migrations:
    path: ../../
  hive: ^2.2.3
  path: ^1.9.1

dev_dependencies:
  lints: ^4.0.0
```

- [ ] **Step 2: 写 README**

文件 `app_data_migrations/example/hive_example/README.md`：

```markdown
# hive_example

Hive 状态仓库 + 文件锁 + 重建 box 的 V 脚本示例。

## 运行

```bash
cd example/hive_example
dart pub get
dart run bin/main.dart
```
```

- [ ] **Step 3: 写 main.dart**

文件 `app_data_migrations/example/hive_example/bin/main.dart`：

```dart
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;

class HiveRepo implements MigrationStateRepository {
  HiveRepo(this.box);
  final Box<String> box;
  static const _key = 'applied_ids';

  @override
  Future<List<String>> loadApplied() async {
    final raw = box.get(_key, defaultValue: '')!;
    if (raw.isEmpty) return const [];
    return raw.split('\n');
  }

  @override
  Future<void> markApplied(String id) async {
    final cur = await loadApplied();
    if (cur.contains(id)) return;
    await box.put(_key, [...cur, id].join('\n'));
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

class V001ClearAppCache implements Migration {
  @override
  String get id => 'v001';
  @override
  String get description => '清空 app_cache box';

  @override
  Future<void> up() async {
    if (!await Hive.boxExists('app_cache')) {
      print('[v001] app_cache box 不存在，跳过');
      return;
    }
    final box = await Hive.openBox('app_cache');
    await box.clear();
    await box.close();
    print('[v001] 已清空 app_cache box');
  }
}

Future<void> main() async {
  final tempDir = await Directory.systemTemp.createTemp('hive_example_');
  Hive.init(tempDir.path);

  final stateBox = await Hive.openBox<String>('migration_state');
  // 模拟旧数据
  final cacheBox = await Hive.openBox('app_cache');
  await cacheBox.put('foo', 'bar');
  await cacheBox.close();

  final lockFile = File(p.join(tempDir.path, '.migration.lock'));
  final runner = MigrationRunner(
    repository: HiveRepo(stateBox),
    migrations: const [V001ClearAppCache()],
    lock: FileLockImpl(lockFile),
  );

  final result = await runner.run();
  print('应用 ${result.applied.length} / 跳过 ${result.skipped.length}');

  await stateBox.close();
  await tempDir.delete(recursive: true);
}
```

- [ ] **Step 4: 本地验证**

Run: `cd /home/han/code/app_data_migrations/example/hive_example && dart pub get && dart run bin/main.dart`
Expected: 输出应用 1 个 V001，并清空 box。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/app_data_migrations
git add example/hive_example/
git commit -m "example: 添加 hive_example"
```

---

### Task 23: 写 file_example

**Files:**
- Create: `app_data_migrations/example/file_example/pubspec.yaml`
- Create: `app_data_migrations/example/file_example/README.md`
- Create: `app_data_migrations/example/file_example/bin/main.dart`

- [ ] **Step 1: 写 pubspec**

文件 `app_data_migrations/example/file_example/pubspec.yaml`：

```yaml
name: file_example
description: app_data_migrations 文件状态仓库示例（CLI 友好）。
publish_to: none

environment:
  sdk: '>=3.0.0 <4.0.0'

dependencies:
  app_data_migrations:
    path: ../../

dev_dependencies:
  lints: ^4.0.0
```

- [ ] **Step 2: 写 README**

文件 `app_data_migrations/example/file_example/README.md`：

```markdown
# file_example

JSON 文件状态仓库 + 文件锁，适合纯 Dart CLI / Server 场景。

## 运行

```bash
cd example/file_example
dart pub get
dart run bin/main.dart
```
```

- [ ] **Step 3: 写 main.dart**

文件 `app_data_migrations/example/file_example/bin/main.dart`：

```dart
import 'dart:convert';
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';

class FileRepo implements MigrationStateRepository {
  FileRepo(this.file);
  final File file;

  Future<Map<String, dynamic>> _read() async {
    if (!await file.exists()) return const {};
    final raw = await file.readAsString();
    if (raw.isEmpty) return const {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<List<String>> loadApplied() async {
    final data = await _read();
    final list = data['applied'] as List<dynamic>?;
    if (list == null) return const [];
    return list.cast<String>();
  }

  @override
  Future<void> markApplied(String id) async {
    final data = await _read();
    final list = (data['applied'] as List<dynamic>?)?.cast<String>() ?? const [];
    if (list.contains(id)) return;
    data['applied'] = [...list, id];
    await file.writeAsString(jsonEncode(data));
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

class V001TouchMarker implements Migration {
  V001TouchMarker(this.marker);
  final File marker;

  @override
  String get id => 'v001';
  @override
  String get description => '创建迁移完成标记文件';

  @override
  Future<void> up() async {
    await marker.writeAsString('done\n');
    print('[v001] 已创建标记文件 ${marker.path}');
  }
}

Future<void> main() async {
  final tempDir = await Directory.systemTemp.createTemp('file_example_');
  final stateFile = File('${tempDir.path}/state.json');
  final lockFile = File('${tempDir.path}/.lock');
  final markerFile = File('${tempDir.path}/migrated.marker');

  final runner = MigrationRunner(
    repository: FileRepo(stateFile),
    migrations: [V001TouchMarker(markerFile)],
    lock: FileLockImpl(lockFile),
  );

  final result = await runner.run();
  print('应用 ${result.applied.length} / 跳过 ${result.skipped.length}');

  print('state.json 内容: ${await stateFile.readAsString()}');
  print('marker 存在: ${await markerFile.exists()}');

  await tempDir.delete(recursive: true);
}
```

- [ ] **Step 4: 本地验证**

Run: `cd /home/han/code/app_data_migrations/example/file_example && dart pub get && dart run bin/main.dart`
Expected: 输出应用 1 个 V001，state.json 写入 `{"applied":["v001"]}`，marker 文件存在。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/app_data_migrations
git add example/file_example/
git commit -m "example: 添加 file_example"
```

---

## Phase 5: 发布准备

### Task 24: 全量验证 + dart pub publish --dry-run

- [ ] **Step 1: 全量 analyze**

Run: `cd /home/han/code/app_data_migrations && dart analyze`
Expected: `No issues found!`

- [ ] **Step 2: 全量 test + 覆盖率**

Run: `cd /home/han/code/app_data_migrations && dart test --coverage=coverage && dart run coverage:format_coverage -i coverage -l`
Expected: 所有测试通过，行覆盖率 ≥ 90%。

- [ ] **Step 3: dry-run 发布验证**

Run: `cd /home/han/code/app_data_migrations && dart pub publish --dry-run`
Expected: 输出 `Package has 0 warnings.` 与上传文件清单。如有 warning 按提示修复。

- [ ] **Step 4: 提交覆盖率与最终修正（如有）**

如果有修复：
```bash
cd /home/han/code/app_data_migrations
git add -A
git commit -m "chore: 发布前修复 dry-run 发现的问题"
```

如果没有修复，跳过此步。

---

### Task 25: 打 v0.1.0 tag 并推送

- [ ] **Step 1: 创建 tag**

```bash
cd /home/han/code/app_data_migrations
git tag -a v0.1.0 -m "v0.1.0 首次发布"
git push origin v0.1.0
```

- [ ] **Step 2: 通知用户手动发布到 pub.dev**

提示用户：

> 仓库已打 tag v0.1.0 并推送到 GitHub。
> 请在终端执行 `cd /home/han/code/app_data_migrations && dart pub publish`。
> 流程会要求 Google OAuth 授权（浏览器打开），授权后自动上传。
> 上传成功后可在 https://pub.dev/packages/app_data_migrations 查看。
>
> verified publisher 需要你在 pub.dev 后台手动创建 publisher（域名验证），可后续配置。

**等待用户确认 pub.dev 发布完成。**

---

## Phase 6: flutter-linglong-store 集成

### Task 26: 添加 path 依赖

**Files:**
- Modify: `flutter-linglong-store/pubspec.yaml`

- [ ] **Step 1: 编辑 pubspec.yaml**

在 `flutter-linglong-store/pubspec.yaml` 的 `dependencies:` 下追加：

```yaml
  # 数据迁移框架（开发期 path，发版后切 pub.dev）
  app_data_migrations:
    path: ../app_data_migrations
```

- [ ] **Step 2: pub get**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter pub get`
Expected: `Running "flutter pub get"...` + 无报错。

- [ ] **Step 3: 提交**

```bash
cd /home/han/code/linglong-store/flutter-linglong-store
git add pubspec.yaml pubspec.lock
git commit -m "feat: 添加 app_data_migrations path 依赖"
```

---

### Task 27: 业务层 SharedPrefsMigrationStateRepository（TDD）

**Files:**
- Create: `flutter-linglong-store/lib/core/migrations/shared_prefs_migration_state_repository.dart`
- Create: `flutter-linglong-store/test/unit/core/migrations/shared_prefs_migration_state_repository_test.dart`

- [ ] **Step 1: 创建目录与先写测试**

```bash
mkdir -p flutter-linglong-store/lib/core/migrations/scripts
mkdir -p flutter-linglong-store/test/unit/core/migrations
```

文件 `flutter-linglong-store/test/unit/core/migrations/shared_prefs_migration_state_repository_test.dart`：

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_data_migrations/app_data_migrations.dart';

import 'package:linglong_store/core/migrations/shared_prefs_migration_state_repository.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
  });

  test('初始无 applied', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SharedPrefsMigrationStateRepository(prefs);
    expect(await repo.loadApplied(), isEmpty);
  });

  test('markApplied 后能读到', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SharedPrefsMigrationStateRepository(prefs);
    await repo.markApplied('v001');
    await repo.markApplied('v002');
    final applied = await repo.loadApplied();
    expect(applied, containsAll(['v001', 'v002']));
    expect(applied.length, 2);
  });

  test('markApplied 幂等', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SharedPrefsMigrationStateRepository(prefs);
    await repo.markApplied('v001');
    await repo.markApplied('v001');
    expect((await repo.loadApplied()).length, 1);
  });

  test('实现接口 MigrationStateRepository', () {
    final prefs = SharedPreferences.getInstance();
    expect(prefs, completes);
    prefs.then((p) {
      expect(SharedPrefsMigrationStateRepository(p), isA<MigrationStateRepository>());
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter test test/unit/core/migrations/shared_prefs_migration_state_repository_test.dart`
Expected: FAIL，找不到 `linglong_store/core/migrations/shared_prefs_migration_state_repository.dart`。

- [ ] **Step 3: 写实现**

文件 `flutter-linglong-store/lib/core/migrations/shared_prefs_migration_state_repository.dart`：

```dart
import 'package:app_data_migrations/app_data_migrations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 基于 [SharedPreferences] 实现的迁移状态仓库。
///
/// 持久化 key：`linglong-store.migration.applied`，
/// 值为 List<String>，记录所有已应用的迁移 id。
class SharedPrefsMigrationStateRepository
    implements MigrationStateRepository {
  SharedPrefsMigrationStateRepository(this._prefs);

  final SharedPreferences _prefs;

  /// 持久化 key，带应用前缀避免与其他配置冲突。
  static const _key = 'linglong-store.migration.applied';

  @override
  Future<List<String>> loadApplied() async {
    return _prefs.getStringList(_key) ?? const <String>[];
  }

  @override
  Future<void> markApplied(String id) async {
    final current = _prefs.getStringList(_key) ?? const <String>[];
    if (current.contains(id)) return;
    await _prefs.setStringList(_key, <String>[...current, id]);
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter test test/unit/core/migrations/shared_prefs_migration_state_repository_test.dart`
Expected: 4 个测试全部通过。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/linglong-store/flutter-linglong-store
git add lib/core/migrations/shared_prefs_migration_state_repository.dart \
        test/unit/core/migrations/shared_prefs_migration_state_repository_test.dart
git commit -m "feat: 添加基于 SharedPreferences 的迁移状态仓库"
```

---

### Task 28: 业务层 FileMigrationLock（TDD）

**Files:**
- Create: `flutter-linglong-store/lib/core/migrations/file_migration_lock.dart`
- Create: `flutter-linglong-store/test/unit/core/migrations/file_migration_lock_test.dart`

- [ ] **Step 1: 写测试**

文件 `flutter-linglong-store/test/unit/core/migrations/file_migration_lock_test.dart`：

```dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'package:linglong_store/core/migrations/file_migration_lock.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('file_migration_lock_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('首次进入会创建锁文件并执行 action', () async {
    final lockFile = File(p.join(tempDir.path, '.lock'));
    final lock = FileMigrationLock(lockFile);

    var executed = false;
    final result = await lock.synchronized(() async {
      executed = true;
      return 42;
    });

    expect(executed, isTrue);
    expect(result, 42);
    expect(await lockFile.exists(), isTrue);
  });

  test('action 抛异常时锁被正确释放', () async {
    final lockFile = File(p.join(tempDir.path, '.lock'));
    final lock = FileMigrationLock(lockFile);

    await expectLater(
      lock.synchronized(() async {
        throw StateError('boom');
      }),
      throwsA(isA<StateError>()),
    );

    // 锁应已释放，可再次进入
    var executed = false;
    await lock.synchronized(() async {
      executed = true;
    });
    expect(executed, isTrue);
  });

  test('返回值正确传递', () async {
    final lockFile = File(p.join(tempDir.path, '.lock'));
    final lock = FileMigrationLock(lockFile);
    final result = await lock.synchronized(() async => 'hello');
    expect(result, 'hello');
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter test test/unit/core/migrations/file_migration_lock_test.dart`
Expected: FAIL，找不到 `linglong_store/core/migrations/file_migration_lock.dart`。

- [ ] **Step 3: 写实现**

文件 `flutter-linglong-store/lib/core/migrations/file_migration_lock.dart`：

```dart
import 'dart:io';

import 'package:app_data_migrations/app_data_migrations.dart';

/// 基于 [File.lock] 的跨进程并发锁实现。
///
/// 在多窗口（多进程）同时启动场景下，保证同一时间只有一个进程能执行迁移。
/// 内部使用 `dart:io` 的 `RandomAccessFile.lock(FileLock.blockingExclusive)`，
/// 等价于 POSIX flock 排他锁。
///
/// 默认超时 5 分钟。超时会抛 [Timeout]。
class FileMigrationLock implements MigrationLock {
  FileMigrationLock(
    this.lockFile, {
    this.timeout = const Duration(minutes: 5),
  });

  /// 锁文件路径。建议放在应用数据目录下，
  /// 例如 `~/.local/share/com.dongpl.linglong-store.v2/.migration.lock`。
  final File lockFile;

  /// 等锁超时时间。
  final Duration timeout;

  @override
  Future<T> synchronized<T>(Future<T> Function() action) async {
    // 确保锁文件存在
    if (!await lockFile.exists()) {
      await lockFile.parent.create(recursive: true);
      await lockFile.create(recursive: true);
    }

    final raf = await lockFile.open(mode: FileMode.write);
    try {
      // 阻塞等待独占锁
      await raf.lock(FileLock.blockingExclusive).timeout(timeout);
      return await action();
    } finally {
      // 进程退出时 OS 自动释放锁，unlock 失败可忽略
      try {
        await raf.unlock();
      } catch (_) {
        // 忽略
      }
      await raf.close();
    }
  }
}
```

- [ ] **Step 4: 跑测试确认通过**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter test test/unit/core/migrations/file_migration_lock_test.dart`
Expected: 3 个测试全部通过。

- [ ] **Step 5: 提交**

```bash
cd /home/han/code/linglong-store/flutter-linglong-store
git add lib/core/migrations/file_migration_lock.dart \
        test/unit/core/migrations/file_migration_lock_test.dart
git commit -m "feat: 添加基于文件锁的跨进程并发锁实现"
```

---

### Task 29: 业务层注册表（空）

**Files:**
- Create: `flutter-linglong-store/lib/core/migrations/migrations.dart`

- [ ] **Step 1: 写注册表（初始空）**

文件 `flutter-linglong-store/lib/core/migrations/migrations.dart`：

```dart
import 'package:app_data_migrations/app_data_migrations.dart';

/// 玲珑应用商店的迁移注册表。
///
/// **新增 V 脚本流程**：
/// 1. 在 `scripts/` 目录创建 `v00X_xxx.dart`
/// 2. 在下方列表末尾追加一行
/// 3. commit
///
/// **铁律**：
/// - id 一旦发布永不复用、永不修改、永不删除
/// - V 脚本要保证幂等
const List<Migration> appMigrations = <Migration>[
  // 首版暂无迁移，保持空列表
];
```

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/linglong-store/flutter-linglong-store
git add lib/core/migrations/migrations.dart
git commit -m "feat: 添加业务侧迁移注册表（初始空）"
```

---

### Task 30: 改造 main.dart 接入迁移

**Files:**
- Modify: `flutter-linglong-store/lib/main.dart`

- [ ] **Step 1: 在 main.dart 中添加迁移逻辑**

参考现有 `lib/main.dart`，在 `PreferencesService.init()` 之后、`ApiClient.init` 之前插入迁移调用：

```dart
// 在文件顶部 import 区域追加
import 'dart:io';
import 'package:app_data_migrations/app_data_migrations.dart';
import 'core/migrations/migrations.dart';
import 'core/migrations/shared_prefs_migration_state_repository.dart';
import 'core/migrations/file_migration_lock.dart';
```

在 `await PreferencesService.init();` 与 `final sharedPreferences = await SharedPreferences.getInstance();` 之后插入：

```dart
  // === 数据迁移执行点 ===
  // 放在 SharedPreferences 就绪后、ApiClient/CacheService 初始化前。
  await _runMigrations(sharedPreferences);
```

在文件末尾追加迁移函数：

```dart
/// 执行数据迁移。
///
/// 在 SharedPreferences 初始化后调用，确保 Repository 可用。
/// 失败时打印日志并退出，业务层兜底 UI 由后续启动失败的统一流程处理。
Future<void> _runMigrations(SharedPreferences prefs) async {
  // 锁文件位于应用数据目录下，与其他状态文件同居
  final dataDir = AppDataDirectoryMigration.resolveCurrentDataDirectoryPath();
  if (dataDir == null) {
    AppLogger.warning(
      '无法解析应用数据目录，跳过数据迁移。这可能导致旧数据无法被迁移到新版本。',
    );
    return;
  }

  final lockFile = File('$dataDir/.migration.lock');
  final lock = FileMigrationLock(lockFile);
  final repo = SharedPrefsMigrationStateRepository(prefs);

  final runner = MigrationRunner(
    repository: repo,
    migrations: appMigrations,
    lock: lock,
  );

  try {
    final result = await runner.run();
    AppLogger.info(
      '迁移完成: 应用 ${result.applied.length} 个 / 跳过 ${result.skipped.length} 个',
    );
    for (final record in result.applied) {
      AppLogger.info('  - ${record.id} (${record.elapsed}): ${record.description}');
    }
  } on MigrationFailedException catch (e, st) {
    AppLogger.error(
      '迁移失败: ${e.failedMigrationId}',
      e.cause,
      st,
    );
    // 启动阶段无 UI 上下文，记录详细日志后退出。
    // 用户重启后看到「迁移失败」相关日志可手动清理数据。
    exit(1);
  } on MigrationIdConflictException catch (e, st) {
    AppLogger.error(
      '迁移注册表 id 冲突: ${e.conflictingId}',
      e,
      st,
    );
    exit(1);
  }
}
```

- [ ] **Step 2: flutter analyze 验证**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter analyze lib/main.dart lib/core/migrations/`
Expected: `No issues found!`

- [ ] **Step 3: 跑应用验证启动**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter run -d linux`
Expected: 应用正常启动，日志里能看到 `迁移完成: 应用 0 个 / 跳过 0 个`。

- [ ] **Step 4: 提交**

```bash
cd /home/han/code/linglong-store/flutter-linglong-store
git add lib/main.dart
git commit -m "feat: 在 main.dart 启动流程接入数据迁移"
```

---

### Task 31: 业务层集成测试

**Files:**
- Create: `flutter-linglong-store/test/unit/core/migrations/migration_runner_integration_test.dart`

- [ ] **Step 1: 写集成测试**

文件 `flutter-linglong-store/test/unit/core/migrations/migration_runner_integration_test.dart`：

```dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_data_migrations/app_data_migrations.dart';
import 'package:path/path.dart' as p;

import 'package:linglong_store/core/migrations/shared_prefs_migration_state_repository.dart';
import 'package:linglong_store/core/migrations/file_migration_lock.dart';

/// 假迁移脚本，用于集成测试。
class _FakeMigration implements Migration {
  _FakeMigration(this.id, {this.behavior});

  @override
  final String id;

  @override
  String get description => 'fake-$id';

  final Future<void> Function()? behavior;
  bool invoked = false;

  @override
  Future<void> up() async {
    invoked = true;
    if (behavior != null) await behavior!();
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('integration_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('Runner + 业务层 Repository + 业务层 Lock 端到端跑通', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SharedPrefsMigrationStateRepository(prefs);
    final lock = FileMigrationLock(File(p.join(tempDir.path, '.lock')));

    final migrations = [_FakeMigration('v001'), _FakeMigration('v002')];
    final runner = MigrationRunner(
      repository: repo,
      migrations: migrations,
      lock: lock,
    );

    final result = await runner.run();

    expect(result.applied.map((r) => r.id), ['v001', 'v002']);
    expect(migrations.every((m) => m.invoked), isTrue);
    expect((await repo.loadApplied()), containsAll(['v001', 'v002']));
  });

  test('注册表为空时正确返回空结果', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SharedPrefsMigrationStateRepository(prefs);
    final lock = FileMigrationLock(File(p.join(tempDir.path, '.lock')));

    final runner = MigrationRunner(
      repository: repo,
      migrations: const [],
      lock: lock,
    );

    final result = await runner.run();
    expect(result.applied, isEmpty);
    expect(result.skipped, isEmpty);
  });

  test('单点失败抛 MigrationFailedException 并停止后续', () async {
    final prefs = await SharedPreferences.getInstance();
    final repo = SharedPrefsMigrationStateRepository(prefs);
    final lock = FileMigrationLock(File(p.join(tempDir.path, '.lock')));

    final migrations = [
      _FakeMigration('v001'),
      _FakeMigration(
        'v002',
        behavior: () async {
          throw StateError('boom');
        },
      ),
      _FakeMigration('v003'),
    ];
    final runner = MigrationRunner(
      repository: repo,
      migrations: migrations,
      lock: lock,
    );

    await expectLater(
      runner.run(),
      throwsA(
        isA<MigrationFailedException>()
            .having((e) => e.failedMigrationId, 'failedMigrationId', 'v002'),
      ),
    );

    expect(await repo.loadApplied(), ['v001']);
    expect(migrations[2].invoked, isFalse);
  });
}
```

- [ ] **Step 2: 跑测试确认通过**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter test test/unit/core/migrations/`
Expected: 所有测试全部通过。

- [ ] **Step 3: 提交**

```bash
cd /home/han/code/linglong-store/flutter-linglong-store
git add test/unit/core/migrations/migration_runner_integration_test.dart
git commit -m "test: 添加数据迁移集成测试"
```

---

### Task 32: 更新 CLAUDE.md 变更记录

**Files:**
- Modify: `flutter-linglong-store/CLAUDE.md`

- [ ] **Step 1: 在「变更记录」节追加**

在 `flutter-linglong-store/CLAUDE.md` 文件末尾「## 变更记录」节顶部追加（在最新一条之前）：

```markdown
- 2026-06-14：数据迁移框架 `app_data_migrations` 已接入，启动流程新增"目录迁移 → 日志 → 单实例 → 窗口 → SharedPreferences → **数据迁移** → ApiClient/CacheService/runApp"步骤；迁移代码位于 `lib/core/migrations/`，注册表 `appMigrations` 手动维护，新增 V 脚本必须实现 `app_data_migrations.Migration` 接口且 `id` 永不复用。跨进程并发由 `FileMigrationLock`（基于 `dart:io` 文件锁）保证。框架代码在独立仓库 `HanHan666666/app_data_migrations`，开发期 path 依赖，发版后切换为 pub.dev。
```

- [ ] **Step 2: 提交**

```bash
cd /home/han/code/linglong-store/flutter-linglong-store
git add CLAUDE.md
git commit -m "docs: 记录数据迁移框架接入到 CLAUDE.md 变更记录"
```

---

## Phase 7: 收尾

### Task 33: 全量验证

- [ ] **Step 1: flutter-linglong-store 全量 analyze**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter analyze`
Expected: 0 errors / 0 warnings。

- [ ] **Step 2: flutter-linglong-store 全量 test**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter test`
Expected: 所有测试通过。

- [ ] **Step 3: app_data_migrations 全量 analyze + test**

Run: `cd /home/han/code/app_data_migrations && dart analyze && dart test`
Expected: 全部通过。

- [ ] **Step 4: 手动跑一次 flutter 应用**

Run: `cd /home/han/code/linglong-store/flutter-linglong-store && flutter run -d linux`
Expected: 应用正常启动，日志看到迁移完成信息。

---

## Self-Review 检查清单

- ✅ **Spec coverage**：DESIGN.md 第 1-13 节所有决策点都在 PLAN.md 中有对应 task
- ✅ **Placeholder scan**：无 TBD / TODO / 待补充；每个 step 都有完整代码或具体命令
- ✅ **Type consistency**：`Migration.id`、`MigrationStateRepository.loadApplied`、`MigrationLock.synchronized`、`MigrationRunner.run`、`MigrationResult.applied/skipped/elapsed`、`MigrationFailedException.failedMigrationId/cause` 等签名前后一致
- ✅ **Bite-sized**：每个 task 都能 5-30 分钟内完成，每步都有明确的"运行 X，预期 Y"
- ✅ **TDD**：核心代码（_Mutex、MigrationRunner、业务侧 Repository/Lock）都先写测试再实现
- ✅ **频繁提交**：每个 task 都以 commit 结尾

---

## Execution Handoff

计划已写入 `/home/han/code/app_data_migrations/PLAN.md`。

**两种执行方式**：

1. **Subagent-Driven（推荐）** - 每个 task 派一个 fresh subagent 实施，task 间审查
2. **Inline Execution** - 在当前 session 顺序执行，定期检查点审查

请选择执行方式。
