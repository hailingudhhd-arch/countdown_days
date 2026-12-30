/// Stable user-facing classification for failures that escape a page-level
/// mutation handler. The [code] is suitable for diagnostics/tests, while
/// [message] is the concise text shown to the user.
enum AppErrorCode {
  storageProtected('STORAGE_PROTECTED'),
  mediaUndoUnsupported('MEDIA_UNDO_UNSUPPORTED'),
  invalidInput('INVALID_INPUT'),
  unknown('UNKNOWN');

  const AppErrorCode(this.code);

  final String code;
}

class AppErrorFeedback {
  const AppErrorFeedback({
    required this.code,
    required this.message,
    required this.retryable,
  });

  final AppErrorCode code;
  final String message;
  final bool retryable;

  factory AppErrorFeedback.fromError(
    Object error, {
    String fallbackMessage = '操作失败，请重试',
  }) {
    if (error is FormatException) {
      final message = error.message.trim();
      return AppErrorFeedback(
        code: AppErrorCode.invalidInput,
        message: message.isEmpty ? fallbackMessage : message,
        retryable: false,
      );
    }
    if (error is StateError) {
      final raw = error.message.toString();
      if (raw.contains('read-only recovery mode')) {
        return const AppErrorFeedback(
          code: AppErrorCode.storageProtected,
          message: '当前为数据保护模式，请先处理读取错误后再操作。',
          retryable: false,
        );
      }
      if (raw.contains('不支持撤销快照')) {
        return const AppErrorFeedback(
          code: AppErrorCode.mediaUndoUnsupported,
          message: '当前存储不支持恢复媒体文件，无法撤销这次删除。',
          retryable: false,
        );
      }
    }
    return AppErrorFeedback(
      code: AppErrorCode.unknown,
      message: fallbackMessage,
      retryable: true,
    );
  }
}
