import 'dart:math';
import 'dart:typed_data';

import '../../../../core/exceptions/app_exception.dart';

/// IPv4 子网计算结果。
class SubnetResult {
  const SubnetResult({
    required this.address,
    required this.prefixLength,
    required this.mask,
    required this.networkAddress,
    required this.broadcastAddress,
    required this.firstUsable,
    required this.lastUsable,
    required this.usableHosts,
    required this.totalAddresses,
    required this.isPointToPoint,
  });

  final String address;
  final int prefixLength;
  final String mask;
  final String networkAddress;
  final String broadcastAddress;

  /// 可用地址范围；/32 与 /31 按 RFC 3021 语义处理。
  final String firstUsable;
  final String lastUsable;
  final int usableHosts;
  final int totalAddresses;

  /// /31 点对点链路（两个地址均可用）。
  final bool isPointToPoint;
}

/// IPv4 / CIDR 计算器。
///
/// 特殊语义：
/// - /32：单个主机，网络地址与广播地址相同，可用主机数为 1；
/// - /31：点对点链路（RFC 3021），两个地址均可用，不再保留网络/广播地址。
class SubnetCalculator {
  SubnetCalculator._();

  static SubnetResult parse(String input) {
    final text = input.trim();
    if (text.isEmpty) {
      throw const AppException(AppErrorType.validation, '请输入 IPv4 地址或 CIDR');
    }
    final parts = text.split('/');
    final addressText = parts.first.trim();
    final octets = _parseOctets(addressText);

    int prefix;
    if (parts.length > 1) {
      prefix = int.tryParse(parts[1].trim()) ?? -1;
      if (prefix < 0 || prefix > 32) {
        throw const AppException(AppErrorType.validation, '子网前缀长度需在 0 ~ 32 之间');
      }
    } else {
      // 未提供前缀时按传统 A/B/C 类默认掩码推断。
      final first = octets[0];
      prefix = first < 128
          ? 8
          : first < 192
          ? 16
          : 24;
    }
    if (parts.length > 2) {
      throw const AppException(
        AppErrorType.validation,
        'CIDR 格式形如 192.168.1.1/24',
      );
    }

    final addressValue = _toInt(octets);
    final maskValue = prefix == 0
        ? 0
        : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    final network = addressValue & maskValue;
    final broadcast = network | (~maskValue & 0xFFFFFFFF);
    final total = 1 << (32 - prefix);

    final isPointToPoint = prefix == 31;
    final int usable;
    final int firstUsableValue;
    final int lastUsableValue;
    if (prefix == 32) {
      usable = 1;
      firstUsableValue = network;
      lastUsableValue = network;
    } else if (prefix == 31) {
      usable = 2;
      firstUsableValue = network;
      lastUsableValue = broadcast;
    } else {
      usable = total - 2;
      firstUsableValue = network + 1;
      lastUsableValue = broadcast - 1;
    }

    return SubnetResult(
      address: _format(addressValue),
      prefixLength: prefix,
      mask: _format(maskValue),
      networkAddress: _format(network),
      broadcastAddress: _format(broadcast),
      firstUsable: _format(firstUsableValue),
      lastUsable: _format(lastUsableValue),
      usableHosts: usable,
      totalAddresses: total,
      isPointToPoint: isPointToPoint,
    );
  }

  /// 地址是否落在网段内。
  static bool containsCidr(String cidr, String address) {
    final result = parse(cidr);
    final candidate = _toInt(_parseOctets(address.trim()));
    final mask = _prefixToMask(result.prefixLength);
    final network = _toInt(_parseOctets(result.networkAddress));
    return (candidate & mask) == network;
  }

  /// 掩码转前缀长度（例如 255.255.255.0 -> 24）。
  static int maskToPrefix(String mask) {
    final octets = _parseOctets(mask);
    final value = _toInt(octets);
    // 掩码必须是连续的 1，否则视为非法。
    final inverted = (~value) & 0xFFFFFFFF;
    if ((inverted & (inverted + 1)) != 0) {
      throw const AppException(AppErrorType.validation, '子网掩码不连续，不是合法掩码');
    }
    var prefix = 0;
    var temp = value;
    while (temp != 0) {
      prefix += temp & 1;
      temp >>= 1;
    }
    return prefix;
  }

  static int _prefixToMask(int prefix) =>
      prefix == 0 ? 0 : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;

  static List<int> _parseOctets(String value) {
    final parts = value.split('.');
    if (parts.length != 4) {
      throw const AppException(
        AppErrorType.validation,
        'IPv4 地址需为四段，例如 192.168.1.10',
      );
    }
    final octets = <int>[];
    for (final part in parts) {
      if (part.isEmpty || !RegExp(r'^\d{1,3}$').hasMatch(part)) {
        throw AppException(AppErrorType.validation, '「$part」不是合法的十进制段');
      }
      final octet = int.parse(part);
      if (octet < 0 || octet > 255) {
        throw AppException(AppErrorType.validation, '「$part」超出 0 ~ 255 范围');
      }
      octets.add(octet);
    }
    return octets;
  }

  static int _toInt(List<int> octets) =>
      (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3];

  static String _format(int value) {
    final bytes = Uint8List(4);
    bytes[0] = (value >> 24) & 0xFF;
    bytes[1] = (value >> 16) & 0xFF;
    bytes[2] = (value >> 8) & 0xFF;
    bytes[3] = value & 0xFF;
    return bytes.join('.');
  }

  /// 二进制字符串表示，便于教学展示。
  static String binary(int value) => value
      .toRadixString(2)
      .padLeft(32, '0')
      .replaceAllMapped(RegExp(r'.{8}'), (match) => '${match.group(0)} ')
      .trim();

  /// 生成随机可用 IP（用于演示，不参与业务）。
  static String randomAddressIn(SubnetResult result, Random random) {
    if (result.usableHosts <= 1) return result.address;
    final start = _toInt(_parseOctets(result.firstUsable));
    final count = result.usableHosts;
    return _format(start + random.nextInt(count));
  }
}
