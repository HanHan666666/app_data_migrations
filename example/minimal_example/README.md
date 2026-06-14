# minimal_example

最小可运行示例：使用内存仓库（`InMemoryStateRepository`）+ 空锁（`NoOpMigrationLock`）。

## 运行

```bash
cd example/minimal_example
dart pub get
dart run bin/main.dart
```

预期输出两次 run() 的结果：第一次应用所有迁移，第二次全部跳过。
