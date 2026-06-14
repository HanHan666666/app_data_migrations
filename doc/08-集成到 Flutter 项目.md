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
