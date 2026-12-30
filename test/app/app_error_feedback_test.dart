import 'package:countdown_days/app/app_error_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps validation failures to stable codes', () {
    final invalid = AppErrorFeedback.fromError(const FormatException('文件格式无效'));
    expect(invalid.code, AppErrorCode.invalidInput);
    expect(invalid.message, '文件格式无效');
    expect(invalid.retryable, isFalse);
  });

  test('maps protected storage and unsupported media undo without retry', () {
    final protected = AppErrorFeedback.fromError(
      StateError('Countdown storage is in read-only recovery mode.'),
    );
    expect(protected.code, AppErrorCode.storageProtected);
    expect(protected.retryable, isFalse);

    final media = AppErrorFeedback.fromError(StateError('当前封面存储不支持撤销快照。'));
    expect(media.code, AppErrorCode.mediaUndoUnsupported);
    expect(media.message, contains('无法撤销'));
    expect(media.retryable, isFalse);
  });

  test('keeps unknown failures retryable with a concise fallback', () {
    final unknown = AppErrorFeedback.fromError(
      Exception('socket closed'),
      fallbackMessage: '保存失败，请重试',
    );
    expect(unknown.code, AppErrorCode.unknown);
    expect(unknown.message, '保存失败，请重试');
    expect(unknown.retryable, isTrue);
  });
}
