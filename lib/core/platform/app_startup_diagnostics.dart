import 'package:flutter/foundation.dart';

/// Process-level timing used by the performance panel.
///
/// On Windows the native runner passes the process creation timestamp and the
/// display adapter through the Dart entrypoint arguments. Measuring from that
/// stamp covers engine start-up, plugin registration and the first paint, which
/// is what the user actually waits for. Other platforms fall back to the time
/// spent inside [main].
@immutable
class AppStartupDiagnostics {
  const AppStartupDiagnostics._();

  static final Stopwatch _stopwatch = Stopwatch();
  static int? _firstFrameMs;
  static int? _dataReadyMs;
  static int _offsetMs = 0;
  static String _adapter = '';

  static int? get firstFrameMs => _firstFrameMs;
  static int? get dataReadyMs => _dataReadyMs;

  /// GPU or display adapter chosen by the OS, when the runner reports one.
  static String get adapter => _adapter;

  /// True when [firstFrameMs] includes engine start-up, not just `main()`.
  static bool get measuresProcessStart => _offsetMs > 0;

  static void start([List<String> arguments = const []]) {
    for (final argument in arguments) {
      if (argument.startsWith('--lifeos-launch-ms=')) {
        final stamp = int.tryParse(
          argument.substring('--lifeos-launch-ms='.length),
        );
        if (stamp != null) {
          // Clock skew or a bogus value would produce nonsense; ignore those.
          final elapsed = DateTime.now().millisecondsSinceEpoch - stamp;
          if (elapsed >= 0 && elapsed < 120000) _offsetMs = elapsed;
        }
      } else if (argument.startsWith('--lifeos-adapter=')) {
        _adapter = argument.substring('--lifeos-adapter='.length).trim();
      }
    }
    _stopwatch
      ..reset()
      ..start();
  }

  static void markFirstFrame() {
    if (_firstFrameMs != null) return;
    _firstFrameMs = _offsetMs + _stopwatch.elapsedMilliseconds;
  }

  /// 概览第一次有内容可展示的时间，包含本地缓存直接命中的情况。
  static void markDataReady() {
    if (_dataReadyMs != null) return;
    _dataReadyMs = _offsetMs + _stopwatch.elapsedMilliseconds;
  }
}
