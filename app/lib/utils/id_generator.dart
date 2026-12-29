import 'package:uuid/data.dart';
import 'package:uuid/uuid.dart';

/// 全局唯一主键生成器接口（方便单元测试注入固定序列）。
abstract interface class IdGenerator {
  /// 生成下一个全局唯一 ID。
  String nextId();
}

/// 基于 RFC 9562 的时间有序 UUIDv7 生成器。
///
/// 通过维护单调递增的毫秒游标，确保同一毫秒内连续生成的多个 ID
/// 依然保持字典序单调递增，适配离线端直接生成主键。
class UuidV7Generator implements IdGenerator {
  UuidV7Generator({Uuid? uuid}) : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  /// 上一次生成 UUIDv7 时使用的时间戳（毫秒），用于同毫秒内单调递增保护。
  int _lastMs = 0;

  @override
  String nextId() {
    // 1. 获取当前 UTC 毫秒时间戳
    var nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    // 2. 若与上次在同一毫秒或系统时钟轻微回拨，强制递增 1ms 保持严格有序
    if (nowMs <= _lastMs) {
      nowMs = _lastMs + 1;
    }
    _lastMs = nowMs;
    // 3. 按 RFC 9562 生成 36 位标准 UUIDv7 字符串
    return _uuid.v7(config: V7Options(nowMs, null));
  }
}
