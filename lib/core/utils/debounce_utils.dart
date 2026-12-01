import 'dart:async';

/// 防抖工具：在停止调用 [delay] 后仅执行最后一次。
class Debouncer {
  Debouncer({this.delay = const Duration(milliseconds: 400)});

  final Duration delay;
  Timer? _timer;

  void run(void Function() action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  bool get isPending => _timer?.isActive ?? false;

  void dispose() => cancel();
}

/// 节流工具：在 [interval] 内最多执行一次。
class Throttler {
  Throttler({this.interval = const Duration(seconds: 1)});

  final Duration interval;
  DateTime? _lastRunAt;

  bool run(void Function() action) {
    final now = DateTime.now();
    if (_lastRunAt != null && now.difference(_lastRunAt!) < interval) {
      return false;
    }
    _lastRunAt = now;
    action();
    return true;
  }

  void reset() => _lastRunAt = null;
}
