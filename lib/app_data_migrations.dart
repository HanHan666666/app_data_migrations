/// 轻量级 Dart 应用数据迁移框架。
///
/// 灵感来自 Flyway。详细使用文档见 `doc/` 目录。
///
/// 快速上手：
/// ```dart
/// import 'package:app_data_migrations/app_data_migrations.dart';
///
/// final runner = MigrationRunner(
///   repository: FileMigrationStateRepository(File('/path/state.json')),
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
export 'src/file_migration_state_repository.dart';
