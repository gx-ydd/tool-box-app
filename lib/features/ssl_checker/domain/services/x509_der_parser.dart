import 'dart:typed_data';

/// 极简 DER 解析结果（仅提取证书中平台 API 未暴露的字段）。
class X509DerInfo {
  const X509DerInfo({
    this.dnsNames = const <String>[],
    this.ipAddresses = const <String>[],
    this.serialNumber,
  });

  final List<String> dnsNames;
  final List<String> ipAddresses;
  final String? serialNumber;
}

/// 证书 DER 解析器。
///
/// `dart:io` 的 [X509Certificate] 只暴露 subject / issuer / 有效期 / 指纹，
/// 不提供 SAN（Subject Alternative Name）与序列号，这里做最小范围的 ASN.1 解析。
///
/// 解析失败时返回空结果，由调用方展示「未知」，绝不臆造证书信息。
class X509DerParser {
  X509DerParser._();

  /// SAN 扩展 OID。
  static const String _sanOid = '2.5.29.17';

  static X509DerInfo parse(Uint8List der) {
    try {
      final root = _Tlv.read(der, 0);
      if (root == null || root.tag != 0x30) return const X509DerInfo();
      final certificate = _children(der, root);
      if (certificate.isEmpty) return const X509DerInfo();
      final tbs = certificate.first;
      if (tbs.tag != 0x30) return const X509DerInfo();
      final tbsChildren = _children(der, tbs);
      if (tbsChildren.isEmpty) return const X509DerInfo();

      var index = 0;
      if (tbsChildren[index].tag == 0xA0) index++;
      String? serialNumber;
      if (index < tbsChildren.length && tbsChildren[index].tag == 0x02) {
        serialNumber = _hex(der, tbsChildren[index]);
        index++;
      }

      final dnsNames = <String>[];
      final ipAddresses = <String>[];
      // 扩展位于 tbsCertificate 末尾，标签为 [3] EXPLICIT。
      for (var i = tbsChildren.length - 1; i >= index; i--) {
        if (tbsChildren[i].tag != 0xA3) continue;
        final extensionSequence = _children(der, tbsChildren[i]);
        if (extensionSequence.isEmpty) continue;
        final extensions = _children(der, extensionSequence.first);
        for (final extension in extensions) {
          if (extension.tag != 0x30) continue;
          final parts = _children(der, extension);
          if (parts.length < 2) continue;
          final oid = _oid(der, parts.first);
          if (oid != _sanOid) continue;
          // 最后一个元素是 extnValue OCTET STRING。
          final value = parts.last;
          if (value.tag != 0x04) continue;
          final inner = _Tlv.read(der, value.contentStart);
          if (inner == null || inner.tag != 0x30) continue;
          for (final name in _children(der, inner)) {
            // GeneralName: dNSName [2] primitive, iPAddress [7] primitive.
            if (name.tag == 0x82) {
              dnsNames.add(
                String.fromCharCodes(
                  der.sublist(name.contentStart, name.end),
                ).toLowerCase(),
              );
            } else if (name.tag == 0x87) {
              final bytes = der.sublist(name.contentStart, name.end);
              if (bytes.length == 4) {
                ipAddresses.add(bytes.join('.'));
              } else if (bytes.length == 16) {
                final groups = <String>[];
                for (var i = 0; i < 16; i += 2) {
                  groups.add(
                    ((bytes[i] << 8) | bytes[i + 1])
                        .toRadixString(16)
                        .padLeft(4, '0'),
                  );
                }
                ipAddresses.add(groups.join(':'));
              }
            }
          }
        }
        break;
      }

      return X509DerInfo(
        dnsNames: dnsNames,
        ipAddresses: ipAddresses,
        serialNumber: serialNumber,
      );
    } on Object {
      return const X509DerInfo();
    }
  }

  static List<_Tlv> _children(Uint8List data, _Tlv parent) {
    final result = <_Tlv>[];
    var offset = parent.contentStart;
    while (offset < parent.end) {
      final child = _Tlv.read(data, offset);
      if (child == null) break;
      result.add(child);
      offset = child.end;
    }
    return result;
  }

  static String _hex(Uint8List data, _Tlv tlv) {
    final bytes = data.sublist(tlv.contentStart, tlv.end);
    return bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
  }

  static String _oid(Uint8List data, _Tlv tlv) {
    if (tlv.tag != 0x06) return '';
    final bytes = data.sublist(tlv.contentStart, tlv.end);
    if (bytes.isEmpty) return '';
    final parts = <String>[];
    var value = 0;
    for (final byte in bytes) {
      value = (value << 7) | (byte & 0x7F);
      if ((byte & 0x80) == 0) {
        if (parts.isEmpty) {
          parts.add('${value ~/ 40}');
          parts.add('${value % 40}');
        } else {
          parts.add('$value');
        }
        value = 0;
      }
    }
    return parts.join('.');
  }
}

class _Tlv {
  const _Tlv({
    required this.tag,
    required this.contentStart,
    required this.end,
  });

  final int tag;
  final int contentStart;
  final int end;

  static _Tlv? read(Uint8List data, int offset) {
    if (offset < 0 || offset >= data.length) return null;
    final tag = data[offset];
    var cursor = offset + 1;
    if (cursor >= data.length) return null;
    var length = data[cursor];
    cursor++;
    if ((length & 0x80) != 0) {
      final byteCount = length & 0x7F;
      if (byteCount == 0 || byteCount > 4) return null;
      length = 0;
      for (var i = 0; i < byteCount; i++) {
        if (cursor >= data.length) return null;
        length = (length << 8) | data[cursor];
        cursor++;
      }
    }
    final end = cursor + length;
    if (end > data.length) return null;
    return _Tlv(tag: tag, contentStart: cursor, end: end);
  }
}
