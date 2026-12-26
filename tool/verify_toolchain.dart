import 'dart:convert';
import 'dart:io';

const _manifestPath = 'toolchain_versions.json';
const _fvmPath = '.fvmrc';
const _pubspecPath = 'pubspec.yaml';

void main(List<String> args) {
  try {
    final options = _parseOptions(args);
    if (options.help) {
      stdout.writeln(_usage);
      return;
    }
    _verifyToolchain(options);
  } on Object catch (error) {
    stderr.writeln('Toolchain verification failed: $error');
    exitCode = 1;
  }
}

class _Options {
  const _Options({
    required this.flutterCommand,
    required this.dartCommand,
    required this.checkXcode,
    required this.help,
  });

  final String flutterCommand;
  final String dartCommand;
  final bool checkXcode;
  final bool help;
}

const _usage = '''
Usage: dart tool/verify_toolchain.dart [options]

Options:
  --flutter <path>  Flutter executable (default: flutter)
  --dart <path>     Dart executable (default: dart)
  --xcode           Also verify xcodebuild against the pinned Xcode version
  --help            Show this help
''';

_Options _parseOptions(List<String> args) {
  var flutterCommand = 'flutter';
  var dartCommand = 'dart';
  var checkXcode = false;
  var help = false;

  for (var index = 0; index < args.length; index++) {
    final arg = args[index];
    if (arg == '--help' || arg == '-h') {
      help = true;
      continue;
    }
    if (arg == '--xcode') {
      checkXcode = true;
      continue;
    }
    if (arg == '--flutter' || arg == '--dart') {
      if (index + 1 >= args.length) {
        throw FormatException('Missing value for $arg');
      }
      final value = args[++index];
      if (arg == '--flutter') {
        flutterCommand = value;
      } else {
        dartCommand = value;
      }
      continue;
    }
    throw FormatException('Unknown argument: $arg');
  }

  return _Options(
    flutterCommand: flutterCommand,
    dartCommand: dartCommand,
    checkXcode: checkXcode,
    help: help,
  );
}

void _verifyToolchain(_Options options) {
  final manifest = _readJsonObject(_manifestPath);
  final flutterPin = _requireVersion(manifest, 'flutter', _manifestPath);
  final dartPin = _requireVersion(manifest, 'dart', _manifestPath);
  final xcodePin = _requireVersion(manifest, 'xcode', _manifestPath);
  _requireVersion(manifest, 'osvScanner', _manifestPath);

  final fvm = _readJsonObject(_fvmPath);
  final fvmFlutter = _requireVersion(fvm, 'flutter', _fvmPath);
  if (fvmFlutter != flutterPin) {
    throw FormatException(
      '.fvmrc pins Flutter $fvmFlutter but $_manifestPath pins $flutterPin.',
    );
  }

  final pubspec = File(_pubspecPath).readAsStringSync();
  final sdkMatch = RegExp(
    r'^\s*sdk:\s*\^?([0-9]+\.[0-9]+\.[0-9]+)\s*$',
    multiLine: true,
  ).firstMatch(pubspec);
  if (sdkMatch == null) {
    throw FormatException(
      'pubspec.yaml must pin an exact Dart SDK lower bound (for example ^$dartPin).',
    );
  }
  final pubspecDart = sdkMatch.group(1)!;
  if (pubspecDart != dartPin) {
    throw FormatException(
      'pubspec.yaml requires Dart $pubspecDart but $_manifestPath pins $dartPin.',
    );
  }

  final flutterResult = Process.runSync(options.flutterCommand, const <String>[
    '--version',
    '--machine',
  ], runInShell: Platform.isWindows);
  if (flutterResult.exitCode != 0) {
    throw StateError(
      'Unable to run ${options.flutterCommand} --version --machine: '
      '${flutterResult.stderr.toString().trim()}',
    );
  }
  final flutterText = flutterResult.stdout.toString();
  final jsonStart = flutterText.indexOf('{');
  final jsonEnd = flutterText.lastIndexOf('}');
  if (jsonStart < 0 || jsonEnd < jsonStart) {
    throw StateError('Flutter did not return machine-readable version JSON.');
  }
  final flutterInfo = jsonDecode(
    flutterText.substring(jsonStart, jsonEnd + 1),
  ) as Map<String, dynamic>;
  final installedFlutter = flutterInfo['frameworkVersion']?.toString() ?? '';
  final installedDart = flutterInfo['dartSdkVersion']?.toString() ?? '';
  if (installedFlutter != flutterPin) {
    throw StateError(
      'Installed Flutter $installedFlutter does not match pinned $flutterPin.',
    );
  }

  final dartResult = Process.runSync(options.dartCommand, const <String>[
    '--version',
  ], runInShell: Platform.isWindows);
  if (dartResult.exitCode != 0) {
    throw StateError(
      'Unable to run ${options.dartCommand} --version: '
      '${dartResult.stderr.toString().trim()}',
    );
  }
  final dartText =
      '${dartResult.stdout.toString()}\n${dartResult.stderr.toString()}';
  final dartMatch = RegExp(r'Dart SDK version:\s*([0-9]+\.[0-9]+\.[0-9]+)')
      .firstMatch(dartText);
  final cliDart = dartMatch?.group(1) ?? '';
  if (cliDart != dartPin) {
    throw StateError(
      'Dart CLI reports $cliDart but $_manifestPath pins $dartPin.',
    );
  }
  if (installedDart != dartPin) {
    throw StateError(
      'Flutter bundles Dart $installedDart but $_manifestPath pins $dartPin.',
    );
  }

  stdout.writeln(
    'Flutter $installedFlutter matches .fvmrc and $_manifestPath.',
  );
  stdout.writeln(
    'Dart $installedDart matches $_manifestPath and pubspec.yaml.',
  );

  if (options.checkXcode) {
    final xcodeResult = Process.runSync('xcodebuild', const <String>[
      '-version',
    ]);
    if (xcodeResult.exitCode != 0) {
      throw StateError(
        'Unable to run xcodebuild -version: '
        '${xcodeResult.stderr.toString().trim()}',
      );
    }
    final xcodeText = xcodeResult.stdout.toString();
    final xcodeMatch = RegExp(r'Xcode\s+([0-9]+(?:\.[0-9]+)*)')
        .firstMatch(xcodeText);
    final installedXcode = xcodeMatch?.group(1) ?? '';
    if (installedXcode != xcodePin) {
      throw StateError(
        'Installed Xcode $installedXcode does not match pinned $xcodePin.',
      );
    }
    stdout.writeln('Xcode $installedXcode matches $_manifestPath.');
  }
}

Map<String, dynamic> _readJsonObject(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    throw FormatException('Missing $path.');
  }
  final decoded = jsonDecode(file.readAsStringSync());
  if (decoded is! Map<String, dynamic>) {
    throw FormatException('$path must contain a JSON object.');
  }
  return decoded;
}

String _requireVersion(Map<String, dynamic> values, String key, String source) {
  final value = values[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$source is missing a non-empty "$key" version.');
  }
  return value.trim();
}
