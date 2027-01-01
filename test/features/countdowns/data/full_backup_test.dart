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
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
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
    expect(exported.manifest.formatVersion, fullBackupFormatVersion);
    expect(exported.manifest.formatVersion, 2);
    expect(exported.manifest.appVersion, isNotEmpty);
    expect(exported.manifest.eventCount, 1);
    expect(exported.manifest.coverCount, 1);
    expect(exported.manifest.audioCount, 1);
    expect(
      exported.manifest.dataFiles.map((entry) => entry.role).toSet(),
      <String>{'events', 'pet', 'settings'},
    );
    expect(
      exported.manifest.resourceFiles.map((entry) => entry.role).toSet(),
      <String>{'cover', 'audio'},
    );
    expect(
      exported.manifest.dataFiles.every(
        (entry) =>
            entry.required &&
            entry.byteSize > 0 &&
            RegExp(r'^[0-9a-f]{64}$').hasMatch(entry.sha256),
      ),
      isTrue,
    );
    expect(
      exported.manifest.references.any(
        (ref) => ref.from == 'event:event-a' && ref.type == 'event_cover',
      ),
      isTrue,
    );
    expect(
      exported.manifest.references.any(
        (ref) => ref.from == 'event:event-a' && ref.type == 'event_sound',
      ),
      isTrue,
    );
    expect(exported.manifest.moduleRevisions.keys, contains('events'));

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
    expect(outcome.formatVersion, fullBackupFormatVersion);
    expect(outcome.restoredPet, isTrue);
    expect(outcome.restoredSettings, isTrue);
    expect(outcome.restoredBackground, isFalse);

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
            // 保持相同字节长度，只破坏 SHA-256 摘要。
            .replaceFirst('digest-event', 'tampered-evt'),
      ),
    );
    expect(
      tamperedCountdowns['countdowns.json']!.length,
      files['countdowns.json']!.length,
    );
    final eventError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(tamperedCountdowns)),
    );
    expect(
      eventError.message,
      contains('文件 SHA-256 与 manifest.json 不一致：countdowns.json'),
    );

    final tamperedCover = Map<String, Uint8List>.of(files);
    final coverName = tamperedCover.keys.firstWhere(
      (name) => name.startsWith('assets/covers/'),
    );
    tamperedCover[coverName] = Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6]);
    final coverError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(tamperedCover)),
    );
    expect(
      coverError.message,
      contains('文件 SHA-256 与 manifest.json 不一致：$coverName'),
    );

    final tamperedAudio = Map<String, Uint8List>.of(files);
    final audioName = tamperedAudio.keys.firstWhere(
      (name) => name.startsWith('assets/audio/'),
    );
    tamperedAudio[audioName] = Uint8List.fromList(<int>[9, 9, 9, 9, 9]);
    final audioError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(tamperedAudio)),
    );
    expect(
      audioError.message,
      contains('文件 SHA-256 与 manifest.json 不一致：$audioName'),
    );

    final tamperedSize = Map<String, Uint8List>.of(files);
    tamperedSize[fullBackupPetFileName] = Uint8List.fromList(
      utf8.encode('${utf8.decode(files[fullBackupPetFileName]!)} '),
    );
    final sizeError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(tamperedSize)),
    );
    expect(
      sizeError.message,
      contains('文件大小与 manifest.json 不一致：$fullBackupPetFileName'),
    );

    final innerTampered = Map<String, Uint8List>.of(files);
    final json = jsonDecode(
      utf8.decode(files['countdowns.json']!),
    ) as Map<String, dynamic>;
    final events = json['events']! as List<dynamic>;
    (events.single as Map<String, dynamic>)['title'] = '被修改的标题';
    innerTampered['countdowns.json'] = Uint8List.fromList(
      utf8.encode(jsonEncode(json)),
    );
    _updateManifestV2(innerTampered);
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
    _updateManifestV2(badCountdowns);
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

    final badPet = Map<String, Uint8List>.of(files);
    badPet[fullBackupPetFileName] = Uint8List.fromList(utf8.encode('{broken'));
    _updateManifestV2(badPet);
    final petError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(badPet)),
    );
    expect(petError.message, contains('宠物存档无效'));

    final badSettings = Map<String, Uint8List>.of(files);
    badSettings[fullBackupSettingsFileName] = Uint8List.fromList(
      utf8.encode('{broken'),
    );
    _updateManifestV2(badSettings);
    final settingsError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(badSettings)),
    );
    expect(
      settingsError.message,
      contains('$fullBackupSettingsFileName 不是有效的 JSON'),
    );

    final missingListedFile = Map<String, Uint8List>.of(files);
    missingListedFile.remove(fullBackupPetFileName);
    final missingError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(missingListedFile)),
    );
    expect(missingError.message, contains('完整备份缺少必要文件'));

    final nonZipError = await _captureBackupError(
      () => env.service.parseArchive(
        Uint8List.fromList(utf8.encode('not a zip')),
      ),
    );
    expect(nonZipError.message, contains('不是有效的 .cdbak'));
  });

  test('宠物存档的非整数 schemaVersion 在导出与解析时都被拒绝', () async {
    final exportEnv = createEnvironment('non-int-pet-export');
    final exportPetFile = File(
      '${exportEnv.workspacePath}${Platform.pathSeparator}'
      '$fullBackupPetFileName',
    );
    exportPetFile.parent.createSync(recursive: true);
    final exportPetPayload = Map<String, Object>.from(
      PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
    )..['schemaVersion'] = '99';
    exportPetFile.writeAsStringSync(jsonEncode(exportPetPayload));
    final exportError = await _captureBackupError(
      () => exportEnv.service.exportBackup(const <CountdownEvent>[]),
    );
    expect(exportError.message, contains('宠物存档无法解析'));
    expect(exportError.message, contains('unsupported pet schema version'));

    final parseEnv = createEnvironment('non-int-pet-parse');
    final exported = await parseEnv.service.exportBackup(
      const <CountdownEvent>[],
    );
    final files = _unzip(exported.bytes);
    final petJson = jsonDecode(
      utf8.decode(files[fullBackupPetFileName]!),
    ) as Map<String, dynamic>;
    petJson['schemaVersion'] = '99';
    files[fullBackupPetFileName] = Uint8List.fromList(
      utf8.encode(jsonEncode(petJson)),
    );
    _updateManifestV2(files);
    final parseError = await _captureBackupError(
      () => parseEnv.service.parseArchive(_zipFiles(files)),
    );
    expect(parseError.message, contains('宠物存档无效'));
    expect(parseError.message, contains('unsupported pet schema version'));
  });

  test('不支持的完整备份格式版本会被拒绝', () async {
    final env = createEnvironment('unsupported-version');
    final exported = await env.service.exportBackup(const <CountdownEvent>[]);
    final files = _unzip(exported.bytes);
    final manifest = jsonDecode(
      utf8.decode(files['manifest.json']!),
    ) as Map<String, dynamic>;
    manifest['formatVersion'] = 3;
    files['manifest.json'] = Uint8List.fromList(
      utf8.encode(jsonEncode(manifest)),
    );
    final error = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(files)),
    );
    expect(error.message, contains('不支持的完整备份格式版本：3'));
    expect(error.message, contains('当前支持 1 和 2'));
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

  test('ZIP 符号链接条目会被拒绝', () async {
    final env = createEnvironment('zip-symlink');
    final archive = Archive()
      ..add(
        ArchiveFile.bytes(
          'manifest.json',
          utf8.encode(
            jsonEncode(
              _manifestJson(eventCount: 0, coverCount: 0, audioCount: 0),
            ),
          ),
        ),
      )
      ..add(ArchiveFile.bytes('countdowns.json', utf8.encode('{}')))
      ..add(ArchiveFile.bytes('checksums.json', utf8.encode('{}')))
      ..add(ArchiveFile.symlink('assets/covers/link.png', 'manifest.json'));
    final bytes = ZipEncoder().encodeBytes(archive);

    final error = await _captureBackupError(
      () => env.service.parseArchive(bytes),
    );
    expect(error.message, contains('符号链接'));
  });

  test('ZIP 多个条目声明的总解压大小超限会在解压前被拒绝', () async {
    final env = createEnvironment('zip-total-declared');
    final archive = Archive()
      ..add(
        ArchiveFile.bytes(
          'manifest.json',
          utf8.encode(
            jsonEncode(
              _manifestJson(eventCount: 0, coverCount: 0, audioCount: 0),
            ),
          ),
        ),
      )
      ..add(ArchiveFile.bytes('countdowns.json', utf8.encode('{}')))
      ..add(ArchiveFile.bytes('checksums.json', utf8.encode('{}')));
    final entryNames = <String>[
      for (var index = 0; index < 11; index++) 'assets/audio/track_$index.mp3',
    ];
    for (final name in entryNames) {
      archive.add(ArchiveFile.bytes(name, const <int>[1]));
    }
    final bytes = ZipEncoder().encodeBytes(archive);
    for (final name in entryNames) {
      _patchEntryUncompressedSize(bytes, name, maximumFullBackupAudioBytes);
    }

    final error = await _captureBackupError(
      () => env.service.parseArchive(bytes),
    );
    expect(error.message, contains('总大小超过上限'));
  });

  test('ZIP 截断、随机字节、重复条目、条目数超限和声明超大文件均被拒绝', () async {
    final env = createEnvironment('zip-faults');
    final valid = _zipBackup(
      manifest: _manifestJson(eventCount: 0, coverCount: 0, audioCount: 0),
      countdownsBytes: _encodeV2Events(const <CountdownEvent>[]),
      covers: const <String, List<int>>{},
      audio: const <String, List<int>>{},
      eventDigest: _sha256Hex(_encodeV2Events(const <CountdownEvent>[])),
    );
    final truncated = Uint8List.fromList(valid.sublist(0, valid.length ~/ 2));
    expect(
      (await _captureBackupError(() => env.service.parseArchive(truncated)))
          .message,
      contains('不是有效的 .cdbak'),
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(Uint8List.fromList(<int>[0, 1, 2, 3])),
      )).message,
      contains('不是有效的 .cdbak'),
    );

    final duplicate = _zipFiles(<String, Uint8List>{
      'manifest.json': Uint8List.fromList(
        utf8.encode(
          jsonEncode(
            _manifestJson(eventCount: 0, coverCount: 2, audioCount: 0),
          ),
        ),
      ),
      'countdowns.json': _encodeV2Events(const <CountdownEvent>[]),
      'checksums.json': Uint8List.fromList(utf8.encode('{}')),
      'assets/covers/a.png': Uint8List.fromList(<int>[1]),
      'assets/covers/b.png': Uint8List.fromList(<int>[2]),
    });
    final duplicateBytes = _replaceAsciiFilename(
      duplicate,
      'assets/covers/b.png',
      'assets/covers/a.png',
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(duplicateBytes),
      )).message,
      contains('重复的文件条目'),
    );

    final tooMany = Archive();
    for (var index = 0; index <= maximumFullBackupEntries; index++) {
      tooMany.add(ArchiveFile.bytes('extra-$index.txt', const <int>[]));
    }
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(ZipEncoder().encodeBytes(tooMany)),
      )).message,
      contains('条目数量超过上限'),
    );

    final oversized = Archive()
      ..add(
        ArchiveFile.bytes(
          'assets/covers/oversized.png',
          Uint8List(maximumFullBackupCoverBytes + 1),
        ),
      );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(ZipEncoder().encodeBytes(oversized)),
      )).message,
      contains('超过大小限制'),
    );
  });

  test('ZIP 中央目录越界、过大、声明条目不符或 ZIP64 在解析前被拒绝', () async {
    final env = createEnvironment('zip-central-directory');
    final valid = _zipBackup(
      manifest: _manifestJson(eventCount: 0, coverCount: 0, audioCount: 0),
      countdownsBytes: _encodeV2Events(const <CountdownEvent>[]),
      covers: const <String, List<int>>{},
      audio: const <String, List<int>>{},
      eventDigest: _sha256Hex(_encodeV2Events(const <CountdownEvent>[])),
    );
    Uint8List patch(void Function(Uint8List bytes, int eocd) mutate) {
      final copy = Uint8List.fromList(valid);
      final eocd = _findEocd(copy);
      mutate(copy, eocd);
      return copy;
    }

    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(
          patch((bytes, eocd) {
            _writeUint32(bytes, eocd + 16, bytes.length + 100);
          }),
        ),
      )).message,
      contains('中央目录偏移或大小越界'),
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(
          patch((bytes, eocd) {
            _writeUint32(
              bytes,
              eocd + 12,
              maximumFullBackupCentralDirectoryBytes + 1,
            );
          }),
        ),
      )).message,
      contains('中央目录过大'),
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(
          patch((bytes, eocd) {
            _writeUint16(bytes, eocd + 8, maximumFullBackupEntries + 1);
            _writeUint16(bytes, eocd + 10, maximumFullBackupEntries + 1);
          }),
        ),
      )).message,
      contains('条目数量超过上限'),
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(
          patch((bytes, eocd) {
            _writeUint16(bytes, eocd + 8, 1);
          }),
        ),
      )).message,
      contains('分卷 ZIP 或中央目录记录不一致'),
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(
          patch((bytes, eocd) {
            _writeUint16(bytes, eocd + 8, 0xffff);
            _writeUint16(bytes, eocd + 10, 0xffff);
          }),
        ),
      )).message,
      contains('ZIP64'),
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(
          patch((bytes, eocd) {
            _writeUint32(bytes, eocd + 12, 1);
          }),
        ),
      )).message,
      contains('中央目录大小与条目数量不一致'),
    );
    expect(
      (await _captureBackupError(
        () => env.service.parseArchive(
          patch((bytes, eocd) {
            _writeUint16(bytes, eocd + 8, 2);
            _writeUint16(bytes, eocd + 10, 2);
          }),
        ),
      )).message,
      contains('中央目录条目数量与目录结束记录不一致'),
    );
  });

  test('事务日志写入失败时拒绝导入且不修改旧数据、资源和暂存目录', () async {
    DateTime clock() => DateTime.utc(2026, 12, 27, 10, 20, 30);
    final source = createEnvironment('journal-source', clock: clock);
    final sourceCover = await source.coverStore.save(
      eventId: 'event-a',
      bytes: _pngBytes,
      extension: 'png',
    );
    final sourceSound = await source.audioStore.save(
      eventId: 'event-a',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final sourceWorkspace = Directory(source.workspacePath)
      ..createSync(recursive: true);
    final sourceBackgrounds = Directory(
      '${sourceWorkspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final sourceBackground = File(
      '${sourceBackgrounds.path}${Platform.pathSeparator}'
      'custom-background.png',
    )..writeAsBytesSync(const <int>[0x89, 0x50, 0x4E, 0x47, 1, 2]);
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}$fullBackupPetFileName',
    ).writeAsStringSync(
      jsonEncode(PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson()),
    );
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'backgroundPath': sourceBackground.path,
      }),
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event(
        'event-a',
        coverImagePath: sourceCover,
        soundPath: sourceSound,
        soundName: '礼花.mp3',
      ),
    ]);

    final env = createEnvironment('journal-failure');
    final oldCover = await env.coverStore.save(
      eventId: 'old-event',
      bytes: const <int>[9, 8, 7, 6],
      extension: 'png',
    );
    final oldEvent = _event('old-event', coverImagePath: oldCover);
    await env.repository.save(<CountdownEvent>[oldEvent]);
    final oldWorkspace = Directory(env.workspacePath)
      ..createSync(recursive: true);
    final oldSettingsFile =
        File(
          '${oldWorkspace.path}${Platform.pathSeparator}'
          '$fullBackupSettingsFileName',
        )..writeAsStringSync(
          jsonEncode(<String, Object>{'schemaVersion': 2, 'transparency': 0.4}),
        );
    final oldSettingsBytes = await oldSettingsFile.readAsBytes();
    final journalBlocker = Directory(env.journalFile.path);
    await journalBlocker.create(recursive: true);

    final error = await _captureBackupError(
      () => env.service.importArchive(
        repository: env.repository,
        bytes: exported.bytes,
        existing: <CountdownEvent>[oldEvent],
        mode: CountdownImportMode.replace,
      ),
    );

    expect(error.message, contains('无法写入完整备份事务日志'));
    expect(error.failureState, FullBackupFailureState.unchanged);
    final loaded = await env.repository.load();
    expect(loaded, isNotNull);
    expect(loaded!.map((event) => event.id), <String>['old-event']);
    expect(await File(oldCover).readAsBytes(), <int>[9, 8, 7, 6]);
    expect(await oldSettingsFile.readAsBytes(), oldSettingsBytes);
    expect(await _stagingEntries(env), isEmpty);
  });

  test('提交后回读不一致时回滚事件、资源以及 v2 模块文件', () async {
    DateTime clock() => DateTime.utc(2026, 12, 27, 10, 20, 30);
    final source = createEnvironment('postcommit-source', clock: clock);
    final sourceCover = await source.coverStore.save(
      eventId: 'event-a',
      bytes: _pngBytes,
      extension: 'png',
    );
    final sourceSound = await source.audioStore.save(
      eventId: 'event-a',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final sourceWorkspace = Directory(source.workspacePath)
      ..createSync(recursive: true);
    final sourceBackgrounds = Directory(
      '${sourceWorkspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final sourceBackground = File(
      '${sourceBackgrounds.path}${Platform.pathSeparator}'
      'custom-background.png',
    )..writeAsBytesSync(const <int>[0x89, 0x50, 0x4E, 0x47, 3, 4]);
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}$fullBackupPetFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        ...PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
        'coins': 9999,
      }),
    );
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'backgroundPath': sourceBackground.path,
        'transparency': 0.9,
      }),
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event(
        'event-a',
        coverImagePath: sourceCover,
        soundPath: sourceSound,
        soundName: '礼花.mp3',
      ),
    ]);

    final env = createEnvironment('postcommit-failure', clock: clock);
    final oldCover = await env.coverStore.save(
      eventId: 'old-event',
      bytes: const <int>[9, 8, 7, 6],
      extension: 'png',
    );
    final oldEvent = _event('old-event', coverImagePath: oldCover);
    final oldWorkspace = Directory(env.workspacePath)
      ..createSync(recursive: true);
    final oldBackgrounds = Directory(
      '${oldWorkspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final oldBackground = File(
      '${oldBackgrounds.path}${Platform.pathSeparator}'
      'custom-background.png',
    )..writeAsBytesSync(const <int>[0x89, 0x50, 0x4E, 0x47, 5, 6]);
    final oldPetFile =
        File(
          '${oldWorkspace.path}${Platform.pathSeparator}$fullBackupPetFileName',
        )..writeAsStringSync(
          jsonEncode(<String, Object>{
            ...PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
            'coins': 11,
          }),
        );
    final oldSettingsFile =
        File(
          '${oldWorkspace.path}${Platform.pathSeparator}'
          '$fullBackupSettingsFileName',
        )..writeAsStringSync(
          jsonEncode(<String, Object>{
            'schemaVersion': 2,
            'backgroundPath': oldBackground.path,
            'transparency': 0.4,
          }),
        );
    final oldPetBytes = await oldPetFile.readAsBytes();
    final oldSettingsBytes = await oldSettingsFile.readAsBytes();
    final oldBackgroundBytes = await oldBackground.readAsBytes();
    await env.repository.save(<CountdownEvent>[oldEvent]);
    final repository = _CorruptingReloadRepository(env.repository);
    repository.corruptNextLoad = true;

    final error = await _captureBackupError(
      () => env.service.importArchive(
        repository: repository,
        bytes: exported.bytes,
        existing: <CountdownEvent>[oldEvent],
        mode: CountdownImportMode.replace,
      ),
    );

    expect(error.message, contains('提交结果校验失败'));
    expect(error.failureState, FullBackupFailureState.rolledBack);
    final loaded = await env.repository.load();
    expect(loaded!.map((event) => event.id), <String>['old-event']);
    expect(await File(oldCover).readAsBytes(), <int>[9, 8, 7, 6]);
    expect(await oldPetFile.readAsBytes(), oldPetBytes);
    expect(await oldSettingsFile.readAsBytes(), oldSettingsBytes);
    expect(await oldBackground.readAsBytes(), oldBackgroundBytes);
    expect(
      await File(
        '${oldWorkspace.path}${Platform.pathSeparator}sounds'
        '${Platform.pathSeparator}event-a.mp3',
      ).exists(),
      isFalse,
    );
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

  test('v2 完整备份包含宠物、设置、背景与未引用音频并整体恢复', () async {
    DateTime clock() => DateTime.utc(2026, 12, 27, 10, 20, 30);
    final source = createEnvironment('v2-source', clock: clock);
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
    await source.audioStore.save(
      eventId: 'standalone-music',
      bytes: const <int>[0x49, 0x44, 0x33, 0x04, 0x00, 0x7F],
      extension: 'mp3',
    );
    final sourceWorkspace = Directory(source.workspacePath)
      ..createSync(recursive: true);
    final sourceBackgrounds = Directory(
      '${sourceWorkspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final sourceBackground = File(
      '${sourceBackgrounds.path}${Platform.pathSeparator}'
      'custom-background.png',
    )..writeAsBytesSync(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 1, 2]);
    final sourcePet = <String, Object>{
      ...PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
      'coins': 4321,
      'name': '团团',
    };
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupPetFileName',
    ).writeAsStringSync(jsonEncode(sourcePet));
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'themeMode': 'dark',
        'glassEnabled': true,
        'backgroundPath': sourceBackground.path,
      }),
    );

    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event(
        'event-a',
        title: '完整备份事件',
        coverImagePath: coverPath,
        soundPath: soundPath,
        soundName: '礼花.mp3',
      ),
    ]);
    final manifest = exported.manifest;
    expect(manifest.formatVersion, fullBackupFormatVersion);
    expect(manifest.dataFiles.map((entry) => entry.role), <String>[
      'events',
      'pet',
      'settings',
    ]);
    expect(manifest.coverCount, 1);
    expect(manifest.audioCount, 2);
    final backgroundEntries = manifest.resourceFiles
        .where((entry) => entry.role == 'background')
        .toList();
    expect(backgroundEntries, hasLength(1));
    expect(backgroundEntries.single.required, isTrue);
    expect(
      backgroundEntries.single.path,
      'assets/backgrounds/custom-background.png',
    );
    final standaloneEntries = manifest.resourceFiles.where(
      (entry) => entry.role == 'audio' && entry.required,
    );
    expect(standaloneEntries, hasLength(2));
    expect(manifest.references.map((ref) => ref.type).toSet(), <String>{
      'event_cover',
      'event_sound',
      'background',
    });
    expect(manifest.moduleRevisions['background'], isNot('none'));
    expect(manifest.snapshotAttempt, 1);

    final archive = source.service.parseArchive(exported.bytes);
    expect(archive.backgroundFiles, hasLength(1));
    expect(archive.audioFiles, hasLength(2));
    expect(archive.petBytes, isNotNull);
    expect(archive.settingsBytes, isNotNull);
    final inspection = source.service.inspectBackup(
      exported.bytes,
      existing: const <CountdownEvent>[],
    );
    expect(inspection.petSummary, isNotNull);
    expect(inspection.hasSettings, isTrue);
    expect(inspection.backgroundIncluded, isTrue);

    final target = createEnvironment('v2-target', clock: clock);
    final oldCover = await target.coverStore.save(
      eventId: 'old',
      bytes: const <int>[0x89, 0x50, 0x4E, 0x47],
      extension: 'png',
    );
    final oldSound = await target.audioStore.save(
      eventId: 'old',
      bytes: const <int>[0x49, 0x44, 0x33],
      extension: 'mp3',
    );
    final oldEvent = _event(
      'old',
      title: '旧事件',
      coverImagePath: oldCover,
      soundPath: oldSound,
    );
    await target.repository.save(<CountdownEvent>[oldEvent]);
    final targetWorkspace = Directory(target.workspacePath)
      ..createSync(recursive: true);
    final targetBackgrounds = Directory(
      '${targetWorkspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final oldBackground = File(
      '${targetBackgrounds.path}${Platform.pathSeparator}'
      'custom-background.jpg',
    )..writeAsBytesSync(const <int>[0xFF, 0xD8, 0xFF]);
    File(
      '${targetWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupPetFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        ...PetCompanion.starter(DateTime.utc(2026, 12, 20)).toJson(),
        'coins': 1,
      }),
    );
    File(
      '${targetWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'themeMode': 'light',
        'backgroundPath': oldBackground.path,
      }),
    );

    final outcome = await target.service.importArchive(
      repository: target.repository,
      bytes: exported.bytes,
      existing: <CountdownEvent>[oldEvent],
      mode: CountdownImportMode.replace,
    );
    expect(outcome.importedCount, 1);
    expect(outcome.restoredCoverCount, 1);
    expect(outcome.restoredAudioCount, 2);
    expect(outcome.restoredPet, isTrue);
    expect(outcome.restoredSettings, isTrue);
    expect(outcome.restoredBackground, isTrue);
    expect(outcome.cleanupWarnings, isEmpty);

    final restoredEvents = (await target.repository.load())!;
    expect(restoredEvents.single.id, 'event-a');
    expect(restoredEvents.single.title, '完整备份事件');
    expect(
      await File(restoredEvents.single.coverImagePath!).readAsBytes(),
      _pngBytes,
    );
    expect(
      await File(restoredEvents.single.soundPath!).readAsBytes(),
      _mp3Bytes,
    );
    final restoredFiles = await _fileNames(
      Directory('${target.workspacePath}${Platform.pathSeparator}sounds'),
    );
    expect(restoredFiles, hasLength(2));
    expect(
      restoredFiles.any(
        (name) => File(
          '${target.workspacePath}${Platform.pathSeparator}sounds'
          '${Platform.pathSeparator}$name',
        ).readAsBytesSync().contains(0x7F),
      ),
      isTrue,
    );

    final restoredPet = jsonDecode(
      File(
        '${target.workspacePath}${Platform.pathSeparator}'
        '$fullBackupPetFileName',
      ).readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(restoredPet['coins'], 4321);
    expect(restoredPet['name'], '团团');

    final settingsFile = File(
      '${target.workspacePath}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    );
    final restoredSettings =
        jsonDecode(settingsFile.readAsStringSync()) as Map<String, dynamic>;
    expect(restoredSettings['themeMode'], 'dark');
    expect(restoredSettings['glassEnabled'], isTrue);
    final restoredBackgroundPath = restoredSettings['backgroundPath'] as String;
    expect(restoredBackgroundPath, isNot(sourceBackground.path));
    expect(restoredBackgroundPath, contains('custom-background.png'));
    expect(File(restoredBackgroundPath).readAsBytesSync(), const <int>[
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      1,
      2,
    ]);
    expect(oldBackground.existsSync(), isFalse);
    expect(File(oldCover).existsSync(), isFalse);
    expect(File(oldSound).existsSync(), isFalse);
    expect(target.journalFile.existsSync(), isFalse);
    expect(await _stagingEntries(target), isEmpty);

    // A backup taken from the restored state remains self-consistent.
    final secondExport = await target.service.exportBackup(restoredEvents);
    final secondInspection = target.service.inspectBackup(
      secondExport.bytes,
      existing: restoredEvents,
    );
    expect(secondInspection.backgroundIncluded, isTrue);
    expect(secondInspection.manifest.audioCount, 2);
    expect(secondInspection.manifest.coverCount, 1);
  });

  test('v2 一致性快照在文件变化后重试并记录尝试次数', () async {
    final env = createEnvironment('snapshot-retry');
    final petFile = File(
      '${env.workspacePath}${Platform.pathSeparator}$fullBackupPetFileName',
    );
    petFile.parent.createSync(recursive: true);
    final initialPet = Map<String, Object>.from(
      PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
    );
    petFile.writeAsStringSync(jsonEncode(initialPet));
    var hookCalls = 0;
    final service = FullBackupService(
      directoryProvider: () async => env.root,
      coverImageStore: env.coverStore,
      audioFileStore: env.audioStore,
      clock: () => DateTime.utc(2026, 12, 27, 12),
      snapshotConsistencyHook: () async {
        hookCalls += 1;
        if (hookCalls == 1) {
          petFile.writeAsStringSync(
            jsonEncode(<String, Object>{...initialPet, 'coins': 777}),
          );
        }
      },
    );
    final exported = await service.exportBackup(const <CountdownEvent>[]);
    expect(hookCalls, 2);
    expect(exported.manifest.snapshotAttempt, 2);
    final archive = service.parseArchive(exported.bytes);
    final archivedPet =
        jsonDecode(utf8.decode(archive.petBytes!)) as Map<String, dynamic>;
    expect(archivedPet['coins'], 777);

    var persistentCalls = 0;
    final changingService = FullBackupService(
      directoryProvider: () async => env.root,
      coverImageStore: env.coverStore,
      audioFileStore: env.audioStore,
      clock: () => DateTime.utc(2026, 12, 27, 12),
      snapshotConsistencyHook: () async {
        persistentCalls += 1;
        petFile.writeAsStringSync(
          jsonEncode(<String, Object>{
            ...initialPet,
            'coins': 1000 + persistentCalls,
          }),
        );
      },
    );
    final error = await _captureBackupError(
      () => changingService.exportBackup(const <CountdownEvent>[]),
    );
    expect(error.message, contains('备份期间本地数据持续发生变化'));
    expect(persistentCalls, maximumSnapshotAttempts);
  });

  test('v2 导出在宠物或背景损坏、音频缺失时拒绝生成备份', () async {
    final petEnv = createEnvironment('bad-pet-export');
    final petFile = File(
      '${petEnv.workspacePath}${Platform.pathSeparator}$fullBackupPetFileName',
    );
    petFile.parent.createSync(recursive: true);
    petFile.writeAsStringSync('{broken pet');
    final petError = await _captureBackupError(
      () => petEnv.service.exportBackup(const <CountdownEvent>[]),
    );
    expect(petError.message, contains('宠物存档无法解析'));

    final backgroundEnv = createEnvironment('bad-background-export');
    final workspace = Directory(backgroundEnv.workspacePath)
      ..createSync(recursive: true);
    final missingBackground =
        '${workspace.path}${Platform.pathSeparator}backgrounds'
        '${Platform.pathSeparator}custom-background.png';
    File(
      '${workspace.path}${Platform.pathSeparator}$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'backgroundPath': missingBackground,
      }),
    );
    final backgroundError = await _captureBackupError(
      () => backgroundEnv.service.exportBackup(const <CountdownEvent>[]),
    );
    expect(backgroundError.message, contains('背景图片文件不存在'));

    final audioEnv = createEnvironment('bad-audio-export');
    final missingSound =
        '${audioEnv.workspacePath}${Platform.pathSeparator}sounds'
        '${Platform.pathSeparator}missing.mp3';
    final audioError = await _captureBackupError(
      () => audioEnv.service.exportBackup(<CountdownEvent>[
        _event('missing-audio', soundPath: missingSound),
      ]),
    );
    expect(audioError.message, contains('音频文件不存在'));

    final badSettingsEnv = createEnvironment('bad-settings-export');
    final badSettingsFile = File(
      '${badSettingsEnv.workspacePath}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    );
    badSettingsFile.parent.createSync(recursive: true);
    badSettingsFile.writeAsStringSync('{broken settings');
    final settingsError = await _captureBackupError(
      () => badSettingsEnv.service.exportBackup(const <CountdownEvent>[]),
    );
    expect(settingsError.message, contains('应用设置文件无法解析'));
  });

  test('v2 Manifest 独立校验文件清单、必需项与引用关系', () async {
    final env = createEnvironment('manifest-independent');
    final coverPath = await env.coverStore.save(
      eventId: 'event-a',
      bytes: _pngBytes,
      extension: 'png',
    );
    final soundPath = await env.audioStore.save(
      eventId: 'event-a',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final exported = await env.service.exportBackup(<CountdownEvent>[
      _event('event-a', coverImagePath: coverPath, soundPath: soundPath),
    ]);
    final files = _unzip(exported.bytes);
    final coverName = files.keys.firstWhere(
      (name) => name.startsWith('assets/covers/'),
    );

    final missingCover = Map<String, Uint8List>.of(files);
    missingCover.remove(coverName);
    final missingError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(missingCover)),
    );
    expect(missingError.message, contains('完整备份缺少 manifest.json 列出的文件'));

    final missingReference = Map<String, Uint8List>.of(files);
    final manifest = jsonDecode(
      utf8.decode(files['manifest.json']!),
    ) as Map<String, dynamic>;
    (manifest['references'] as List<dynamic>).removeAt(0);
    missingReference['manifest.json'] = Uint8List.fromList(
      utf8.encode(jsonEncode(manifest)),
    );
    final referenceError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(missingReference)),
    );
    expect(referenceError.message, contains('引用关系与事件及资源实际引用不一致'));

    final optionalPet = Map<String, Uint8List>.of(files);
    final optionalManifest = jsonDecode(
      utf8.decode(files['manifest.json']!),
    ) as Map<String, dynamic>;
    for (final entry in optionalManifest['dataFiles'] as List<dynamic>) {
      final map = entry as Map<String, dynamic>;
      if (map['role'] == 'pet') {
        map['required'] = false;
      }
    }
    optionalPet['manifest.json'] = Uint8List.fromList(
      utf8.encode(jsonEncode(optionalManifest)),
    );
    final optionalError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(optionalPet)),
    );
    expect(optionalError.message, contains('缺少必需的pet数据文件定义'));

    final unexpectedFile = Map<String, Uint8List>.of(files);
    unexpectedFile['assets/audio/extra.mp3'] = Uint8List.fromList(_mp3Bytes);
    final unexpectedError = await _captureBackupError(
      () => env.service.parseArchive(_zipFiles(unexpectedFile)),
    );
    expect(unexpectedError.message, contains('备份包包含 manifest.json 未列出的文件'));
  });

  test('v2 完整恢复异常退出后会回滚宠物、设置、背景与全部资源', () async {
    DateTime clock() => DateTime.utc(2026, 12, 27, 14);
    final target = createEnvironment('v2-crash-target', clock: clock);
    final oldCover = await target.coverStore.save(
      eventId: 'old',
      bytes: const <int>[0x89, 0x50, 0x4E, 0x47, 7],
      extension: 'png',
    );
    final oldSound = await target.audioStore.save(
      eventId: 'old',
      bytes: const <int>[0x49, 0x44, 0x33, 7],
      extension: 'mp3',
    );
    final oldEvent = _event(
      'old',
      title: '恢复前事件',
      coverImagePath: oldCover,
      soundPath: oldSound,
    );
    await target.repository.save(<CountdownEvent>[oldEvent]);
    final targetWorkspace = Directory(target.workspacePath)
      ..createSync(recursive: true);
    final targetBackgrounds = Directory(
      '${targetWorkspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final oldBackground = File(
      '${targetBackgrounds.path}${Platform.pathSeparator}'
      'custom-background.jpg',
    )..writeAsBytesSync(const <int>[0xFF, 0xD8, 0x01]);
    final petFile =
        File(
          '${targetWorkspace.path}${Platform.pathSeparator}'
          '$fullBackupPetFileName',
        )..writeAsStringSync(
          jsonEncode(<String, Object>{
            ...PetCompanion.starter(DateTime.utc(2026, 12, 1)).toJson(),
            'coins': 55,
          }),
        );
    final settingsFile =
        File(
          '${targetWorkspace.path}${Platform.pathSeparator}'
          '$fullBackupSettingsFileName',
        )..writeAsStringSync(
          jsonEncode(<String, Object>{
            'schemaVersion': 2,
            'themeMode': 'light',
            'backgroundPath': oldBackground.path,
          }),
        );
    final oldPetBytes = petFile.readAsBytesSync();
    final oldSettingsBytes = settingsFile.readAsBytesSync();

    final source = createEnvironment('v2-crash-source', clock: clock);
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
    await source.audioStore.save(
      eventId: 'standalone',
      bytes: const <int>[0x49, 0x44, 0x33, 0x04, 0x00, 0x55],
      extension: 'mp3',
    );
    final sourceWorkspace = Directory(source.workspacePath)
      ..createSync(recursive: true);
    final sourceBackgrounds = Directory(
      '${sourceWorkspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final newBackground = File(
      '${sourceBackgrounds.path}${Platform.pathSeparator}'
      'custom-background.png',
    )..writeAsBytesSync(const <int>[0x89, 0x50, 0x4E, 0x47, 9]);
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupPetFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        ...PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
        'coins': 999,
      }),
    );
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'themeMode': 'dark',
        'backgroundPath': newBackground.path,
      }),
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event(
        'new',
        title: '恢复中新事件',
        coverImagePath: newCover,
        soundPath: newSound,
      ),
    ]);

    final blockingRepository = _BlockingSaveRepository(target.repository);
    final importFuture = target.service.importArchive(
      repository: blockingRepository,
      bytes: exported.bytes,
      existing: <CountdownEvent>[oldEvent],
      mode: CountdownImportMode.replace,
    );
    final importExpectation = expectLater(
      importFuture,
      throwsA(
        isA<FullBackupException>().having(
          (error) => error.failureState,
          'failureState',
          FullBackupFailureState.rolledBack,
        ),
      ),
    );
    await blockingRepository.saveStarted.future.timeout(
      const Duration(seconds: 5),
    );

    expect(target.journalFile.existsSync(), isTrue);
    final journal = jsonDecode(
      target.journalFile.readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(journal['journalVersion'], 2);
    final plannedPaths = (journal['plannedResources']! as List<dynamic>)
        .map((item) => (item as Map<String, dynamic>)['path']! as String)
        .toList(growable: false);
    expect(plannedPaths, hasLength(3));
    for (final path in plannedPaths) {
      expect(File(path).existsSync(), isTrue);
    }
    expect((await target.repository.load())!.single.id, 'old');

    final recovery = await target.service.recoverInterruptedImport(
      repository: target.repository,
    );
    expect(recovery.handled, isTrue);
    expect(recovery.rolledBack, isTrue);
    expect(recovery.restoredEventCount, 1);
    expect(target.journalFile.existsSync(), isFalse);
    expect(await _stagingEntries(target), isEmpty);
    for (final path in plannedPaths) {
      expect(File(path).existsSync(), isFalse);
    }
    final restored = (await target.repository.load())!.single;
    expect(restored.id, 'old');
    expect(restored.title, '恢复前事件');
    expect(petFile.readAsBytesSync(), oldPetBytes);
    expect(settingsFile.readAsBytesSync(), oldSettingsBytes);
    expect(oldBackground.existsSync(), isTrue);
    expect(File(oldCover).existsSync(), isTrue);
    expect(File(oldSound).existsSync(), isTrue);

    blockingRepository.failBlockedSave();
    await importExpectation;
    expect((await target.repository.load())!.single.id, 'old');
    expect(petFile.readAsBytesSync(), oldPetBytes);
    expect(settingsFile.readAsBytesSync(), oldSettingsBytes);
    expect(target.journalFile.existsSync(), isFalse);
    expect(await _stagingEntries(target), isEmpty);
  });

  test('v2 已提交恢复即使事件未变化也不会被恢复日志误回滚', () async {
    final target = createEnvironment('v2-committed-identical-target');
    final sameEvent = _event('same-event', title: '相同事件').copyWith(
      targetAt: DateTime(2027, 5, 1, 8),
      createdAt: DateTime(2026, 12, 1, 9),
    );
    await target.repository.save(<CountdownEvent>[sameEvent]);
    final targetWorkspace = Directory(target.workspacePath)
      ..createSync(recursive: true);
    final petFile =
        File(
          '${targetWorkspace.path}${Platform.pathSeparator}$fullBackupPetFileName',
        )..writeAsStringSync(
          jsonEncode(<String, Object>{
            ...PetCompanion.starter(DateTime.utc(2026, 12, 1)).toJson(),
            'coins': 10,
          }),
        );
    final settingsFile =
        File(
          '${targetWorkspace.path}${Platform.pathSeparator}'
          '$fullBackupSettingsFileName',
        )..writeAsStringSync(
          jsonEncode(<String, Object>{
            'schemaVersion': 2,
            'themeMode': 'light',
          }),
        );

    final source = createEnvironment('v2-committed-identical-source');
    final sourceWorkspace = Directory(source.workspacePath)
      ..createSync(recursive: true);
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}$fullBackupPetFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        ...PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
        'coins': 999,
      }),
    );
    File(
      '${sourceWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{'schemaVersion': 2, 'themeMode': 'dark'}),
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      sameEvent,
    ]);

    final blockingRepository = _BlockingSaveRepository(target.repository);
    final importFuture = target.service.importArchive(
      repository: blockingRepository,
      bytes: exported.bytes,
      existing: <CountdownEvent>[sameEvent],
      mode: CountdownImportMode.replace,
    );
    await blockingRepository.saveStarted.future.timeout(
      const Duration(seconds: 5),
    );
    final committedJournal = target.journalFile.readAsStringSync();
    blockingRepository.releaseBlockedSave();
    await importFuture;
    expect(
      (jsonDecode(petFile.readAsStringSync()) as Map<String, dynamic>)['coins'],
      999,
    );

    // Simulate a crash or cleanup failure that leaves the journal behind
    // after every module was already committed.
    target.journalFile.writeAsStringSync(committedJournal);
    final recovery = await target.service.recoverInterruptedImport(
      repository: target.repository,
    );
    expect(recovery.handled, isTrue);
    expect(recovery.rolledBack, isFalse);
    expect(recovery.restoredEventCount, 1);
    expect(target.journalFile.existsSync(), isFalse);
    expect(
      (jsonDecode(petFile.readAsStringSync()) as Map<String, dynamic>)['coins'],
      999,
    );
    expect(
      (jsonDecode(settingsFile.readAsStringSync())
          as Map<String, dynamic>)['themeMode'],
      'dark',
    );
    expect((await target.repository.load())!.single.id, 'same-event');
  });

  test('v2 已提交的资源恢复在日志残留时保持新事件与资源', () async {
    final target = createEnvironment('v2-committed-media-target');
    final oldEvent = _event('old-event', title: '旧事件');
    await target.repository.save(<CountdownEvent>[oldEvent]);
    final targetWorkspace = Directory(target.workspacePath)
      ..createSync(recursive: true);
    File(
      '${targetWorkspace.path}${Platform.pathSeparator}$fullBackupPetFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{
        ...PetCompanion.starter(DateTime.utc(2026, 12, 1)).toJson(),
        'coins': 10,
      }),
    );
    File(
      '${targetWorkspace.path}${Platform.pathSeparator}'
      '$fullBackupSettingsFileName',
    ).writeAsStringSync(
      jsonEncode(<String, Object>{'schemaVersion': 2, 'themeMode': 'light'}),
    );

    final source = createEnvironment('v2-committed-media-source');
    final newCover = await source.coverStore.save(
      eventId: 'new-event',
      bytes: _pngBytes,
      extension: 'png',
    );
    final exported = await source.service.exportBackup(<CountdownEvent>[
      _event('new-event', title: '新事件', coverImagePath: newCover),
    ]);

    final blockingRepository = _BlockingSaveRepository(target.repository);
    final importFuture = target.service.importArchive(
      repository: blockingRepository,
      bytes: exported.bytes,
      existing: <CountdownEvent>[oldEvent],
      mode: CountdownImportMode.replace,
    );
    await blockingRepository.saveStarted.future.timeout(
      const Duration(seconds: 5),
    );
    final committedJournal = target.journalFile.readAsStringSync();
    blockingRepository.releaseBlockedSave();
    final outcome = await importFuture;
    final imported = (await target.repository.load())!.single;
    expect(imported.id, 'new-event');
    expect(await File(imported.coverImagePath!).exists(), isTrue);

    target.journalFile.writeAsStringSync(committedJournal);
    final recovery = await target.service.recoverInterruptedImport(
      repository: target.repository,
    );
    expect(recovery.handled, isTrue);
    expect(recovery.rolledBack, isFalse);
    expect(target.journalFile.existsSync(), isFalse);
    final recovered = (await target.repository.load())!.single;
    expect(recovered.id, 'new-event');
    expect(await File(recovered.coverImagePath!).exists(), isTrue);
    expect(outcome.importedCount, 1);
  });

  test('v2 已提交恢复在封面缺失或内容损坏时保留日志且不回滚已提交数据', () async {
    for (final variant in <String>['missing', 'altered']) {
      final target = createEnvironment('v2-committed-resource-$variant');
      final oldEvent = _event('old-event', title: '旧事件');
      await target.repository.save(<CountdownEvent>[oldEvent]);
      final targetWorkspace = Directory(target.workspacePath)
        ..createSync(recursive: true);
      final targetPetFile =
          File(
            '${targetWorkspace.path}${Platform.pathSeparator}'
            '$fullBackupPetFileName',
          )..writeAsStringSync(
            jsonEncode(<String, Object>{
              ...PetCompanion.starter(DateTime.utc(2026, 12, 1)).toJson(),
              'coins': 10,
            }),
          );
      File(
        '${targetWorkspace.path}${Platform.pathSeparator}'
        '$fullBackupSettingsFileName',
      ).writeAsStringSync(
        jsonEncode(<String, Object>{'schemaVersion': 2, 'themeMode': 'light'}),
      );

      final source = createEnvironment('v2-committed-resource-$variant-source');
      final sourceWorkspace = Directory(source.workspacePath)
        ..createSync(recursive: true);
      File(
        '${sourceWorkspace.path}${Platform.pathSeparator}'
        '$fullBackupPetFileName',
      ).writeAsStringSync(
        jsonEncode(<String, Object>{
          ...PetCompanion.starter(DateTime.utc(2026, 12, 27)).toJson(),
          'coins': 999,
        }),
      );
      File(
        '${sourceWorkspace.path}${Platform.pathSeparator}'
        '$fullBackupSettingsFileName',
      ).writeAsStringSync(
        jsonEncode(<String, Object>{'schemaVersion': 2, 'themeMode': 'dark'}),
      );
      final newCover = await source.coverStore.save(
        eventId: 'new-event',
        bytes: _pngBytes,
        extension: 'png',
      );
      final exported = await source.service.exportBackup(<CountdownEvent>[
        _event('new-event', title: '新事件', coverImagePath: newCover),
      ]);

      final blockingRepository = _BlockingSaveRepository(target.repository);
      final importFuture = target.service.importArchive(
        repository: blockingRepository,
        bytes: exported.bytes,
        existing: <CountdownEvent>[oldEvent],
        mode: CountdownImportMode.replace,
      );
      await blockingRepository.saveStarted.future.timeout(
        const Duration(seconds: 5),
      );
      final committedJournal = target.journalFile.readAsStringSync();
      blockingRepository.releaseBlockedSave();
      await importFuture;

      final imported = (await target.repository.load())!.single;
      final coverFile = File(imported.coverImagePath!);
      expect(await coverFile.exists(), isTrue, reason: variant);
      if (variant == 'missing') {
        await coverFile.delete();
      } else {
        final altered = Uint8List.fromList(await coverFile.readAsBytes());
        altered[0] = altered[0] ^ 0xFF;
        await coverFile.writeAsBytes(altered, flush: true);
      }

      target.journalFile.writeAsStringSync(committedJournal);
      final recovery = await target.service.recoverInterruptedImport(
        repository: target.repository,
      );
      expect(recovery.handled, isTrue, reason: variant);
      expect(recovery.rolledBack, isFalse, reason: variant);
      expect(target.journalFile.existsSync(), isTrue, reason: variant);
      final recovered = (await target.repository.load())!.single;
      expect(recovered.id, 'new-event', reason: variant);
      expect(
        (jsonDecode(targetPetFile.readAsStringSync())
            as Map<String, dynamic>)['coins'],
        999,
        reason: variant,
      );
    }
  });

  test('导出、清理、导入、再次导出的清单与资源引用保持不变量', () async {
    final source = createEnvironment('roundtrip-source');
    final cover = await source.coverStore.save(
      eventId: 'trip',
      bytes: _pngBytes,
      extension: 'png',
    );
    final sound = await source.audioStore.save(
      eventId: 'trip',
      bytes: _mp3Bytes,
      extension: 'mp3',
    );
    final sourceEvents = <CountdownEvent>[
      _event(
        'trip',
        title: '往返不变量',
        coverImagePath: cover,
        soundPath: sound,
        soundName: '提示.mp3',
      ),
      _event('plain', title: '纯文本事件'),
    ];
    final first = await source.service.exportBackup(sourceEvents);
    final firstArchive = source.service.parseArchive(first.bytes);
    final firstManifest = first.manifest;

    // Import into a clean environment (the "清理后恢复" step).
    final restoredEnv = createEnvironment('roundtrip-restored');
    final firstImport = await restoredEnv.service.importArchive(
      repository: restoredEnv.repository,
      bytes: first.bytes,
      existing: const <CountdownEvent>[],
      mode: CountdownImportMode.replace,
    );
    expect(firstImport.importedCount, 2);
    expect(firstImport.cleanupWarnings, isEmpty);
    final restoredEvents = await restoredEnv.repository.load();
    expect(restoredEvents, isNotNull);

    // Export again from the restored environment.
    final second = await restoredEnv.service.exportBackup(restoredEvents!);
    final secondArchive = restoredEnv.service.parseArchive(second.bytes);
    final secondManifest = second.manifest;

    List<String> dataSignature(FullBackupManifest manifest) {
      final rows =
          manifest.dataFiles
              .map((entry) => '${entry.role}|${entry.required}')
              .toList(growable: true)
            ..sort();
      return rows;
    }

    List<String> resourceSignature(FullBackupManifest manifest) {
      final rows =
          manifest.resourceFiles
              .map(
                (entry) =>
                    '${entry.role}|${entry.required}|${entry.byteSize}|${entry.sha256}',
              )
              .toList(growable: true)
            ..sort();
      return rows;
    }

    List<String> referenceSignature(FullBackupManifest manifest) {
      final resourceById = <String, FullBackupFileEntry>{
        for (final entry in manifest.resourceFiles) entry.path: entry,
      };
      final rows =
          manifest.references
              .map((ref) {
                final target = resourceById[ref.to];
                return '${ref.from}|${ref.type}|${target?.role}|${target?.sha256}';
              })
              .toList(growable: true)
            ..sort();
      return rows;
    }

    Map<String, Object?> normalizedEvent(CountdownEvent event) {
      final json = event.toJson();
      if ((json['coverImagePath'] as String?)?.startsWith('assets/covers/') ??
          false) {
        json['coverImagePath'] = '<cover-resource>';
      }
      if ((json['soundPath'] as String?)?.startsWith('assets/audio/') ??
          false) {
        json['soundPath'] = '<audio-resource>';
      }
      return json;
    }

    expect(dataSignature(secondManifest), dataSignature(firstManifest));
    expect(resourceSignature(secondManifest), resourceSignature(firstManifest));
    expect(
      referenceSignature(secondManifest),
      referenceSignature(firstManifest),
    );
    expect(secondManifest.eventCount, firstManifest.eventCount);
    expect(secondManifest.coverCount, firstManifest.coverCount);
    expect(secondManifest.audioCount, firstManifest.audioCount);
    expect(
      secondManifest.moduleRevisions.keys.toSet(),
      firstManifest.moduleRevisions.keys.toSet(),
    );
    expect(
      secondArchive.events.map((event) => event.id).toList()..sort(),
      firstArchive.events.map((event) => event.id).toList()..sort(),
    );
    for (final event in secondArchive.events) {
      final original = firstArchive.events.firstWhere(
        (candidate) => candidate.id == event.id,
      );
      expect(normalizedEvent(event), normalizedEvent(original));
    }

    // The second-generation archive must itself restore cleanly.
    final thirdEnv = createEnvironment('roundtrip-third');
    final secondImport = await thirdEnv.service.importArchive(
      repository: thirdEnv.repository,
      bytes: second.bytes,
      existing: const <CountdownEvent>[],
      mode: CountdownImportMode.replace,
    );
    expect(secondImport.importedCount, 2);
    final thirdEvents = (await thirdEnv.repository.load())!;
    final trip = thirdEvents.firstWhere((event) => event.id == 'trip');
    expect(await File(trip.coverImagePath!).readAsBytes(), _pngBytes);
    expect(await File(trip.soundPath!).readAsBytes(), _mp3Bytes);
    expect(trip.soundName, '提示.mp3');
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

class _CorruptingReloadRepository implements CountdownRepository {
  _CorruptingReloadRepository(this._inner);

  final CountdownRepository _inner;
  bool corruptNextLoad = false;

  @override
  Future<List<CountdownEvent>?> load() async {
    if (corruptNextLoad) {
      corruptNextLoad = false;
      return <CountdownEvent>[];
    }
    return _inner.load();
  }

  @override
  Future<void> save(List<CountdownEvent> events) => _inner.save(events);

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

  void releaseBlockedSave() {
    if (!_gate.isCompleted) {
      _gate.complete();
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

int _findEocd(Uint8List bytes) {
  for (var offset = bytes.length - 22; offset >= 0; offset--) {
    if (bytes[offset] == 0x50 &&
        bytes[offset + 1] == 0x4b &&
        bytes[offset + 2] == 0x05 &&
        bytes[offset + 3] == 0x06) {
      return offset;
    }
  }
  throw StateError('EOCD not found');
}

void _writeUint16(Uint8List bytes, int offset, int value) {
  ByteData.sublistView(bytes).setUint16(offset, value, Endian.little);
}

void _writeUint32(Uint8List bytes, int offset, int value) {
  ByteData.sublistView(bytes).setUint32(offset, value, Endian.little);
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

void _updateManifestV2(Map<String, Uint8List> files) {
  final manifest =
      jsonDecode(utf8.decode(files['manifest.json']!)) as Map<String, dynamic>;
  for (final key in <String>['dataFiles', 'resourceFiles']) {
    final entries = manifest[key]! as List<dynamic>;
    for (final entry in entries) {
      final map = entry as Map<String, dynamic>;
      final path = map['path']! as String;
      final bytes = files[path]!;
      map['byteSize'] = bytes.length;
      map['sha256'] = _sha256Hex(bytes);
    }
  }
  files['manifest.json'] = Uint8List.fromList(
    utf8.encode(jsonEncode(manifest)),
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
