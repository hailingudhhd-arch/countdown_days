import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/audit/architecture_rules.dart';

void main() {
  test(
    'module layers, cycle allowlist and layout decision entry are audited',
    () {
      final audit = runArchitectureAudit();
      expect(audit.fileCount, greaterThan(50));
      expect(audit.importCount, greaterThan(100));
      expect(audit.violations, isEmpty, reason: audit.violations.join('\n'));
      expect(audit.newCycles, isEmpty, reason: audit.newCycles.join('\n'));
      expect(audit.cycles, hasLength(2));
      expect(audit.knownCycles, containsAll(audit.cycles.map(_key)));
      // The primary screen and editor route both obtain layout from the single
      // snapshot-backed engine; adding a new call site requires updating the
      // architecture audit and tests.
      expect(
        audit.deviceDecisionCallSites.every(
          (site) =>
              site.startsWith('app/adaptive_display_engine.dart:') ||
              site.startsWith(
                'features/countdowns/presentation/countdown_home_screen.dart:',
              ),
        ),
        isTrue,
        reason: audit.deviceDecisionCallSites.join('\n'),
      );
      expect(audit.deviceDecisionCallSites, isNotEmpty);
      // The generated audit report is tracked in docs and must stay readable.
      expect(File('docs/ARCHITECTURE_DEPENDENCIES.md').existsSync(), isTrue);
    },
  );
}

String _key(List<String> cycle) {
  final sorted = List<String>.of(cycle)..sort();
  return sorted.join('|');
}
