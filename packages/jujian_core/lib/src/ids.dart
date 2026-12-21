import 'dart:math';

/// 生成 UUID v7：前 48 位是毫秒时间戳，其余为随机数。
/// 同一个生成器给出的标识严格递增，可以直接按标识排出先后。
class IdGenerator {
  IdGenerator({Random? random, DateTime Function()? clock})
    : _random = random ?? Random.secure(),
      _clock = clock ?? DateTime.now;

  final Random _random;
  final DateTime Function() _clock;
  int _lastMs = -1;
  List<int> _last = const [];

  String next() {
    final ms = _clock().toUtc().millisecondsSinceEpoch;
    final List<int> bytes;
    if (ms <= _lastMs) {
      // 同一毫秒内（或时钟回拨时）在上一个标识的随机部分上加一。
      bytes = List.of(_last);
      for (var i = 15; i >= 9; i--) {
        bytes[i] = (bytes[i] + 1) & 0xff;
        if (bytes[i] != 0) break;
      }
    } else {
      bytes = List<int>.generate(16, (_) => _random.nextInt(256));
      for (var i = 0; i < 6; i++) {
        bytes[i] = (ms ~/ pow(256, 5 - i).toInt()) & 0xff;
      }
      bytes[6] = 0x70 | (bytes[6] & 0x0f);
      bytes[8] = 0x80 | (bytes[8] & 0x3f);
      // 给同一毫秒内的递增留出余量。
      bytes[9] &= 0x7f;
      _lastMs = ms;
    }
    _last = bytes;
    final hex = [
      for (final b in bytes) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
