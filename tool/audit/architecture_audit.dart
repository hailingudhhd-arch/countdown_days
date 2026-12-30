import 'dart:io';

import 'architecture_rules.dart';

/// Writes the dependency audit report; exits non-zero on violations.
///
/// Usage:
///   dart tool/audit/architecture_audit.dart
///   dart tool/audit/architecture_audit.dart --output docs/ARCHITECTURE_DEPENDENCIES.md
void main(List<String> arguments) {
  var output = 'docs/ARCHITECTURE_DEPENDENCIES.md';
  for (var i = 0; i < arguments.length; i += 1) {
    if (arguments[i] == '--output' && i + 1 < arguments.length) {
      output = arguments[i + 1];
    }
  }
  final root = Directory.current.path;
  final audit = runArchitectureAudit(root: root);
  final report = audit.toMarkdown();
  final file = File(
    '$root${Platform.pathSeparator}'
    '${output.replaceAll('/', Platform.pathSeparator)}',
  );
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(report, flush: true);
  stdout.writeln(
    'Architecture audit: files=${audit.fileCount} imports=${audit.importCount} '
    'violations=${audit.violations.length} cycles=${audit.cycles.length} '
    'newCycles=${audit.newCycles.length} -> $output',
  );
  if (!audit.passed) {
    for (final violation in audit.violations) {
      stderr.writeln('VIOLATION: $violation');
    }
    for (final cycle in audit.newCycles) {
      stderr.writeln('NEW CYCLE: ${cycle.join(' <-> ')}');
    }
    exitCode = 1;
  }
}
