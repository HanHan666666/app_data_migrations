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
