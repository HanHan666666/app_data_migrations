# shared_preferences_example

完整生产场景示例：SharedPreferences 风格 KV 仓库 + 文件锁 + 真实 V 脚本（重命名 key）。

> 说明：为避免引入 Flutter SDK 让示例可独立 `dart run`，本示例用纯 Dart 实现一个
> 与 `SharedPreferences` API 等价的 mock（`MapKeyValueStore`）。
> 实际 Flutter 项目里把它换成真正的 `SharedPreferences` 即可，代码结构完全一致。

## 运行

```bash
cd example/shared_preferences_example
dart pub get
dart run bin/main.dart
```

第一次运行会执行 V001（重命名 theme_mode → app.theme.mode）。
第二次运行会跳过 V001。
