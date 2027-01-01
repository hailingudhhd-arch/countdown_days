import 'package:flutter_test/flutter_test.dart';

import '../../tool/regression_gate.dart';

GateCheckResult _check(
  String name, {
  bool passed = true,
  int exitCode = 0,
  int? totalTests,
  int? passedTests,
  int? skippedTests,
  List<String> failedTests = const <String>[],
}) {
  return GateCheckResult(
    name: name,
    command: 'test-$name',
    exitCode: exitCode,
    passed: passed,
    durationMs: 1,
    summary: 'summary',
    totalTests: totalTests,
    passedTests: passedTests,
    skippedTests: skippedTests,
    failedTests: failedTests,
  );
}

GateSnapshot _snapshot(List<GateCheckResult> checks) {
  return GateSnapshot(
    label: 'test',
    gitHead: 'abc123',
    generatedAt: '2027-01-01T00:00:00Z',
    checks: checks,
  );
}

void main() {
  test('parses flutter test machine events into stable test IDs', () {
    const output = '''
{"type":"suite","suite":{"id":0,"path":"/repo/test/a_test.dart"}}
{"type":"testStart","test":{"id":1,"name":"works","suiteID":0}}
{"type":"testDone","testID":1,"result":"success","hidden":false,"skipped":false}
{"type":"testStart","test":{"id":2,"name":"fails","suiteID":0}}
{"type":"testDone","testID":2,"result":"failure","hidden":false,"skipped":false}
{"type":"testStart","test":{"id":3,"name":"skipped","suiteID":0}}
{"type":"testDone","testID":3,"result":"success","hidden":false,"skipped":true}
{"type":"testStart","test":{"id":4,"name":"loading /repo/test/a_test.dart","suiteID":0}}
{"type":"testDone","testID":4,"result":"success","hidden":true,"skipped":false}
''';
    final summary = parseFlutterTestMachineOutput(output, root: '/repo');
    expect(summary.totalTests, 3);
    expect(summary.passedTests, 1);
    expect(summary.skippedTests, 1);
    expect(summary.failedTests, <String>['test/a_test.dart::fails']);
  });

  test('compares historical failures separately from new failures', () {
    final baseline = _snapshot(<GateCheckResult>[
      _check('format'),
      _check(
        'tests',
        totalTests: 10,
        passedTests: 9,
        skippedTests: 0,
        failedTests: <String>['test/a_test.dart::old'],
      ),
    ]);
    final sameHistorical = _snapshot(<GateCheckResult>[
      _check('format'),
      _check(
        'tests',
        passed: false,
        exitCode: 1,
        totalTests: 10,
        passedTests: 9,
        skippedTests: 0,
        failedTests: <String>['test/a_test.dart::old'],
      ),
    ]);
    final unchanged = compareSnapshots(baseline, sameHistorical);
    expect(unchanged.passed, isTrue);
    expect(unchanged.newFailures, isEmpty);
    expect(
      unchanged.historicalFailures,
      contains('[历史失败测试仍存在] test/a_test.dart::old'),
    );

    final withNewFailure = _snapshot(<GateCheckResult>[
      _check('format'),
      _check(
        'tests',
        passed: false,
        exitCode: 1,
        totalTests: 10,
        passedTests: 8,
        skippedTests: 0,
        failedTests: <String>['test/a_test.dart::old', 'test/a_test.dart::new'],
      ),
    ]);
    final regressed = compareSnapshots(baseline, withNewFailure);
    expect(regressed.passed, isFalse);
    expect(regressed.newFailures, contains('[新增失败测试] test/a_test.dart::new'));
    expect(
      regressed.historicalFailures,
      contains('[历史失败测试仍存在] test/a_test.dart::old'),
    );
  });

  test(
    'fails on check regression, test deletion, new skips and missing checks',
    () {
      final baseline = _snapshot(<GateCheckResult>[
        _check('format'),
        _check('coverage'),
        _check('tests', totalTests: 10, passedTests: 10, skippedTests: 1),
      ]);

      final regressed = _snapshot(<GateCheckResult>[
        _check('format', passed: false, exitCode: 2),
        _check(
          'tests',
          passed: false,
          exitCode: 1,
          totalTests: 9,
          passedTests: 8,
          skippedTests: 2,
          failedTests: <String>['test/a_test.dart::new'],
        ),
      ]);
      final comparison = compareSnapshots(baseline, regressed);
      expect(comparison.passed, isFalse);
      expect(
        comparison.newFailures,
        contains('[检查退化] format: 基线通过 -> 当前失败（exit 2）'),
      );
      expect(comparison.newFailures, contains('[检查缺失] 基线包含 coverage，当前快照未执行'));
      expect(
        comparison.newFailures.any((item) => item.contains('[测试数量下降]')),
        isTrue,
      );
      expect(
        comparison.newFailures.any((item) => item.contains('[跳过测试增加]')),
        isTrue,
      );
    },
  );

  test('fails closed when the test runner crashes without parsed tests', () {
    final baseline = _snapshot(<GateCheckResult>[
      _check('tests', totalTests: 10, passedTests: 10, skippedTests: 0),
    ]);
    final crashed = _snapshot(<GateCheckResult>[
      _check('tests', passed: false, exitCode: 255),
    ]);
    final comparison = compareSnapshots(baseline, crashed);
    expect(comparison.passed, isFalse);
    expect(
      comparison.newFailures,
      contains('[新增测试执行失败] tests（exit 255，无逐项结果）'),
    );
  });
}
