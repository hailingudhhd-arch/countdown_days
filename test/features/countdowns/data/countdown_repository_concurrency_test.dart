import 'dart:io';

import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;
  late JsonFileCountdownRepository repository;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'countdown_concurrency_test_',
    );
    repository = JsonFileCountdownRepository(
      directoryProvider: () async => temporaryRoot,
    );
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test(
    '25 overlapping saves keep the last revision and valid backup intact',
    () async {
      await Future.wait<void>(<Future<void>>[
        for (var index = 0; index < 25; index += 1)
          repository.save(<CountdownEvent>[
            _event(
              id: 'round-$index',
              title: '第 $index 轮',
              targetAt: DateTime(2027, 1, 1 + index),
            ),
          ]),
      ]);

      final loaded = await repository.load();
      expect(loaded, hasLength(1));
      expect(loaded!.single.id, 'round-24');

      final primary = _primaryFile(temporaryRoot);
      final temporary = File('${primary.path}.tmp');
      final backup = File('${primary.path}.bak');
      expect(await temporary.exists(), isFalse);
      expect(
        CountdownStoreCodec.decode(await primary.readAsString())
            .events
            .single
            .id,
        'round-24',
      );
      expect(await backup.exists(), isTrue);
      expect(
        CountdownStoreCodec.decode(await backup.readAsString())
            .events
            .single
            .id,
        'round-23',
      );
    },
  );

  test(
    'interleaved reads and writes never observe a partial or stale revision',
    () async {
      var expectedId = '';
      final operations = <Future<void>>[];
      for (var index = 0; index < 20; index += 1) {
        final id = 'version-$index';
        operations.add(
          repository
              .save(<CountdownEvent>[
                _event(
                  id: id,
                  title: '版本 $index',
                  targetAt: DateTime(2027, 2, 1 + index),
                ),
              ])
              .then((_) => expectedId = id),
        );
        operations.add(
          repository.load().then((events) {
            expect(events, isNotNull);
            expect(events!.single.id, expectedId);
          }),
        );
      }

      await Future.wait(operations);

      expect((await repository.load())!.single.id, 'version-19');
      expect(
        await File('${_primaryFile(temporaryRoot).path}.tmp').exists(),
        isFalse,
      );
    },
  );

  test(
    'valid interrupted temporary promotes and leaves a healthy report',
    () async {
      await repository.save(<CountdownEvent>[
        _event(id: 'v0', title: '旧版本', targetAt: DateTime(2027, 1, 1)),
      ]);
      await repository.save(<CountdownEvent>[
        _event(id: 'v1', title: '当前版本', targetAt: DateTime(2027, 2, 1)),
      ]);
      final primary = _primaryFile(temporaryRoot);
      await File('${primary.path}.tmp').writeAsString(
        CountdownStoreCodec.encode(<CountdownEvent>[
          _event(id: 'v2', title: '中断写入', targetAt: DateTime(2027, 3, 1)),
        ]),
      );

      final recovered = await repository.load();
      expect(recovered!.single.id, 'v2');
      expect(await File('${primary.path}.tmp').exists(), isFalse);

      final report = await DataHealthCheckService(
        directoryProvider: () async => temporaryRoot,
      ).check(events: recovered);
      expect(report.isHealthy, isTrue);
      expect(report.temporaryFileCount, 0);
    },
  );

  test(
    'invalid interrupted temporary stays untouched for health reporting',
    () async {
      await repository.save(<CountdownEvent>[
        _event(id: 'stable', title: '稳定版本', targetAt: DateTime(2027, 1, 1)),
      ]);
      final temporary = File('${_primaryFile(temporaryRoot).path}.tmp');
      await temporary.writeAsString('{partial');

      final loaded = await repository.load();
      expect(loaded!.single.id, 'stable');
      expect(await temporary.exists(), isTrue);

      final report = await DataHealthCheckService(
        directoryProvider: () async => temporaryRoot,
      ).check(events: loaded);
      expect(report.isHealthy, isFalse);
      expect(
        report.issues.map((issue) => issue.code),
        contains('temporary_invalid_leftover'),
      );
      expect(await temporary.exists(), isTrue);
    },
  );
}

File _primaryFile(Directory root) => File(
  '${root.path}${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}countdowns.v1.json',
);

CountdownEvent _event({
  required String id,
  required String title,
  required DateTime targetAt,
}) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: targetAt,
    createdAt: DateTime(2026, 1, 1),
  );
}
