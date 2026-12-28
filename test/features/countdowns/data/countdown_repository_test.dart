import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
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

  test(
    'blocked temporary path preserves the previous store and the directory',
    () async {
      final previous = <CountdownEvent>[
        _event(id: 'previous', title: '旧版本', targetAt: DateTime(2027, 1, 1)),
      ];
      final latest = <CountdownEvent>[
        _event(id: 'latest', title: '未提交版本', targetAt: DateTime(2027, 2, 1)),
      ];
      await repository.save(previous);
      final temporaryDirectory = Directory(
        '${_primaryFile(temporaryRoot).path}.tmp',
      );
      await temporaryDirectory.create();
      final marker = File(
        '${temporaryDirectory.path}${Platform.pathSeparator}keep.txt',
      );
      await marker.writeAsString('keep');

      await expectLater(
        repository.save(latest),
        throwsA(isA<FileSystemException>()),
      );

      expect(await temporaryDirectory.exists(), isTrue);
      expect(await marker.readAsString(), 'keep');
      expect(await repository.load(), previous);
    },
  );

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
    'failed temporary write keeps both the valid primary and its backup',
    () async {
      final oldest = <CountdownEvent>[
        _event(id: 'oldest', title: '备份版本', targetAt: DateTime(2027, 1, 1)),
      ];
      final current = <CountdownEvent>[
        _event(id: 'current', title: '正式版本', targetAt: DateTime(2027, 2, 1)),
      ];
      final pending = <CountdownEvent>[
        _event(id: 'pending', title: '失败版本', targetAt: DateTime(2027, 3, 1)),
      ];
      await repository.save(oldest);
      await repository.save(current);
      final primary = _primaryFile(temporaryRoot);
      final backup = File('${primary.path}.bak');
      final temporary = File('${primary.path}.tmp');
      final primaryBefore = await primary.readAsString();
      final backupBefore = await backup.readAsString();
      final temporaryDirectory = Directory(temporary.path);
      await temporaryDirectory.create();

      await expectLater(
        repository.save(pending),
        throwsA(isA<FileSystemException>()),
      );

      expect(await primary.readAsString(), primaryBefore);
      expect(await backup.readAsString(), backupBefore);
      expect(await temporaryDirectory.exists(), isTrue);
      expect(await repository.load(), current);
    },
  );

  test('removes a temporary symlink instead of writing through it', () async {
    final primary = _primaryFile(temporaryRoot);
    await primary.parent.create(recursive: true);
    final outside = File(
      '${temporaryRoot.path}${Platform.pathSeparator}outside-target.txt',
    );
    await outside.writeAsString('do not overwrite');
    final temporary = File('${primary.path}.tmp');
    await Link(temporary.path).create(outside.path);
    final events = <CountdownEvent>[
      _event(id: 'safe', title: '安全写入', targetAt: DateTime(2027, 2, 1)),
    ];

    await repository.save(events);

    expect(await outside.readAsString(), 'do not overwrite');
    expect(
      await FileSystemEntity.type(temporary.path, followLinks: false),
      FileSystemEntityType.notFound,
    );
    expect(await repository.load(), events);
  });

  test('never promotes a temporary symlink during load recovery', () async {
    final stable = <CountdownEvent>[
      _event(id: 'stable', title: '稳定版本', targetAt: DateTime(2027, 1, 1)),
    ];
    final outside = <CountdownEvent>[
      _event(id: 'outside', title: '外部文件', targetAt: DateTime(2027, 2, 1)),
    ];
    await repository.save(stable);
    final primary = _primaryFile(temporaryRoot);
    final outsideFile = File(
      '${temporaryRoot.path}${Platform.pathSeparator}outside-recovery.json',
    );
    await outsideFile.writeAsString(CountdownStoreCodec.encode(outside));
    final temporary = Link('${primary.path}.tmp');
    await temporary.create(outsideFile.path);

    expect(await repository.load(), stable);
    expect(
      await FileSystemEntity.type(temporary.path, followLinks: false),
      FileSystemEntityType.link,
    );
    expect(
      CountdownStoreCodec.decode(await outsideFile.readAsString()).events,
      outside,
    );
    expect(
      CountdownStoreCodec.decode(await primary.readAsString()).events,
      stable,
    );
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

  test('writes schema v2 with a SHA-256 integrity digest', () async {
    final events = <CountdownEvent>[
      _event(id: 'birthday', title: '生日', targetAt: DateTime(2027, 3, 8)),
    ];

    await repository.save(events);

    final decoded = jsonDecode(
      await _primaryFile(temporaryRoot).readAsString(),
    ) as Map<String, dynamic>;
    expect(decoded['schemaVersion'], 2);
    final integrity = decoded['integrity'] as Map<String, dynamic>;
    expect(integrity['algorithm'], 'sha256');
    expect(integrity['digest'], matches(RegExp(r'^[0-9a-f]{64}$')));
    expect(await repository.load(), events);
  });

  test('verifies integrity independently of JSON key order', () async {
    final events = <CountdownEvent>[
      _event(id: 'birthday', title: '生日', targetAt: DateTime(2027, 3, 8)),
    ];
    await repository.save(events);

    final primary = _primaryFile(temporaryRoot);
    final decoded =
        jsonDecode(await primary.readAsString()) as Map<String, dynamic>;
    final rawEvents = (decoded['events'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(
          (event) =>
              Map<String, dynamic>.fromEntries(event.entries.toList().reversed),
        )
        .toList();
    await primary.writeAsString(
      jsonEncode(<String, dynamic>{
        'events': rawEvents,
        'integrity': decoded['integrity'],
        'schemaVersion': decoded['schemaVersion'],
      }),
    );

    expect(await repository.load(), events);
  });

  test('falls back to backup when v2 checksum verification fails', () async {
    final previous = <CountdownEvent>[
      _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
    ];
    final latest = <CountdownEvent>[
      _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
    ];
    await repository.save(previous);
    await repository.save(latest);

    final primary = _primaryFile(temporaryRoot);
    final decoded =
        jsonDecode(await primary.readAsString()) as Map<String, dynamic>;
    ((decoded['events'] as List<dynamic>).first
            as Map<String, dynamic>)['title'] =
        '被篡改的标题';
    await primary.writeAsString(jsonEncode(decoded));

    expect(await repository.load(), previous);
  });

  test('rejects a tampered v2 store when no backup exists', () async {
    await repository.save(<CountdownEvent>[
      _event(id: 'only', title: '唯一版本', targetAt: DateTime(2027, 1, 1)),
    ]);
    final primary = _primaryFile(temporaryRoot);
    final decoded =
        jsonDecode(await primary.readAsString()) as Map<String, dynamic>;
    ((decoded['events'] as List<dynamic>).first
            as Map<String, dynamic>)['title'] =
        '被篡改的标题';
    await primary.writeAsString(jsonEncode(decoded));

    await expectLater(repository.load(), throwsFormatException);
  });

  test(
    'failed backup rotation cleans temporary file and keeps prior save',
    () async {
      final previous = <CountdownEvent>[
        _event(id: 'previous', title: '旧版本', targetAt: DateTime(2027, 1, 1)),
      ];
      final latest = <CountdownEvent>[
        _event(id: 'latest', title: '未提交版本', targetAt: DateTime(2027, 2, 1)),
      ];
      await repository.save(previous);

      final primary = _primaryFile(temporaryRoot);
      final blocker = Directory('${primary.path}.bak');
      await blocker.create(recursive: true);
      await File('${blocker.path}${Platform.pathSeparator}keep.txt')
          .writeAsString('keep');

      await expectLater(
        repository.save(latest),
        throwsA(isA<FileSystemException>()),
      );

      expect(await File('${primary.path}.tmp').exists(), isFalse);
      await blocker.delete(recursive: true);
      expect(await repository.load(), previous);
    },
  );

  test(
    'rejects a v2 store downgraded to schema v1 with integrity metadata',
    () async {
      final events = <CountdownEvent>[
        _event(id: 'event', title: '事件', targetAt: DateTime(2027, 1, 1)),
      ];
      await repository.save(events);

      final primary = _primaryFile(temporaryRoot);
      final decoded =
          jsonDecode(await primary.readAsString()) as Map<String, dynamic>;
      decoded['schemaVersion'] = 1;
      await primary.writeAsString(jsonEncode(decoded));

      await expectLater(repository.load(), throwsFormatException);
    },
  );

  test('rejects a v2 store without integrity metadata', () async {
    final primary = _primaryFile(temporaryRoot);
    await primary.parent.create(recursive: true);
    await primary.writeAsString(
      jsonEncode(<String, Object>{'schemaVersion': 2, 'events': <Object>[]}),
    );

    await expectLater(repository.load(), throwsFormatException);
  });

  test('reads schema v1 and upgrades it to v2 on the next save', () async {
    final events = <CountdownEvent>[
      _event(id: 'legacy', title: '旧数据', targetAt: DateTime(2027, 1, 1)),
    ];
    final primary = _primaryFile(temporaryRoot);
    await primary.parent.create(recursive: true);
    await primary.writeAsString(
      jsonEncode(<String, Object>{
        'schemaVersion': 1,
        'events': events.map((event) => event.toJson()).toList(),
      }),
    );

    expect(await repository.load(), events);
    await repository.save(events);

    final primaryPayload =
        jsonDecode(await primary.readAsString()) as Map<String, dynamic>;
    final backupPayload = jsonDecode(
      await File('${primary.path}.bak').readAsString(),
    ) as Map<String, dynamic>;
    expect(primaryPayload['schemaVersion'], 2);
    expect(primaryPayload['integrity'], isA<Map<String, dynamic>>());
    expect(backupPayload['schemaVersion'], 1);
    expect(await repository.load(), events);
  });

  test('promotes a valid checksummed temporary file', () async {
    final previous = <CountdownEvent>[
      _event(id: 'previous', title: '旧版本', targetAt: DateTime(2027, 1, 1)),
    ];
    final interrupted = <CountdownEvent>[
      _event(id: 'interrupted', title: '中断写入', targetAt: DateTime(2027, 2, 1)),
    ];
    await repository.save(previous);

    final otherRoot = await Directory.systemTemp.createTemp(
      'countdown_repository_tmp_source_',
    );
    addTearDown(() async {
      if (await otherRoot.exists()) {
        await otherRoot.delete(recursive: true);
      }
    });
    final sourceRepository = JsonFileCountdownRepository(
      directoryProvider: () async => otherRoot,
    );
    await sourceRepository.save(interrupted);
    final sourcePayload = await _primaryFile(otherRoot).readAsString();

    final primary = _primaryFile(temporaryRoot);
    await File('${primary.path}.tmp').writeAsString(sourcePayload);

    expect(await repository.load(), interrupted);
    expect(await File('${primary.path}.tmp').exists(), isFalse);
    expect(await File('${primary.path}.bak').exists(), isTrue);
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

  test('loads and saves share one queue so reads never race writes', () async {
    final first = <CountdownEvent>[
      _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
    ];
    final second = <CountdownEvent>[
      _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
    ];
    await repository.save(first);

    // A read that begins before a later write must complete against the
    // revision it was queued for, never against a half-swapped file.
    final loadFuture = repository.load();
    final saveFuture = repository.save(second);
    final loaded = await loadFuture;
    await saveFuture;

    expect(loaded, first);
    expect(await repository.load(), second);
    expect(
      await File('${_primaryFile(temporaryRoot).path}.tmp').exists(),
      isFalse,
    );

    for (var index = 0; index < 8; index += 1) {
      final next = <CountdownEvent>[
        _event(
          id: 'round-$index',
          title: '第 $index 轮',
          targetAt: DateTime(2027, 3, 1 + index),
        ),
      ];
      final write = repository.save(next);
      final read = repository.load();
      await write;
      expect(await read, next);
    }
  });

  test(
    'writes a checksummed pre-import snapshot outside the active store',
    () async {
      final events = <CountdownEvent>[
        _event(id: 'snapshot', title: '导入前数据', targetAt: DateTime(2027, 4, 1)),
      ];

      final path = await repository.createBackupSnapshot(
        events,
        reason: 'pre-import',
      );

      expect(path, isNotNull);
      final snapshot = File(path!);
      expect(await snapshot.exists(), isTrue);
      expect(
        snapshot.uri.pathSegments.last,
        allOf(startsWith('pre-import-'), endsWith('.json')),
      );
      expect(
        CountdownStoreCodec.decode(await snapshot.readAsString()).events,
        events,
      );
      expect(await _primaryFile(temporaryRoot).exists(), isFalse);
    },
  );

  test('failed backup snapshot cleans its temporary file', () async {
    final fixedTime = DateTime.utc(2027, 1, 2, 3, 4, 5, 6, 7);
    final deterministicRepository = JsonFileCountdownRepository(
      directoryProvider: () async => temporaryRoot,
      clock: () => fixedTime,
    );
    final events = <CountdownEvent>[
      _event(id: 'snapshot', title: '导入前数据', targetAt: DateTime(2027, 4, 1)),
    ];
    final snapshotPath = await deterministicRepository.createBackupSnapshot(
      events,
    );
    expect(snapshotPath, isNotNull);

    final snapshotFile = File(snapshotPath!);
    await snapshotFile.delete();
    final blocker = Directory(snapshotPath);
    await blocker.create(recursive: true);
    await File('${blocker.path}${Platform.pathSeparator}keep.txt')
        .writeAsString('keep');

    await expectLater(
      deterministicRepository.createBackupSnapshot(events),
      throwsA(isA<FileSystemException>()),
    );

    final backupDirectory = snapshotFile.parent;
    final leftovers = backupDirectory
        .listSync()
        .where((entity) => entity.path.endsWith('.tmp'))
        .toList();
    expect(leftovers, isEmpty);
    expect(await blocker.exists(), isTrue);
  });

  test(
    'preserves corrupt primary as .corrupt before saving recovered data',
    () async {
      final backupEvents = <CountdownEvent>[
        _event(id: 'backup', title: '可用备份', targetAt: DateTime(2027, 1, 1)),
      ];
      final latest = <CountdownEvent>[
        _event(id: 'latest', title: '最新版本', targetAt: DateTime(2027, 2, 1)),
      ];
      final recovered = <CountdownEvent>[
        _event(id: 'recovered', title: '恢复后保存', targetAt: DateTime(2027, 3, 1)),
      ];
      await repository.save(backupEvents);
      await repository.save(latest);
      final primary = _primaryFile(temporaryRoot);
      const corruptPayload = '{broken json';
      await primary.writeAsString(corruptPayload);

      expect(await repository.load(), backupEvents);
      await repository.save(recovered);

      expect(
        CountdownStoreCodec.decode(await primary.readAsString()).events,
        recovered,
      );
      final corruptCopy = File('${primary.path}.corrupt');
      expect(await corruptCopy.readAsString(), corruptPayload);
      expect(
        CountdownStoreCodec.decode(
          await File('${primary.path}.bak').readAsString(),
        ).events,
        backupEvents,
      );
    },
  );

  test('promotes a valid temporary file over a corrupt primary without losing evidence', () async {
    final previous = <CountdownEvent>[
      _event(id: 'previous', title: '旧版本', targetAt: DateTime(2027, 1, 1)),
    ];
    final interrupted = <CountdownEvent>[
      _event(id: 'interrupted', title: '中断写入', targetAt: DateTime(2027, 2, 1)),
    ];
    await repository.save(previous);
    await repository.save(previous);
    final primary = _primaryFile(temporaryRoot);
    const corruptPayload = '{corrupt primary';
    await primary.writeAsString(corruptPayload);
    await File('${primary.path}.tmp')
        .writeAsString(CountdownStoreCodec.encode(interrupted));

    expect(await repository.load(), interrupted);
    expect(await File('${primary.path}.tmp').exists(), isFalse);
    expect(
      await File('${primary.path}.corrupt').readAsString(),
      corruptPayload,
    );
    expect(
      CountdownStoreCodec.decode(
        await File('${primary.path}.bak').readAsString(),
      ).events,
      previous,
    );
  });

  test('preserves corrupt backup before rotating a new backup', () async {
    final first = <CountdownEvent>[
      _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
    ];
    final second = <CountdownEvent>[
      _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
    ];
    final third = <CountdownEvent>[
      _event(id: 'third', title: '第三版', targetAt: DateTime(2027, 3, 1)),
    ];
    await repository.save(first);
    await repository.save(second);
    final primary = _primaryFile(temporaryRoot);
    final backup = File('${primary.path}.bak');
    const corruptBackup = '{broken backup';
    await backup.writeAsString(corruptBackup);

    await repository.save(third);

    expect(await File('${backup.path}.corrupt').readAsString(), corruptBackup);
    expect(
      CountdownStoreCodec.decode(await backup.readAsString()).events,
      second,
    );
    expect(await repository.load(), third);
  });

  test(
    'cold save preserves a corrupt primary and does not replace good backup',
    () async {
      final stored = <CountdownEvent>[
        _event(id: 'stored', title: '可用版本', targetAt: DateTime(2027, 1, 1)),
      ];
      final recovered = <CountdownEvent>[
        _event(id: 'recovered', title: '新版本', targetAt: DateTime(2027, 2, 1)),
      ];
      await repository.save(stored);
      final primary = _primaryFile(temporaryRoot);
      await repository.save(<CountdownEvent>[
        _event(id: 'latest', title: '最新版本', targetAt: DateTime(2027, 3, 1)),
      ]);
      const corruptPayload = '{corrupt before cold save';
      await primary.writeAsString(corruptPayload);

      final coldRepository = JsonFileCountdownRepository(
        directoryProvider: () async => temporaryRoot,
      );
      await coldRepository.save(recovered);

      expect(
        await File('${primary.path}.corrupt').readAsString(),
        corruptPayload,
      );
      expect(await coldRepository.load(), recovered);
      expect(
        CountdownStoreCodec.decode(
          await File('${primary.path}.bak').readAsString(),
        ).events.map((event) => event.id),
        ['stored'],
      );
    },
  );

  test('retains only the ten newest snapshots for the same reason', () async {
    for (var index = 0; index < 12; index += 1) {
      await repository.createBackupSnapshot(<CountdownEvent>[
        _event(
          id: 'snapshot-$index',
          title: '快照 $index',
          targetAt: DateTime(2027, 4, 1),
        ),
      ]);
    }

    final backupDirectory = Directory(
      '${_primaryFile(temporaryRoot).parent.path}'
      '${Platform.pathSeparator}backups',
    );
    final snapshots = backupDirectory
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.json'))
        .toList();
    expect(snapshots, hasLength(10));
  });

  test(
    'repeated corrupt primary saves never overwrite older archives',
    () async {
      final backupEvents = <CountdownEvent>[
        _event(id: 'backup', title: '有效备份', targetAt: DateTime(2027, 1, 1)),
      ];
      final second = <CountdownEvent>[
        _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
      ];
      final third = <CountdownEvent>[
        _event(id: 'third', title: '第三版', targetAt: DateTime(2027, 3, 1)),
      ];
      final fourth = <CountdownEvent>[
        _event(id: 'fourth', title: '第四版', targetAt: DateTime(2027, 4, 1)),
      ];
      await repository.save(backupEvents);
      await repository.save(second);
      final primary = _primaryFile(temporaryRoot);

      const firstDamage = '{first corrupt primary';
      await primary.writeAsString(firstDamage);
      expect(await repository.load(), backupEvents);
      await repository.save(third);
      expect(await File('${primary.path}.corrupt').readAsString(), firstDamage);

      const secondDamage = '{second corrupt primary';
      await primary.writeAsString(secondDamage);
      expect(await repository.load(), backupEvents);
      await repository.save(fourth);

      expect(await File('${primary.path}.corrupt').readAsString(), firstDamage);
      expect(
        await File('${primary.path}.corrupt.1').readAsString(),
        secondDamage,
      );
      expect(
        CountdownStoreCodec.decode(
          await File('${primary.path}.bak').readAsString(),
        ).events.map((event) => event.id),
        <String>['backup'],
      );
      expect(await repository.load(), fourth);
    },
  );

  test(
    'preserves both originals when primary and backup are corrupt',
    () async {
      final first = <CountdownEvent>[
        _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
      ];
      final second = <CountdownEvent>[
        _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
      ];
      final recovered = <CountdownEvent>[
        _event(id: 'recovered', title: '恢复版本', targetAt: DateTime(2027, 3, 1)),
      ];
      final next = <CountdownEvent>[
        _event(id: 'next', title: '下一版本', targetAt: DateTime(2027, 4, 1)),
      ];
      await repository.save(first);
      await repository.save(second);
      final primary = _primaryFile(temporaryRoot);
      final backup = File('${primary.path}.bak');
      const primaryDamage = '{damaged primary';
      const backupDamage = '{damaged backup';
      await primary.writeAsString(primaryDamage);
      await backup.writeAsString(backupDamage);

      await expectLater(repository.load(), throwsFormatException);
      expect(await primary.readAsString(), primaryDamage);
      expect(await backup.readAsString(), backupDamage);

      await repository.save(recovered);
      expect(
        await File('${primary.path}.corrupt').readAsString(),
        primaryDamage,
      );
      await repository.save(next);

      expect(
        await File('${primary.path}.corrupt').readAsString(),
        primaryDamage,
      );
      expect(await File('${backup.path}.corrupt').readAsString(), backupDamage);
      expect(await repository.load(), next);
    },
  );

  test('repeated corrupt backup rotations preserve every archive', () async {
    final first = <CountdownEvent>[
      _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
    ];
    final second = <CountdownEvent>[
      _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
    ];
    final third = <CountdownEvent>[
      _event(id: 'third', title: '第三版', targetAt: DateTime(2027, 3, 1)),
    ];
    final fourth = <CountdownEvent>[
      _event(id: 'fourth', title: '第四版', targetAt: DateTime(2027, 4, 1)),
    ];
    await repository.save(first);
    await repository.save(second);
    final backup = File('${_primaryFile(temporaryRoot).path}.bak');

    const firstBackupDamage = '{first corrupt backup';
    await backup.writeAsString(firstBackupDamage);
    await repository.save(third);
    expect(
      await File('${backup.path}.corrupt').readAsString(),
      firstBackupDamage,
    );

    const secondBackupDamage = '{second corrupt backup';
    await backup.writeAsString(secondBackupDamage);
    await repository.save(fourth);

    expect(
      await File('${backup.path}.corrupt').readAsString(),
      firstBackupDamage,
    );
    expect(
      await File('${backup.path}.corrupt.1').readAsString(),
      secondBackupDamage,
    );
    expect(await repository.load(), fourth);
  });

  test(
    'detects same-size external primary tampering with restored mtime',
    () async {
      final v1 = <CountdownEvent>[
        _event(id: 'v1', title: '第一版', targetAt: DateTime(2027, 1, 1)),
      ];
      final v2 = <CountdownEvent>[
        _event(id: 'v2', title: '第二版', targetAt: DateTime(2027, 2, 1)),
      ];
      final v3 = <CountdownEvent>[
        _event(id: 'v3', title: '第三版', targetAt: DateTime(2027, 3, 1)),
      ];
      await repository.save(v1);
      await repository.save(v2);
      final primary = _primaryFile(temporaryRoot);
      final before = await primary.readAsString();
      final beforeBytes = utf8.encode(before);
      final statBefore = await primary.stat();
      final corruptPayload = 'x' * beforeBytes.length;
      await primary.writeAsBytes(utf8.encode(corruptPayload), flush: true);
      await primary.setLastModified(statBefore.modified);
      expect((await primary.stat()).size, statBefore.size);

      await repository.save(v3);

      expect(
        await File('${primary.path}.corrupt').readAsString(),
        corruptPayload,
      );
      expect(
        CountdownStoreCodec.decode(
          await File('${primary.path}.bak').readAsString(),
        ).events.map((event) => event.id),
        <String>['v1'],
      );
      expect(await repository.load(), v3);
    },
  );

  test(
    'another repository instance still detects tampering from a warm cache',
    () async {
      final v1 = <CountdownEvent>[
        _event(id: 'v1', title: '第一版', targetAt: DateTime(2027, 1, 1)),
      ];
      final v2 = <CountdownEvent>[
        _event(id: 'v2', title: '第二版', targetAt: DateTime(2027, 2, 1)),
      ];
      final v3 = <CountdownEvent>[
        _event(id: 'v3', title: '第三版', targetAt: DateTime(2027, 3, 1)),
      ];
      await repository.save(v1);
      await repository.save(v2);
      final primary = _primaryFile(temporaryRoot);
      final beforeBytes = utf8.encode(await primary.readAsString());
      final statBefore = await primary.stat();
      final corrupted = 'y' * beforeBytes.length;
      await primary.writeAsBytes(utf8.encode(corrupted), flush: true);
      await primary.setLastModified(statBefore.modified);

      final observer = JsonFileCountdownRepository(
        directoryProvider: () async => temporaryRoot,
      );
      expect(await observer.load(), v1);
      await repository.save(v3);

      expect(await File('${primary.path}.corrupt').readAsString(), corrupted);
      expect(
        CountdownStoreCodec.decode(
          await File('${primary.path}.bak').readAsString(),
        ).events.map((event) => event.id),
        <String>['v1'],
      );
      expect(await repository.load(), v3);
    },
  );

  test(
    'retry after failed rotation keeps a valid primary and backup',
    () async {
      final v1 = <CountdownEvent>[
        _event(id: 'v1', title: '第1版', targetAt: DateTime(2027, 1, 1)),
      ];
      final v2 = <CountdownEvent>[
        _event(id: 'v2', title: '第2版', targetAt: DateTime(2027, 2, 1)),
      ];
      final v3 = <CountdownEvent>[
        _event(id: 'v3', title: '第3版', targetAt: DateTime(2027, 3, 1)),
      ];
      final v4 = <CountdownEvent>[
        _event(id: 'v4', title: '第4版', targetAt: DateTime(2027, 4, 1)),
      ];
      await repository.save(v1);
      await repository.save(v2);
      final primary = _primaryFile(temporaryRoot);
      final backup = File('${primary.path}.bak');
      final blocker = Directory('${primary.path}.tmp');
      await blocker.create();
      final primaryBefore = await primary.readAsString();
      final backupBefore = await backup.readAsString();

      await expectLater(
        repository.save(v3),
        throwsA(isA<FileSystemException>()),
      );
      expect(await primary.readAsString(), primaryBefore);
      expect(await backup.readAsString(), backupBefore);
      expect(
        await File('${primary.path}.corrupt').exists(),
        isFalse,
        reason: 'failed temp write must not rotate or archive healthy files',
      );

      await blocker.delete();
      await repository.save(v4);
      final restarted = JsonFileCountdownRepository(
        directoryProvider: () async => temporaryRoot,
      );
      expect(await restarted.load(), v4);
      expect(
        CountdownStoreCodec.decode(await backup.readAsString()).events
            .map((event) => event.id),
        <String>['v2'],
      );
      expect(await File('${primary.path}.tmp').exists(), isFalse);
    },
  );

  test(
    'failed restore leaves the last valid backup byte-for-byte intact',
    () async {
      final v1 = <CountdownEvent>[
        _event(id: 'v1', title: '有效备份', targetAt: DateTime(2027, 1, 1)),
      ];
      final v2 = <CountdownEvent>[
        _event(id: 'v2', title: '当前版本', targetAt: DateTime(2027, 2, 1)),
      ];
      final v3 = <CountdownEvent>[
        _event(id: 'v3', title: '失败版本', targetAt: DateTime(2027, 3, 1)),
      ];
      await repository.save(v1);
      await repository.save(v2);
      final primary = _primaryFile(temporaryRoot);
      final backup = File('${primary.path}.bak');
      final backupBefore = await backup.readAsString();
      await primary.delete();
      final primaryBlocker = Directory(primary.path);
      await primaryBlocker.create();
      final temporaryBlocker = Directory('${primary.path}.tmp');
      await temporaryBlocker.create();

      await expectLater(
        repository.save(v3),
        throwsA(isA<FileSystemException>()),
      );

      expect(await backup.readAsString(), backupBefore);
      expect(await primaryBlocker.exists(), isTrue);
      expect(await temporaryBlocker.exists(), isTrue);

      await primaryBlocker.delete();
      await temporaryBlocker.delete();
      expect(await repository.load(), v1);
      final v4 = <CountdownEvent>[
        _event(id: 'v4', title: '恢复后保存', targetAt: DateTime(2027, 4, 1)),
      ];
      await repository.save(v4);
      expect(await repository.load(), v4);
    },
  );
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
