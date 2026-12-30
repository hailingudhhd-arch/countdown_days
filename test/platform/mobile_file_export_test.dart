import 'package:countdown_days/platform/mobile_file_export.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(countdownMobileExportChannel, null);
  });

  test(
    'saveCountdownMobileExportFile passes bytes and returns destination',
    () async {
      MethodCall? received;
      messenger.setMockMethodCallHandler(countdownMobileExportChannel, (
        call,
      ) async {
        received = call;
        return 'content://downloads/countdown-days-backup.cdbak';
      });
      final bytes = Uint8List.fromList(<int>[1, 2, 3, 4]);

      final path = await saveCountdownMobileExportFile(
        suggestedName: '倒计时备份.cdbak',
        bytes: bytes,
        mimeType: 'application/zip',
      );

      expect(path, 'content://downloads/countdown-days-backup.cdbak');
      expect(received?.method, 'saveFile');
      final arguments = received!.arguments as Map<Object?, Object?>;
      expect(arguments['suggestedName'], '倒计时备份.cdbak');
      expect(arguments['mimeType'], 'application/zip');
      expect(arguments['bytes'], bytes);
    },
  );

  test(
    'saveCountdownMobileExportFile returns null when the user cancels',
    () async {
      messenger.setMockMethodCallHandler(
        countdownMobileExportChannel,
        (call) async => null,
      );

      final path = await saveCountdownMobileExportFile(
        suggestedName: 'events.json',
        bytes: Uint8List.fromList(<int>[123]),
        mimeType: 'application/json',
      );

      expect(path, isNull);
    },
  );

  test(
    'saveCountdownMobileExportFile rejects an empty suggested name',
    () async {
      await expectLater(
        saveCountdownMobileExportFile(
          suggestedName: '   ',
          bytes: Uint8List(0),
          mimeType: 'application/json',
        ),
        throwsArgumentError,
      );
    },
  );

  test(
    'saveCountdownMobileExportFile surfaces native export failures',
    () async {
      messenger.setMockMethodCallHandler(countdownMobileExportChannel, (
        call,
      ) async {
        throw PlatformException(code: 'export_failed', message: '无法写入所选位置');
      });

      await expectLater(
        saveCountdownMobileExportFile(
          suggestedName: 'events.json',
          bytes: Uint8List.fromList(<int>[123]),
          mimeType: 'application/json',
        ),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'export_failed',
          ),
        ),
      );
    },
  );

  test('describeCountdownExportLocation hides platform storage URIs', () {
    expect(
      describeCountdownExportLocation(
        'content://com.android.providers.downloads.documents/document/42',
      ),
      '系统文件选择器所选位置',
    );
    expect(
      describeCountdownExportLocation(countdownMobileExportedToFilesLabel),
      '系统“文件”应用所选位置',
    );
    expect(
      describeCountdownExportLocation('/data/user/0/app/files/events.json'),
      '/data/user/0/app/files/events.json',
    );
  });
}
