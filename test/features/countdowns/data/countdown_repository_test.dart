import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;
  late JsonFileCountdownRepository repository;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'countdown_repository_test_',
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

  test('returns null when the event store has never existed', () async {
    expect(await repository.load(), isNull);
  });

  test('persists and reloads events', () async {
    final events = <CountdownEvent>[
      _event(id: 'birthday', title: '生日', targetAt: DateTime(2027, 3, 8)),
      _event(id: 'trip', title: '旅行', targetAt: DateTime(2026, 10, 1)),
    ];

    await repository.save(events);

    final reloaded = JsonFileCountdownRepository(
      directoryProvider: () async => temporaryRoot,
    );
    expect(await reloaded.load(), events);
  });

  test(
    'recovers the previous version when the primary file is corrupt',
    () async {
      final previous = <CountdownEvent>[
        _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
      ];
      final latest = <CountdownEvent>[
        _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
      ];
      await repository.save(previous);
      await repository.save(latest);

      await _primaryFile(temporaryRoot).writeAsString('{broken json');

      expect(await repository.load(), previous);
    },
  );

  test('preserves a good backup when saving after recovery', () async {
    final backupEvents = <CountdownEvent>[
      _event(id: 'backup', title: '可恢复版本', targetAt: DateTime(2027, 1, 1)),
    ];
    final corruptibleEvents = <CountdownEvent>[
      _event(id: 'latest', title: '最新版本', targetAt: DateTime(2027, 2, 1)),
    ];
    final recoveredUpdate = <CountdownEvent>[
      _event(id: 'updated', title: '恢复后更新', targetAt: DateTime(2027, 3, 1)),
    ];
    await repository.save(backupEvents);
    await repository.save(corruptibleEvents);
    await _primaryFile(temporaryRoot).writeAsString('{broken json');
    expect(await repository.load(), backupEvents);

    await repository.save(recoveredUpdate);
    await _primaryFile(temporaryRoot).writeAsString('{broken again');

    expect(await repository.load(), backupEvents);
  });

  test('promotes a valid temporary file left by an interrupted save', () async {
    final previous = <CountdownEvent>[
      _event(id: 'previous', title: '旧版本', targetAt: DateTime(2027, 1, 1)),
    ];
    final interrupted = <CountdownEvent>[
      _event(id: 'interrupted', title: '中断写入', targetAt: DateTime(2027, 2, 1)),
    ];
    await repository.save(previous);
    final primary = _primaryFile(temporaryRoot);
    await File('${primary.path}.tmp').writeAsString(
      jsonEncode(<String, Object>{
        'schemaVersion': 1,
        'events': interrupted.map((event) => event.toJson()).toList(),
      }),
    );

    expect(await repository.load(), interrupted);
    expect(await File('${primary.path}.tmp').exists(), isFalse);
    expect(await File('${primary.path}.bak').exists(), isTrue);
  });

  test('rejects an unsupported schema version', () async {
    final file = _primaryFile(temporaryRoot);
    await file.parent.create(recursive: true);
    await file.writeAsString('{"schemaVersion":99,"events":[]}');

    await expectLater(repository.load(), throwsFormatException);
  });

  test('serializes overlapping writes in call order', () async {
    final first = <CountdownEvent>[
      _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
    ];
    final second = <CountdownEvent>[
      _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
    ];

    await Future.wait<void>([repository.save(first), repository.save(second)]);

    expect(await repository.load(), second);
  });
}

File _primaryFile(Directory root) {
  return File(
    '${root.path}${Platform.pathSeparator}countdown_days'
    '${Platform.pathSeparator}countdowns.v1.json',
  );
}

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
