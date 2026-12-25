import 'package:countdown_days/app/platform_file_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('native platform image provider remains FileImage', () {
    final provider = platformFileImage('C:/images/cover.png');

    expect(provider, isA<FileImage>());
  });
}
