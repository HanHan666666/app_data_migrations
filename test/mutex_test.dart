import 'dart:async';

import 'package:app_data_migrations/src/mutex.dart';
import 'package:test/test.dart';

void main() {
  group('Mutex', () {
    test('串行执行多个 synchronized 调用，按到达顺序执行', () async {
      final mutex = Mutex();
      final order = <int>[];

      final futures = <Future<void>>[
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
      final mutex = Mutex();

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
      final mutex = Mutex();
      final result = await mutex.synchronized(() async => 42);
      expect(result, 42);
    });
  });
}
