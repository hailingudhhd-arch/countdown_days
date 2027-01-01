import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/audit/change_impact.dart';

void main() {
  test('computes reverse dependency closure and affected tests', () {
    final root = Directory.systemTemp.createTempSync(
      'countdown_change_impact_',
    );
    addTearDown(() => root.deleteSync(recursive: true));
    void write(String relative, String content) {
      final file = File('${root.path}/$relative');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(content);
    }

    write('lib/a.dart', "import 'b.dart';\nvoid a() {}\n");
    write('lib/b.dart', 'void b() {}\n');
    write('lib/c.dart', "import 'a.dart';\nvoid c() {}\n");
    write('lib/d.dart', "import 'c.dart';\nvoid d() {}\n");
    write('lib/part_parent.dart', "part 'part_child.dart';\n");
    write('lib/part_child.dart', "part of 'part_parent.dart';\n");
    write(
      'test/a_test.dart',
      "import 'package:countdown_days/a.dart';\nvoid main() {}\n",
    );
    write(
      'test/b_test.dart',
      "import 'package:countdown_days/b.dart';\nvoid main() {}\n",
    );
    write(
      'test/c_test.dart',
      "import 'package:countdown_days/c.dart';\nvoid main() {}\n",
    );
    write(
      'test/d_test.dart',
      "import 'package:countdown_days/d.dart';\nvoid main() {}\n",
    );
    write('shared_contracts/schemas/countdown-event.schema.json', '{}');

    final impact = computeChangeImpact(
      root: root.path,
      changedFiles: <String>['lib/a.dart'],
      base: 'origin/main',
    );
    expect(impact.changedFiles, <String>['lib/a.dart']);
    expect(impact.directDependencies, <String>['lib/b.dart']);
    expect(impact.affectedLibFiles, <String>[
      'lib/a.dart',
      'lib/c.dart',
      'lib/d.dart',
    ]);
    // b_test only covers a direct dependency, not the changed module's
    // callers, so it is intentionally excluded from the targeted suite list.
    expect(impact.affectedTests, <String>[
      'test/a_test.dart',
      'test/c_test.dart',
      'test/d_test.dart',
    ]);
    expect(
      impact.affectedPlatforms,
      contains('Flutter 五平台共享 Dart 逻辑（Android/iOS/macOS/Windows/Linux）'),
    );
    expect(
      impact.requiredChecks,
      contains(
        'flutter test --no-pub test/a_test.dart test/c_test.dart '
        'test/d_test.dart',
      ),
    );
    expect(
      impact.requiredChecks.any(
        (command) => command.startsWith('dart tool/audit/'),
      ),
      isTrue,
    );

    final partImpact = computeChangeImpact(
      root: root.path,
      changedFiles: <String>['lib/part_child.dart'],
    );
    expect(partImpact.affectedLibFiles, <String>[
      'lib/part_child.dart',
      'lib/part_parent.dart',
    ]);

    final contractImpact = computeChangeImpact(
      root: root.path,
      changedFiles: <String>[
        'shared_contracts/schemas/countdown-event.schema.json',
      ],
    );
    expect(
      contractImpact.affectedPlatforms,
      contains('Dart/HarmonyOS/Wear OS 共享契约'),
    );
    expect(
      contractImpact.requiredChecks,
      contains('python3 shared_contracts/scripts/verify_contracts.py'),
    );
    expect(contractImpact.affectedTests, isEmpty);
  });
}
