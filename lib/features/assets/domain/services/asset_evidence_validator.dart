import '../../data/models/asset_draft.dart';
import 'asset_field_extractor.dart';

/// AI 结果证据校验。
///
/// 目的：模型可能「脑补」出原文不存在的实例 ID、IP 或到期时间。
/// 这里逐项回到 OCR 原文核对，任何对不上的值都会被标记为待复核，
/// 而不是静默丢弃（用户仍可在预览页确认后修正）。
class AssetEvidenceValidator {
  const AssetEvidenceValidator();

  static final RegExp _whitespace = RegExp(r'\s+');

  AssetDraft verify(
    AssetDraft draft, {
    required String ocrText,
    AssetRuleHints? hints,
  }) {
    var result = draft;
    final normalizedText = _normalize(ocrText);

    final externalId = draft.externalId?.trim();
    if (externalId != null && externalId.isNotEmpty) {
      final inHints = hints?.externalIds.any(
        (item) => item.toLowerCase() == externalId.toLowerCase(),
      );
      final inText = normalizedText.contains(_normalize(externalId));
      if (inHints == false || !inText) {
        result = result.withWarning('实例 ID「$externalId」未在识别文本中找到，请核对');
      }
    }

    for (final entry in <String, String?>{
      '公网 IP': draft.publicIp,
      '内网 IP': draft.privateIp,
    }.entries) {
      final value = entry.value?.trim();
      if (value == null || value.isEmpty) continue;
      if (!normalizedText.contains(_normalize(value))) {
        result = result.withWarning('${entry.key}「$value」未在识别文本中找到，请核对');
      }
    }

    final expiresAt = draft.expiresAt;
    if (expiresAt != null && !_dateAppearsInText(expiresAt, normalizedText)) {
      result = result.withWarning(
        '到期时间「${_formatDate(expiresAt)}」未在识别文本中找到，请核对',
      );
    }

    if (draft.assetType.supportsRenewal && expiresAt == null) {
      result = result.withWarning('未识别到到期时间，暂时无法自动生成续费提醒');
    }

    return result;
  }

  List<AssetDraft> verifyAll(
    List<AssetDraft> drafts, {
    required String ocrText,
    AssetRuleHints? hints,
  }) {
    return drafts
        .map((draft) => verify(draft, ocrText: ocrText, hints: hints))
        .toList(growable: false);
  }

  bool _dateAppearsInText(DateTime date, String normalizedText) {
    final year = date.year.toString();
    final month = date.month.toString();
    final day = date.day.toString();
    final monthPadded = month.padLeft(2, '0');
    final dayPadded = day.padLeft(2, '0');
    final needles = <String>[
      '$year-$monthPadded-$dayPadded',
      '$year-$month-$day',
      '$year/$monthPadded/$dayPadded',
      '$year/$month/$day',
      <String>[year, '年', monthPadded, '月', dayPadded, '日'].join(),
      <String>[year, '年', month, '月', day, '日'].join(),
      '$year.$monthPadded.$dayPadded',
    ];
    return needles
        .map(_normalize)
        .any((needle) => needle.isNotEmpty && normalizedText.contains(needle));
  }

  String _formatDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll(_whitespace, '')
        .replaceAll('：', ':')
        .replaceAll('，', ',');
  }
}
