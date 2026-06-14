# app_data_migrations

> 轻量级 Dart 应用数据迁移框架，灵感来自 [Flyway](https://flywaydb.org/)。

为 Flutter / Dart 应用提供版本化的数据迁移能力：每次发版需要做的数据修补（key 重命名、Hive box 重建、文件格式升级等），写成独立的 V 脚本，框架按注册顺序自动执行未应用的脚本。

## 特性

- ✅ 纯 Dart 框架（依赖 `dart:io`，桌面端 / 移动端 / CLI 可用；**不支持 Flutter Web**）
- ✅ 框架内置 `FileMigrationStateRepository`，迁移可在应用启动最早期执行（早于 SharedPreferences / Hive 初始化）
- ✅ 跨进程并发控制（业务层注入文件锁实现）
- ✅ 失败可定位（业务层捕获 `MigrationFailedException` 决定 UI 兜底）
- ✅ 完整可测试（框架自带 `InMemoryStateRepository` / `NoOpMigrationLock`）
- ✅ 跨版本自动补齐（从任意旧版升级，自动执行所有未应用的迁移）

## 重要约束

⚠️ **V 脚本必须幂等**。框架**不检测新装场景**——新装用户也会执行所有 V 脚本。这与 Flyway 默认行为一致。写 V 脚本时必须保证 `up()` 在任何数据状态下都能安全执行（旧数据、已迁移、干净状态）。详见 [迁移脚本编写指南](doc/03-迁移脚本编写指南.md#2-幂等性强制--hard-requirement) 与 [Review Checklist](doc/03-迁移脚本编写指南.md#v-脚本-review-checklist)。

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
import 'dart:io';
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

// 2. 用框架内置 FileRepository（推荐：可在应用启动最早期执行）
final dataDir = Directory('/path/to/app/data'); // 例如 $XDG_DATA_HOME/<app-id>
final repository = FileMigrationStateRepository(
  File('${dataDir.path}/.migration_state.json'),
);

// 3. 准备 Lock（业务侧基于文件锁，可选）
final lock = MyFileLock(File('${dataDir.path}/.migration.lock'));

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
