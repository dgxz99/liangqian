/// 系统时钟抽象接口，统一提供 UTC 时间，便于测试中冻结或推进时间。
abstract interface class AppClock {
  /// 获取当前 UTC [DateTime]。
  DateTime nowUtc();

  /// 获取当前 UTC Epoch 毫秒时间戳。
  int nowUtcMs();
}

/// 默认系统时钟实现。
class SystemClock implements AppClock {
  const SystemClock();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();

  @override
  int nowUtcMs() => DateTime.now().toUtc().millisecondsSinceEpoch;
}
