import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const List<int> _pngBytes = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A];
const List<int> _mp3Bytes = <int>[0x49, 0x44, 0x33, 0x04, 0x00];

void main() {
  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp(
      'countdown_full_backup_test_',
    );
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  _FullBackupTestEnvironment createEnvironment(
    String name, {
    DateTime Function()? clock,
  }) {
    final root = Directory('${tempRoot.path}${Platform.pathSeparator}$name');
    return _FullBackupTestEnvironment(
      root: root,
      clock: clock ?? () => DateTime(2026, 12, 27, 10, 20, 30),
    );
  }

  test('导出并完整恢复全部事件、封面和音频', () async {
    final source = createEnvironment('source');
    final coverPath = await source.coverStore.save(
      eventId: 'event-a',
      bytes: _pngBytes,
      extension: 'png',
    );
    final soundPath = await source.audioStore.save(
      eventId: 'event-a',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final event = _event(
      'event-a',
      title: '毕业典礼',
      coverImagePath: coverPath,
      soundPath: soundPath,
      soundName: '礼花.mp3',
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[event]);

    expect(
      exported.fileName,
      matches(RegExp(r'^countdown-days-full-backup-\d{8}-\d{6}\.cdbak$')),
    );
    expect(exported.manifest.formatVersion, 1);
    expect(exported.manifest.eventCount, 1);
    expect(exported.manifest.coverCount, 1);
    expect(exported.manifest.audioCount, 1);

    final archive = source.service.parseArchive(exported.bytes);
    expect(archive.events.single.coverImagePath, startsWith('assets/covers/'));
    expect(archive.events.single.soundPath, startsWith('assets/audio/'));
    expect(archive.events.single.soundName, '礼花.mp3');

    final target = createEnvironment('target');
    final outcome = await target.service.importArchive(
      repository: target.repository,
      bytes: exported.bytes,
      existing: const <CountdownEvent>[],
      mode: CountdownImportMode.replace,
    );

    expect(outcome.importedCount, 1);
    expect(outcome.skippedDuplicateCount, 0);
    expect(outcome.totalCount, 1);
    expect(outcome.restoredCoverCount, 1);
    expect(outcome.restoredAudioCount, 1);
    expect(outcome.backupPath, isNotNull);
    expect(outcome.cleanupWarnings, isEmpty);

    final restored = (await target.repository.load())!.single;
    expect(restored.id, 'event-a');
    expect(restored.title, '毕业典礼');
    expect(restored.coverImagePath, isNot(coverPath));
    expect(restored.soundPath, isNot(soundPath));
    expect(await File(restored.coverImagePath!).readAsBytes(), _pngBytes);
    expect(await File(restored.soundPath!).readAsBytes(), _mp3Bytes);
    expect(restored.soundName, '礼花.mp3');
    expect(target.existingPreImportSnapshot(), isTrue);
  });

  test('合并导入识别重复事件且只保存新增事件资源', () async {
    final existingEnv = createEnvironment('existing');
    final existingCover = await existingEnv.coverStore.save(
      eventId: 'shared',
      bytes: _pngBytes,
      extension: 'png',
    );
    final existingEvent = _event(
      'shared',
      title: '已存在事件',
      coverImagePath: existingCover,
    );
    await existingEnv.repository.save(<CountdownEvent>[existingEvent]);

    final source = createEnvironment('source');
    final sharedCover = await source.coverStore.save(
      eventId: 'shared',
      bytes: _pngBytes,
      extension: 'png',
    );
    final newCover = await source.coverStore.save(
      eventId: 'new',
      bytes: _pngBytes,
      extension: 'jpg',
    );
    final newSound = await source.audioStore.save(
      eventId: 'new',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event('shared', title: '已存在事件', coverImagePath: sharedCover),
      _event(
        'new',
        title: '新增事件',
        coverImagePath: newCover,
        soundPath: newSound,
      ),
    ]);

    final inspection = existingEnv.service.inspectBackup(
      exported.bytes,
      existing: <CountdownEvent>[existingEvent],
    );
    expect(inspection.preview.duplicateWithExistingCount, 1);
    expect(inspection.preview.mergeAddedCount, 1);
    expect(inspection.preview.integrityVerified, isTrue);

    final outcome = await existingEnv.service.importArchive(
      repository: existingEnv.repository,
      bytes: exported.bytes,
      existing: await existingEnv.repository.load() ?? const <CountdownEvent>[],
      mode: CountdownImportMode.merge,
    );
    expect(outcome.importedCount, 1);
    expect(outcome.skippedDuplicateCount, 1);
    expect(outcome.totalCount, 2);
    expect(outcome.restoredCoverCount, 1);
    expect(outcome.restoredAudioCount, 1);

    final restored = await existingEnv.repository.load();
    expect(restored, isNotNull);
    expect(restored!.length, 2);
    final keptExisting = restored.firstWhere((item) => item.id == 'shared');
    expect(keptExisting.coverImagePath, existingCover);
    final added = restored.firstWhere((item) => item.id == 'new');
    expect(added.coverImagePath, isNot(newCover));
    expect(added.soundPath, isNot(newSound));
    expect(await File(added.coverImagePath!).readAsBytes(), _pngBytes);
    expect(await File(added.soundPath!).readAsBytes(), _mp3Bytes);
    expect(await File(existingCover).exists(), isTrue);

    final noOp = await existingEnv.service.importArchive(
      repository: existingEnv.repository,
      bytes: exported.bytes,
      existing: restored,
      mode: CountdownImportMode.merge,
    );
    expect(noOp.importedCount, 0);
    expect(noOp.skippedDuplicateCount, 2);
    expect(noOp.backupPath, isNull);
  });

  test('完整替换拒绝空备份破坏现有数据', () async {
    final env = createEnvironment('empty-replace');
    final coverPath = await env.coverStore.save(
      eventId: 'keep',
      bytes: _pngBytes,
      extension: 'png',
    );
    final event = _event('keep', coverImagePath: coverPath);
    await env.repository.save(<CountdownEvent>[event]);
    final emptyBackup = await env.service.exportBackup(
      const <CountdownEvent>[],
    );

    final error = await _captureBackupError(
      () => env.service.importArchive(
        repository: env.repository,
        bytes: emptyBackup.bytes,
        existing: <CountdownEvent>[event],
        mode: CountdownImportMode.replace,
      ),
    );
    expect(error.message, contains('不能用空备份完整替换'));
    expect((await env.repository.load())!.single.id, 'keep');
    expect(await File(coverPath).exists(), isTrue);
    expect(env.repository.snapshotCount, 0);
  });

  test('完整备份兼容旧版 schemaVersion 1 事件数据', () async {
    final env = createEnvironment('legacy');
    final event = _event('legacy-event', title: '旧版数据');
    final countdownsBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': <Object>[event.toJson()],
        }),
      ),
    );
    final bytes = _zipBackup(
      manifest: _manifestJson(eventCount: 1, coverCount: 0, audioCount: 0),
      countdownsBytes: countdownsBytes,
      covers: const <String, List<int>>{},
      audio: const <String, List<int>>{},
      eventDigest: _sha256Hex(countdownsBytes),
    );

    final inspection = env.service.inspectBackup(
      bytes,
      existing: const <CountdownEvent>[],
    );
    expect(inspection.preview.isLegacy, isTrue);
    expect(inspection.preview.schemaVersion, 1);

    final outcome = await env.service.importArchive(
      repository: env.repository,
      bytes: bytes,
      existing: const <CountdownEvent>[],
      mode: CountdownImportMode.replace,
    );
    expect(outcome.importedCount, 1);
    final restored = (await env.repository.load())!.single;
    expect(restored.id, 'legacy-event');
    expect(restored.title, '旧版数据');
  });

  test('导出在封面或音频缺失、为空时拒绝完整备份', () async {
    final env = createEnvironment('missing-resource');
    final missingCover =
        '${env.workspacePath}${Platform.pathSeparator}'
        'covers${Platform.pathSeparator}missing.png';
    final coverError = await _captureBackupError(
      () => env.service.exportBackup(<CountdownEvent>[
        _event('missing-cover', coverImagePath: missingCover),
      ]),
    );
    expect(coverError.message, contains('封面文件不存在'));

    final missingSound =
        '${env.workspacePath}${Platform.pathSeparator}'
        'sounds${Platform.pathSeparator}missing.mp3';
    final soundError = await _captureBackupError(
      () => env.service.exportBackup(<CountdownEvent>[
        _event('missing-sound', soundPath: missingSound),
      ]),
    );
    expect(soundError.message, contains('音频文件不存在'));

    final emptyCover = File(
      '${env.workspacePath}${Platform.pathSeparator}covers'
      '${Platform.pathSeparator}empty.png',
    );
    await emptyCover.parent.create(recursive: true);
    await emptyCover.writeAsBytes(const <int>[]);
    final emptyError = await _captureBackupError(
      () => env.service.exportBackup(<CountdownEvent>[
        _event('empty-cover', coverImagePath: emptyCover.path),
      ]),
    );
    expect(emptyError.message, contains('封面文件为空'));
  });

  test('备份包引用缺失封面或音频时拒绝导入', () async {
    final env = createEnvironment('missing-ref');
    final eventWithMissingCover = _event(
      'missing-cover-ref',
      coverImagePath: 'assets/covers/missing.png',
    );
    final countdownsBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode(<String, Object>{
          'schemaVersion': 2,
          'integrity': <String, Object>{'algorithm': 'sha256', 'digest': ''},
          'events': <Object>[eventWithMissingCover.toJson()],
        }),
      ),
    );
    // Re-encode with a valid integrity digest but leave the referenced asset out.
    final validCountdowns = _encodeV2Events(<CountdownEvent>[
      eventWithMissingCover,
    ]);
    final bytes = _zipBackup(
      manifest: _manifestJson(eventCount: 1, coverCount: 0, audioCount: 0),
      countdownsBytes: validCountdowns,
      covers: const <String, List<int>>{},
      audio: const <String, List<int>>{},
      eventDigest: _sha256Hex(validCountdowns),
    );
    expect(countdownsBytes, isNotEmpty);
    final coverError = await _captureBackupError(
      () => env.service.parseArchive(bytes),
    );
    expect(coverError.message, contains('引用了备份包中缺失或路径无效的封面资源'));

    final eventWithMissingAudio = _event(
      'missing-audio-ref',
      soundPath: 'assets/audio/missing.mp3',
    );
    final soundBytes = _zipBackup(
      manifest: _manifestJson(eventCount: 1, coverCount: 0, audioCount: 0),
      countdownsBytes: _encodeV2Events(<CountdownEvent>[eventWithMissingAudio]),
      covers: const <String, List<int>>{},
      audio: const <String, List<int>>{},
      eventDigest: _sha256Hex(
        _encodeV2Events(<CountdownEvent>[eventWithMissingAudio]),
      ),
    );
    final soundError = await _captureBackupError(
      () => env.service.parseArchive(soundBytes),
    );
    expect(soundError.message, contains('引用了备份包中缺失或路径无效的音频资源'));
  });

  test('SHA-256 不匹配时分别拒绝事件、封面和音频资源', () async {
    final env = createEnvironment('sha-mismatch');
    final coverPath = await env.coverStore.save(
      eventId: 'digest-event',
      bytes: _pngBytes,
      extension: 'png',
    );
    final soundPath = await env.audioStore.save(
      eventId: 'digest-event',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final exported = await env.service.exportBackup(<CountdownEvent>[
      _event('digest-event', coverImagePath: coverPath, soundPath: soundPath),
    ]);

    final files = _unzip(exported.bytes);

    final tamperedCountdowns = Map<String, Uint8List>.of(files);
    tamperedCountdowns['countdowns.json'] = Uint8List.fromList(
      utf8.encode(
        utf8
            .decode(files['countdowns.json']!)
            .replaceFirst('digest-event', 'tampered'),
      ),
    );
    final eventError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(tamperedCountdowns)),
    );
    expect(eventError.message, contains('事件数据文件的 SHA-256 校验失败'));

    final tamperedCover = Map<String, Uint8List>.of(files);
    final coverName = tamperedCover.keys.firstWhere(
      (name) => name.startsWith('assets/covers/'),
    );
    tamperedCover[coverName] = Uint8List.fromList(<int>[1, 2, 3]);
    final coverError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(tamperedCover)),
    );
    expect(coverError.message, contains('封面资源 SHA-256 校验失败'));

    final tamperedAudio = Map<String, Uint8List>.of(files);
    final audioName = tamperedAudio.keys.firstWhere(
      (name) => name.startsWith('assets/audio/'),
    );
    tamperedAudio[audioName] = Uint8List.fromList(<int>[9, 9, 9]);
    final audioError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(tamperedAudio)),
    );
    expect(audioError.message, contains('音频资源 SHA-256 校验失败'));

    final innerTampered = Map<String, Uint8List>.of(files);
    final json = jsonDecode(
      utf8.decode(files['countdowns.json']!),
    ) as Map<String, dynamic>;
    final events = json['events']! as List<dynamic>;
    (events.single as Map<String, dynamic>)['title'] = '被修改的标题';
    innerTampered['countdowns.json'] = Uint8List.fromList(
      utf8.encode(jsonEncode(json)),
    );
    _updateChecksums(innerTampered);
    final innerError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(innerTampered)),
    );
    expect(innerError.message, contains('events 完整性摘要校验失败'));
  });

  test('JSON 或清单损坏时给出明确错误', () async {
    final env = createEnvironment('corrupt-json');
    final exported = await env.service.exportBackup(const <CountdownEvent>[]);
    final files = _unzip(exported.bytes);

    final badCountdowns = Map<String, Uint8List>.of(files);
    badCountdowns['countdowns.json'] = Uint8List.fromList(
      utf8.encode('{not valid json'),
    );
    _updateChecksums(badCountdowns);
    final countdownError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(badCountdowns)),
    );
    expect(countdownError.message, contains('事件数据'));

    final badManifest = Map<String, Uint8List>.of(files);
    badManifest['manifest.json'] = Uint8List.fromList(utf8.encode('[]'));
    final manifestError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(badManifest)),
    );
    expect(manifestError.message, contains('manifest.json 顶层必须是 JSON 对象'));

    final badChecksums = Map<String, Uint8List>.of(files);
    badChecksums['checksums.json'] = Uint8List.fromList(utf8.encode('{broken'));
    final checksumError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(badChecksums)),
    );
    expect(checksumError.message, contains('checksums.json 不是有效的 JSON'));

    final nonZipError = await _captureBackupError(
      () => env.service.parseArchive(
        Uint8List.fromList(utf8.encode('not a zip')),
      ),
    );
    expect(nonZipError.message, contains('不是有效的 .cdbak'));
  });

  test('不支持的完整备份格式版本会被拒绝', () async {
    final env = createEnvironment('unsupported-version');
    final exported = await env.service.exportBackup(const <CountdownEvent>[]);
    final files = _unzip(exported.bytes);
    final manifest = jsonDecode(
      utf8.decode(files['manifest.json']!),
    ) as Map<String, dynamic>;
    manifest['formatVersion'] = 2;
    files['manifest.json'] = Uint8List.fromList(
      utf8.encode(jsonEncode(manifest)),
    );
    final error = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(files)),
    );
    expect(error.message, contains('不支持的完整备份格式版本：2'));
  });

  test('ZIP 路径穿越会被拒绝', () async {
    final env = createEnvironment('zip-slip');
    final exported = await env.service.exportBackup(const <CountdownEvent>[]);
    final baseFiles = _unzip(exported.bytes);

    final traversal = Map<String, Uint8List>.of(baseFiles);
    traversal['../evil.txt'] = Uint8List.fromList(utf8.encode('evil'));
    final traversalError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(traversal)),
    );
    expect(traversalError.message, contains('不安全的文件路径'));

    final absolute = Map<String, Uint8List>.of(baseFiles);
    absolute['/etc/passwd'] = Uint8List.fromList(utf8.encode('evil'));
    final absoluteError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(absolute)),
    );
    expect(absoluteError.message, contains('不安全的文件路径'));

    final backslashFiles = Map<String, Uint8List>.of(baseFiles);
    backslashFiles['assets/covers/evil.png'] = Uint8List.fromList(_pngBytes);
    final backslashBytes = _replaceAsciiFilename(
      _zipFiles(backslashFiles),
      'assets/covers/evil.png',
      r'assets\covers\evil.png',
    );
    final backslashError = await _captureBackupError(
      () => env.service.parseArchive(backslashBytes),
    );
    expect(backslashError.message, contains('不安全的文件路径'));
  });

  test('ZIP 条目 CRC 不匹配会被拒绝', () async {
    final env = createEnvironment('zip-crc');
    final manifest = utf8.encode(
      jsonEncode(_manifestJson(eventCount: 0, coverCount: 0, audioCount: 0)),
    );
    final archive = Archive()
      ..add(
        ArchiveFile.bytes('manifest.json', manifest)
          ..compression = CompressionType.none,
      )
      ..add(
        ArchiveFile.bytes('countdowns.json', utf8.encode('{}'))
          ..compression = CompressionType.none,
      )
      ..add(
        ArchiveFile.bytes('checksums.json', utf8.encode('{}'))
          ..compression = CompressionType.none,
      );
    final bytes = ZipEncoder().encodeBytes(archive);
    final marker = utf8.encode('countdown-days-full-backup');
    var patched = false;
    for (var index = 0; index <= bytes.length - marker.length; index++) {
      var matched = true;
      for (var offset = 0; offset < marker.length; offset++) {
        if (bytes[index + offset] != marker[offset]) {
          matched = false;
          break;
        }
      }
      if (matched) {
        bytes[index + marker.length - 1] ^= 0x01;
        patched = true;
        break;
      }
    }
    expect(patched, isTrue);

    final error = await _captureBackupError(
      () => env.service.parseArchive(bytes),
    );
    expect(error.message, contains('CRC 校验失败'));
  });

  test('ZIP 声明解压大小虚假时在超限处中止解压', () async {
    final env = createEnvironment('zip-bomb');
    final bomb = Uint8List(maximumFullBackupCoverBytes + 1);
    final archive = Archive()
      ..add(ArchiveFile.bytes('assets/covers/bomb.png', bomb));
    final bytes = ZipEncoder().encodeBytes(archive);
    _patchEntryUncompressedSize(bytes, 'assets/covers/bomb.png', 1);

    final error = await _captureBackupError(
      () => env.service.parseArchive(bytes),
    );
    expect(error.message, contains('解压后超过大小限制'));
  });

  test('资源写入成功但 JSON 提交失败时回滚并保留原资源', () async {
    final env = createEnvironment('commit-failure');
    final oldCover = await env.coverStore.save(
      eventId: 'old-event',
      bytes: _pngBytes,
      extension: 'png',
    );
    final oldSound = await env.audioStore.save(
      eventId: 'old-event',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final oldEvent = _event(
      'old-event',
      title: '原有事件',
      coverImagePath: oldCover,
      soundPath: oldSound,
    );
    await env.repository.save(<CountdownEvent>[oldEvent]);

    final source = createEnvironment('commit-failure-source');
    final newCover = await source.coverStore.save(
      eventId: 'new-event',
      bytes: _pngBytes,
      extension: 'png',
    );
    final newSound = await source.audioStore.save(
      eventId: 'new-event',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event(
        'new-event',
        title: '新事件',
        coverImagePath: newCover,
        soundPath: newSound,
      ),
    ]);

    final failingRepository = _FailingSaveRepository(env.repository);
    final error = await _captureBackupError(
      () => env.service.importArchive(
        repository: failingRepository,
        bytes: exported.bytes,
        existing: <CountdownEvent>[oldEvent],
        mode: CountdownImportMode.replace,
      ),
    );
    expect(error.failureState, FullBackupFailureState.rolledBack);

    final restored = (await env.repository.load())!.single;
    expect(restored.id, 'old-event');
    expect(restored.title, '原有事件');
    expect(await File(oldCover).exists(), isTrue);
    expect(await File(oldCover).readAsBytes(), _pngBytes);
    expect(await File(oldSound).exists(), isTrue);
    expect(await File(oldSound).readAsBytes(), _mp3Bytes);
    expect(env.repository.snapshotCount, 1);

    final coversDir = Directory(
      '${env.workspacePath}${Platform.pathSeparator}covers',
    );
    final soundsDir = Directory(
      '${env.workspacePath}${Platform.pathSeparator}sounds',
    );
    expect(await _fileNames(coversDir), <String>['old-event.png']);
    expect(await _fileNames(soundsDir), <String>['old-event.mp3']);
    expect(env.journalFile.existsSync(), isFalse);
    expect(await _stagingEntries(env), isEmpty);
  });

  test('JSON 提交成功但旧资源清理失败时保留警告并完成导入', () async {
    final env = createEnvironment('cleanup-failure');
    final oldCover = await env.coverStore.save(
      eventId: 'old-event',
      bytes: _pngBytes,
      extension: 'png',
    );
    final oldEvent = _event(
      'old-event',
      title: '旧事件',
      coverImagePath: oldCover,
    );
    await env.repository.save(<CountdownEvent>[oldEvent]);

    final source = createEnvironment('cleanup-failure-source');
    final newCover = await source.coverStore.save(
      eventId: 'new-event',
      bytes: _pngBytes,
      extension: 'jpg',
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event('new-event', title: '新事件', coverImagePath: newCover),
    ]);

    final failingCoverStore = _FailingDeleteCoverStore(
      env.coverStore,
      failPath: oldCover,
    );
    final service = FullBackupService(
      directoryProvider: () async => env.root,
      coverImageStore: failingCoverStore,
      audioFileStore: env.audioStore,
      clock: () => DateTime(2026, 12, 27, 11),
    );
    final outcome = await service.importArchive(
      repository: env.repository,
      bytes: exported.bytes,
      existing: <CountdownEvent>[oldEvent],
      mode: CountdownImportMode.replace,
    );
    expect(outcome.importedCount, 1);
    expect(outcome.totalCount, 1);
    expect(outcome.cleanupWarnings, isNotEmpty);
    expect(outcome.cleanupWarnings.first, contains('旧封面清理失败'));
    final restored = (await env.repository.load())!.single;
    expect(restored.id, 'new-event');
    expect(await File(restored.coverImagePath!).readAsBytes(), _pngBytes);
    expect(await File(oldCover).exists(), isTrue);
    expect(env.journalFile.existsSync(), isFalse);
    expect(await _stagingEntries(env), isEmpty);
  });

  test('导入中途异常退出后启动恢复会回滚并保留原始资源', () async {
    final env = createEnvironment('crash-recovery');
    final oldCover = await env.coverStore.save(
      eventId: 'crash-old',
      bytes: _pngBytes,
      extension: 'png',
    );
    final oldSound = await env.audioStore.save(
      eventId: 'crash-old',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final oldEvent = _event(
      'crash-old',
      title: '崩溃前事件',
      coverImagePath: oldCover,
      soundPath: oldSound,
    );
    await env.repository.save(<CountdownEvent>[oldEvent]);

    final source = createEnvironment('crash-source');
    final newCover = await source.coverStore.save(
      eventId: 'crash-new',
      bytes: _pngBytes,
      extension: 'jpg',
    );
    final newSound = await source.audioStore.save(
      eventId: 'crash-new',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event(
        'crash-new',
        title: '崩溃后新事件',
        coverImagePath: newCover,
        soundPath: newSound,
      ),
    ]);

    final blockingRepository = _BlockingSaveRepository(env.repository);
    final importFuture = env.service.importArchive(
      repository: blockingRepository,
      bytes: exported.bytes,
      existing: <CountdownEvent>[oldEvent],
      mode: CountdownImportMode.replace,
    );
    final importExpectation = expectLater(
      importFuture,
      throwsA(isA<FullBackupException>()),
    );
    await blockingRepository.saveStarted.future.timeout(
      const Duration(seconds: 5),
    );

    expect(env.journalFile.existsSync(), isTrue);
    final journal =
        jsonDecode(env.journalFile.readAsStringSync()) as Map<String, dynamic>;
    final plannedPaths = (journal['plannedResources']! as List<dynamic>)
        .map((item) => (item as Map<String, dynamic>)['path']! as String)
        .toList(growable: false);
    expect(plannedPaths.length, 2);
    for (final path in plannedPaths) {
      expect(File(path).existsSync(), isTrue);
    }
    expect((await env.repository.load())!.single.id, 'crash-old');

    // Simulate the next app startup recovering the interrupted transaction.
    final recovery = await env.service.recoverInterruptedImport(
      repository: env.repository,
    );
    expect(recovery.handled, isTrue);
    expect(recovery.rolledBack, isTrue);
    expect(recovery.restoredEventCount, 1);
    expect(env.journalFile.existsSync(), isFalse);
    expect(await _stagingEntries(env), isEmpty);
    for (final path in plannedPaths) {
      expect(File(path).existsSync(), isFalse);
    }
    final restored = (await env.repository.load())!.single;
    expect(restored.id, 'crash-old');
    expect(restored.title, '崩溃前事件');
    expect(await File(oldCover).exists(), isTrue);
    expect(await File(oldCover).readAsBytes(), _pngBytes);
    expect(await File(oldSound).exists(), isTrue);
    expect(await File(oldSound).readAsBytes(), _mp3Bytes);

    blockingRepository.failBlockedSave();
    await importExpectation;
    expect((await env.repository.load())!.single.id, 'crash-old');
    expect(await File(oldCover).exists(), isTrue);
  });

  test('损坏的恢复日志会暂停操作且不修改任何数据', () async {
    final env = createEnvironment('bad-journal');
    final oldCover = await env.coverStore.save(
      eventId: 'journal-old',
      bytes: _pngBytes,
      extension: 'png',
    );
    final oldEvent = _event('journal-old', coverImagePath: oldCover);
    await env.repository.save(<CountdownEvent>[oldEvent]);
    env.journalFile.parent.createSync(recursive: true);
    env.journalFile.writeAsStringSync('{not valid journal');

    final error = await _captureBackupError(
      () => env.service.recoverInterruptedImport(repository: env.repository),
    );
    expect(error.message, contains('恢复日志'));
    expect(env.journalFile.existsSync(), isTrue);
    expect((await env.repository.load())!.single.id, 'journal-old');
    expect(await File(oldCover).exists(), isTrue);
  });

  test('完整备份导入会预校验字段并拒绝非法日期', () async {
    final env = createEnvironment('invalid-archive-field');
    final badEvent = _event('bad-date', title: '坏日期');
    final rawEvents = <Object>[
      <String, Object>{
        ...badEvent.toJson(),
        'targetAt': '2026-02-30T00:00:00.000',
      },
    ];
    final countdownsBytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode(<String, Object>{
          'schemaVersion': 2,
          'integrity': <String, Object>{
            'algorithm': 'sha256',
            'digest': _sha256Hex(utf8.encode(_canonicalJson(rawEvents))),
          },
          'events': rawEvents,
        }),
      ),
    );
    final bytes = _zipBackup(
      manifest: _manifestJson(eventCount: 1, coverCount: 0, audioCount: 0),
      countdownsBytes: countdownsBytes,
      covers: const <String, List<int>>{},
      audio: const <String, List<int>>{},
      eventDigest: _sha256Hex(countdownsBytes),
    );
    final error = await _captureBackupError(
      () => env.service.parseArchive(bytes),
    );
    expect(error.message, contains('日期格式无效'));
  });

  test('准备阶段暂存失败会清理暂存目录且不修改现有数据', () async {
    final env = createEnvironment('staging-failure');
    final existingEvent = _event('existing', title: '保留事件');
    await env.repository.save(<CountdownEvent>[existingEvent]);

    final oversizedFileName = '${'a' * 300}.png';
    final archiveCoverPath = 'assets/covers/$oversizedFileName';
    final incoming = _event(
      'incoming',
      title: '无法写入暂存的事件',
      coverImagePath: archiveCoverPath,
    );
    final countdownsBytes = _encodeV2Events(<CountdownEvent>[incoming]);
    final bytes = _zipBackup(
      manifest: _manifestJson(eventCount: 1, coverCount: 1, audioCount: 0),
      countdownsBytes: countdownsBytes,
      covers: <String, List<int>>{archiveCoverPath: _pngBytes},
      audio: const <String, List<int>>{},
      eventDigest: _sha256Hex(countdownsBytes),
    );

    final error = await _captureBackupError(
      () => env.service.importArchive(
        repository: env.repository,
        bytes: bytes,
        existing: <CountdownEvent>[existingEvent],
        mode: CountdownImportMode.replace,
      ),
    );

    expect(error.message, contains('无法将完整备份资源写入暂存区'));
    final stagingRoot = Directory(
      '${env.workspacePath}${Platform.pathSeparator}staging',
    );
    final stagingEntries = await stagingRoot.exists()
        ? await stagingRoot.list().toList()
        : const <FileSystemEntity>[];
    expect(stagingEntries, isEmpty);
    expect(await env.journalFile.exists(), isFalse);
    final stored = await env.repository.load();
    expect(stored, hasLength(1));
    expect(stored!.single.id, 'existing');
  });
}

class _FullBackupTestEnvironment {
  _FullBackupTestEnvironment({
    required this.root,
    required DateTime Function() clock,
  }) : coverStore = FileCoverImageStore(directoryProvider: () async => root),
       audioStore = FileAudioFileStore(directoryProvider: () async => root),
       repository = _CountingBackupSnapshotRepository(
         JsonFileCountdownRepository(
           directoryProvider: () async => root,
           clock: clock,
         ),
       ) {
    service = FullBackupService(
      directoryProvider: () async => root,
      coverImageStore: coverStore,
      audioFileStore: audioStore,
      clock: clock,
    );
  }

  final Directory root;
  final FileCoverImageStore coverStore;
  final FileAudioFileStore audioStore;
  final _CountingBackupSnapshotRepository repository;
  late final FullBackupService service;

  String get workspacePath =>
      '${root.path}${Platform.pathSeparator}countdown_days';

  File get journalFile => File(
    '$workspacePath${Platform.pathSeparator}backups'
    '${Platform.pathSeparator}full-import-journal.json',
  );

  bool existingPreImportSnapshot() {
    final directory = Directory(
      '$workspacePath${Platform.pathSeparator}backups',
    );
    if (!directory.existsSync()) {
      return false;
    }
    return directory.listSync().whereType<File>().any(
      (file) => file.uri.pathSegments.last.startsWith('pre-full-import-'),
    );
  }
}

class _CountingBackupSnapshotRepository implements CountdownRepository {
  _CountingBackupSnapshotRepository(this._inner);

  final JsonFileCountdownRepository _inner;
  int snapshotCount = 0;

  @override
  Future<List<CountdownEvent>?> load() => _inner.load();

  @override
  Future<void> save(List<CountdownEvent> events) => _inner.save(events);

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) async {
    snapshotCount += 1;
    return _inner.createBackupSnapshot(events, reason: reason);
  }
}

class _FailingSaveRepository implements CountdownRepository {
  _FailingSaveRepository(this._inner);

  final CountdownRepository _inner;
  bool _failNextSave = true;

  @override
  Future<List<CountdownEvent>?> load() => _inner.load();

  @override
  Future<void> save(List<CountdownEvent> events) async {
    if (_failNextSave) {
      _failNextSave = false;
      throw StateError('simulated JSON commit failure');
    }
    await _inner.save(events);
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) {
    return _inner.createBackupSnapshot(events, reason: reason);
  }
}

class _BlockingSaveRepository implements CountdownRepository {
  _BlockingSaveRepository(this._inner);

  final CountdownRepository _inner;
  final Completer<void> saveStarted = Completer<void>();
  final Completer<void> _gate = Completer<void>();
  bool _blockNextSave = true;

  @override
  Future<List<CountdownEvent>?> load() => _inner.load();

  @override
  Future<void> save(List<CountdownEvent> events) async {
    if (_blockNextSave) {
      _blockNextSave = false;
      saveStarted.complete();
      await _gate.future;
    }
    await _inner.save(events);
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) {
    return _inner.createBackupSnapshot(events, reason: reason);
  }

  void failBlockedSave() {
    if (!_gate.isCompleted) {
      _gate.completeError(StateError('simulated process interruption'));
    }
  }
}

class _FailingDeleteCoverStore implements CoverImageStore {
  _FailingDeleteCoverStore(this._inner, {required this.failPath});

  final CoverImageStore _inner;
  final String failPath;

  @override
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) {
    return _inner.save(eventId: eventId, bytes: bytes, extension: extension);
  }

  @override
  Future<void> delete(String path) {
    if (path == failPath) {
      throw StateError('simulated cleanup failure');
    }
    return _inner.delete(path);
  }
}

CountdownEvent _event(
  String id, {
  String? title,
  String? coverImagePath,
  String? soundPath,
  String? soundName,
}) {
  return CountdownEvent(
    id: id,
    title: title ?? '事件 $id',
    targetAt: DateTime.utc(2027, 5, 1, 8),
    allDay: false,
    repeatRule: RepeatRule.none,
    emoji: '🎯',
    colorValue: 0xFF6750A4,
    isPinned: false,
    note: '测试事件',
    createdAt: DateTime.utc(2026, 12, 1, 9),
    coverImagePath: coverImagePath,
    soundPath: soundPath,
    soundName: soundName,
  );
}

Uint8List _encodeV2Events(List<CountdownEvent> events) {
  final rawEvents = events.map((event) => event.toJson()).toList();
  final digest = _sha256Hex(
    Uint8List.fromList(
      utf8.encode(
        // Use the codec's canonical digest implementation through its public
        // digestFor helper to keep the test independent of formatting.
        (() {
          final codec = {'schemaVersion': 2, 'events': rawEvents};
          // Canonical JSON with sorted keys is equivalent to encoding via the
          // store codec; construct directly to avoid private access.
          return _canonicalJson(codec['events']);
        })(),
      ),
    ),
  );
  return Uint8List.fromList(
    utf8.encode(
      jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'integrity': <String, Object>{'algorithm': 'sha256', 'digest': digest},
        'events': rawEvents,
      }),
    ),
  );
}

String _canonicalJson(Object? value) {
  if (value == null || value is num || value is bool || value is String) {
    return jsonEncode(value);
  }
  if (value is List) {
    return '[${value.map(_canonicalJson).join(',')}]';
  }
  if (value is Map) {
    final entries =
        value.entries
            .map(
              (entry) =>
                  MapEntry<String, Object?>(entry.key.toString(), entry.value),
            )
            .toList(growable: false)
          ..sort((left, right) => left.key.compareTo(right.key));
    return '{${entries.map((entry) => '${jsonEncode(entry.key)}:${_canonicalJson(entry.value)}').join(',')}}';
  }
  throw ArgumentError('unsupported JSON value');
}

Map<String, Object> _manifestJson({
  required int eventCount,
  required int coverCount,
  required int audioCount,
}) {
  return <String, Object>{
    'format': fullBackupFormat,
    'formatVersion': 1,
    'appName': fullBackupAppName,
    'createdAt': '2026-12-27T02:00:00.000Z',
    'eventCount': eventCount,
    'coverCount': coverCount,
    'audioCount': audioCount,
  };
}

Uint8List _zipBackup({
  required Map<String, Object> manifest,
  required Uint8List countdownsBytes,
  required Map<String, List<int>> covers,
  required Map<String, List<int>> audio,
  required String eventDigest,
}) {
  final checksums = <String, Object>{
    'algorithm': 'sha256',
    'eventData': <String, Object>{
      'path': 'countdowns.json',
      'digest': eventDigest,
    },
    'covers': covers.entries
        .map(
          (entry) => <String, Object>{
            'path': entry.key,
            'digest': _sha256Hex(entry.value),
          },
        )
        .toList(growable: false),
    'audio': audio.entries
        .map(
          (entry) => <String, Object>{
            'path': entry.key,
            'digest': _sha256Hex(entry.value),
          },
        )
        .toList(growable: false),
  };
  final archive = Archive();
  archive.add(
    ArchiveFile.bytes('manifest.json', utf8.encode(jsonEncode(manifest))),
  );
  archive.add(ArchiveFile.bytes('countdowns.json', countdownsBytes));
  archive.add(
    ArchiveFile.bytes('checksums.json', utf8.encode(jsonEncode(checksums))),
  );
  for (final entry in covers.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  for (final entry in audio.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

Map<String, Uint8List> _unzip(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  return <String, Uint8List>{
    for (final file in archive)
      if (file.isFile) file.name: Uint8List.fromList(file.content),
  };
}

void _patchEntryUncompressedSize(Uint8List zip, String name, int newSize) {
  final target = utf8.encode(name);
  final data = ByteData.sublistView(zip);
  var patched = 0;
  for (var index = 0; index + 46 <= zip.length; index++) {
    final signature = data.getUint32(index, Endian.little);
    final int nameLengthOffset;
    final int nameStartOffset;
    final int sizeOffset;
    if (signature == 0x04034b50) {
      nameLengthOffset = 26;
      nameStartOffset = 30;
      sizeOffset = 22;
    } else if (signature == 0x02014b50) {
      nameLengthOffset = 28;
      nameStartOffset = 46;
      sizeOffset = 24;
    } else {
      continue;
    }
    final nameLength = data.getUint16(index + nameLengthOffset, Endian.little);
    final nameStart = index + nameStartOffset;
    if (nameStart + nameLength > zip.length || nameLength != target.length) {
      continue;
    }
    var matched = true;
    for (var offset = 0; offset < target.length; offset++) {
      if (zip[nameStart + offset] != target[offset]) {
        matched = false;
        break;
      }
    }
    if (!matched) {
      continue;
    }
    data.setUint32(index + sizeOffset, newSize, Endian.little);
    patched += 1;
  }
  if (patched < 2) {
    throw StateError('Expected local and central ZIP headers for $name');
  }
}

Uint8List _replaceAsciiFilename(Uint8List bytes, String from, String to) {
  final source = utf8.encode(from);
  final replacement = utf8.encode(to);
  assert(source.length == replacement.length);
  final result = Uint8List.fromList(bytes);
  for (var index = 0; index <= result.length - source.length; index++) {
    var matched = true;
    for (var offset = 0; offset < source.length; offset++) {
      if (result[index + offset] != source[offset]) {
        matched = false;
        break;
      }
    }
    if (!matched) {
      continue;
    }
    for (var offset = 0; offset < replacement.length; offset++) {
      result[index + offset] = replacement[offset];
    }
  }
  return result;
}

Uint8List _zipFiles(Map<String, Uint8List> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  return ZipEncoder().encodeBytes(archive);
}

void _updateChecksums(Map<String, Uint8List> files) {
  final checksums =
      jsonDecode(utf8.decode(files['checksums.json']!)) as Map<String, dynamic>;
  final eventData = checksums['eventData']! as Map<String, dynamic>;
  eventData['digest'] = _sha256Hex(files['countdowns.json']!);
  for (final key in <String>['covers', 'audio']) {
    final items = checksums[key]! as List<dynamic>;
    for (final item in items) {
      final map = item as Map<String, dynamic>;
      final path = map['path']! as String;
      map['digest'] = _sha256Hex(files[path]!);
    }
  }
  files['checksums.json'] = Uint8List.fromList(
    utf8.encode(jsonEncode(checksums)),
  );
}

String _sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

Future<List<String>> _fileNames(Directory directory) async {
  if (!await directory.exists()) {
    return const <String>[];
  }
  final entities = await directory.list().toList();
  final names = entities
      .whereType<File>()
      .map((entity) => entity.uri.pathSegments.last)
      .toList();
  names.sort();
  return names;
}

Future<List<String>> _stagingEntries(_FullBackupTestEnvironment env) async {
  final staging = Directory(
    '${env.workspacePath}${Platform.pathSeparator}staging',
  );
  if (!await staging.exists()) {
    return const <String>[];
  }
  final entries = await staging.list().toList();
  return entries.map((entity) => entity.path).toList();
}

Future<FullBackupException> _captureBackupError(
  FutureOr<Object?> Function() action,
) async {
  try {
    await action();
  } on FullBackupException catch (error) {
    return error;
  }
  fail('Expected FullBackupException to be thrown.');
}
