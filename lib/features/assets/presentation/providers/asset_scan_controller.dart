import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/services/image_source_service.dart';
import '../../../../core/utils/logger_utils.dart';
import '../../data/models/asset_draft.dart';
import '../../domain/services/asset_ai_parser.dart';
import '../../domain/services/asset_import_service.dart';
import '../../domain/services/asset_recognition_service.dart';
import 'asset_providers.dart';

/// 资产识别页面状态。
class AssetScanState {
  const AssetScanState({
    this.stage = RecognitionStage.idle,
    this.imagePath,
    this.source = AssetImageSource.gallery,
    this.local,
    this.text = '',
    this.drafts = const <AssetDraft>[],
    this.batchId,
    this.errorMessage,
    this.aiRawResponse,
    this.warnings = const <String>[],
    this.importing = false,
    this.allowDuplicateCreation = false,
    this.createRenewalTasks = true,
    this.statistics,
  });

  final RecognitionStage stage;
  final String? imagePath;
  final AssetImageSource source;
  final LocalRecognitionResult? local;

  /// 允许用户编辑/脱敏后再发送给 AI 的文本。
  final String text;

  final List<AssetDraft> drafts;

  /// 识别批次 ID，创建于 AI 分析成功之后。
  final String? batchId;

  final String? errorMessage;

  /// AI 返回非 JSON 时的原始内容，供用户在界面上查看并反馈。
  final String? aiRawResponse;

  final List<String> warnings;

  /// 导入进行中，用于禁用按钮防止重复提交。
  final bool importing;

  /// 是否允许创建「同名同 IP 但无外部 ID」的疑似重复资产。
  final bool allowDuplicateCreation;

  /// 导入后是否为有到期时间的资产自动创建续费提醒。
  final bool createRenewalTasks;

  /// V2 分析统计指标（OCR 字符数/压缩比/Token/批次进度等）。
  final AnalysisStatistics? statistics;

  bool get isBusy =>
      stage == RecognitionStage.recognizing ||
      stage == RecognitionStage.parsingLayout ||
      stage == RecognitionStage.analyzing ||
      importing;

  bool get canAnalyze =>
      stage == RecognitionStage.awaitingApproval &&
      text.trim().isNotEmpty &&
      !isBusy;

  bool get hasDrafts => drafts.isNotEmpty;

  int get selectedCount =>
      drafts.where((draft) => draft.selected && draft.canImport).length;

  /// OCR 原文被用户修改过（需要连同坐标一起丢弃，避免脱敏失效）。
  bool get textEdited {
    final local = this.local;
    if (local == null) return false;
    return text.trim() != local.ocrResult.rawText.trim();
  }

  AssetScanState copyWith({
    RecognitionStage? stage,
    String? Function()? imagePath,
    AssetImageSource? source,
    LocalRecognitionResult? Function()? local,
    String? text,
    List<AssetDraft>? drafts,
    String? Function()? batchId,
    String? Function()? errorMessage,
    String? Function()? aiRawResponse,
    List<String>? warnings,
    bool? importing,
    bool? allowDuplicateCreation,
    bool? createRenewalTasks,
    AnalysisStatistics? Function()? statistics,
  }) {
    return AssetScanState(
      stage: stage ?? this.stage,
      imagePath: imagePath != null ? imagePath() : this.imagePath,
      source: source ?? this.source,
      local: local != null ? local() : this.local,
      text: text ?? this.text,
      drafts: drafts ?? this.drafts,
      batchId: batchId != null ? batchId() : this.batchId,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
      aiRawResponse: aiRawResponse != null
          ? aiRawResponse()
          : this.aiRawResponse,
      warnings: warnings ?? this.warnings,
      importing: importing ?? this.importing,
      allowDuplicateCreation:
          allowDuplicateCreation ?? this.allowDuplicateCreation,
      createRenewalTasks: createRenewalTasks ?? this.createRenewalTasks,
      statistics: statistics != null ? statistics() : this.statistics,
    );
  }
}

/// 导入结果（含自动创建提醒任务的情况）。
class AssetImportOutcome {
  const AssetImportOutcome({
    required this.summary,
    required this.taskMessages,
    required this.createdTasks,
  });

  final AssetImportSummary summary;
  final List<String> taskMessages;
  final int createdTasks;
}

/// 资产识别流程状态管理。
///
/// 阶段严格串行：选图 → 本地 OCR → 用户确认文本 → AI 分析 → 预览导入。
/// 每个网络阶段都通过 [AssetScanState.isBusy] 阻止重复提交。
class AssetScanController extends Notifier<AssetScanState> {
  @override
  AssetScanState build() => const AssetScanState();

  /// 拍照或从相册选择，随后立即执行本地识别。
  Future<void> pickImage(AssetImageSource source) async {
    if (state.isBusy) return;
    final picker = ref.read(imageSourceServiceProvider);
    try {
      final file = source == AssetImageSource.camera
          ? await picker.takePhoto()
          : await picker.pickFromGallery();
      if (file == null) return;
      final path = await picker.persistToTemp(file);
      await _recognize(path, source);
    } on AppException catch (error) {
      state = state.copyWith(
        stage: RecognitionStage.failed,
        errorMessage: () => error.message,
      );
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('选择图片失败', error: error, stackTrace: stackTrace);
      state = state.copyWith(
        stage: RecognitionStage.failed,
        errorMessage: () => '选择图片失败，请重试',
      );
    }
  }

  /// 重新执行本地识别（例如裁剪后）。
  Future<void> reRecognize() async {
    final path = state.imagePath;
    if (path == null || state.isBusy) return;
    await _recognize(path, state.source);
  }

  /// 裁剪当前图片后重新识别。
  Future<void> cropCurrent() async {
    final path = state.imagePath;
    if (path == null || state.isBusy) return;
    final picker = ref.read(imageSourceServiceProvider);
    try {
      final cropped = await picker.crop(path);
      if (cropped == null) return;
      await _recognize(cropped, state.source);
    } on AppException catch (error) {
      state = state.copyWith(errorMessage: () => error.message);
    }
  }

  Future<void> _recognize(String path, AssetImageSource source) async {
    final previous = state.imagePath;
    final picker = ref.read(imageSourceServiceProvider);
    final tempFiles = ref.read(tempFileServiceProvider);
    // 当前图片在识别期间不允许被缓存清理删除。
    tempFiles.markActive(path);
    if (previous != null && previous != path) {
      tempFiles.unmarkActive(previous);
      await picker.deleteQuietly(previous);
    }

    state = state.copyWith(
      stage: RecognitionStage.recognizing,
      imagePath: () => path,
      source: source,
      local: () => null,
      text: '',
      drafts: const <AssetDraft>[],
      batchId: () => null,
      errorMessage: () => null,
      aiRawResponse: () => null,
      warnings: const <String>[],
      statistics: () => null,
    );

    try {
      final service = ref.read(assetRecognitionServiceProvider);
      final local = await service.recognizeLocal(path);
      state = state.copyWith(
        stage: RecognitionStage.awaitingApproval,
        local: () => local,
        text: local.ocrResult.rawText.trim(),
      );
    } on AppException catch (error) {
      state = state.copyWith(
        stage: RecognitionStage.failed,
        errorMessage: () => error.message,
      );
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('本地 OCR 失败', error: error, stackTrace: stackTrace);
      state = state.copyWith(
        stage: RecognitionStage.failed,
        errorMessage: () => '本地文字识别失败，请重试',
      );
    }
  }

  void updateText(String value) {
    state = state.copyWith(text: value, errorMessage: () => null);
  }

  void updateDraft(AssetDraft draft) {
    state = state.copyWith(
      drafts: state.drafts
          .map((item) => item.localId == draft.localId ? draft : item)
          .toList(growable: false),
    );
  }

  void toggleSelected(String localId) {
    state = state.copyWith(
      drafts: state.drafts
          .map(
            (item) => item.localId == localId
                ? item.copyWith(selected: !item.selected)
                : item,
          )
          .toList(growable: false),
    );
  }

  void setAllSelected(bool selected) {
    state = state.copyWith(
      drafts: state.drafts
          .map(
            (item) => item.canImport ? item.copyWith(selected: selected) : item,
          )
          .toList(growable: false),
    );
  }

  void removeDraft(String localId) {
    state = state.copyWith(
      drafts: state.drafts
          .where((item) => item.localId != localId)
          .toList(growable: false),
    );
  }

  void setAllowDuplicateCreation(bool value) {
    state = state.copyWith(allowDuplicateCreation: value);
  }

  void setCreateRenewalTasks(bool value) {
    state = state.copyWith(createRenewalTasks: value);
  }

  /// 用户确认后调用 AI 做结构化分析。
  ///
  /// 返回是否成功；失败原因写入 `errorMessage`，保留当前阶段便于重试。
  Future<bool> analyze() async {
    final local = state.local;
    if (local == null || state.isBusy) return false;

    final configured = await ref.read(aiConfigRepositoryProvider).isReady();
    if (!configured) {
      state = state.copyWith(
        errorMessage: () => '尚未配置 AI 服务，请先到「设置 - AI 服务配置」完成配置',
      );
      return false;
    }

    state = state.copyWith(
      stage: RecognitionStage.analyzing,
      errorMessage: () => null,
      aiRawResponse: () => null,
    );

    try {
      final service = ref.read(assetRecognitionServiceProvider);
      final result = await service.analyze(
        local: local,
        userApproved: true,
        approvedText: state.textEdited ? state.text : null,
      );

      final warnings = <String>[...state.warnings, ...result.warnings];
      final batchId = await ref
          .read(assetImportServiceProvider)
          .createBatch(
            source: state.source.name,
            ocrEngine: local.ocrResult.engine,
            tokenCount: local.tokenCount,
            rowCount: local.rowCount,
            assetCount: result.drafts.length,
            warnings: warnings,
          );

      state = state.copyWith(
        stage: RecognitionStage.completed,
        drafts: result.drafts,
        batchId: () => batchId,
        warnings: warnings,
        statistics: () => result.statistics,
      );
      return true;
    } on AssetAiFormatException catch (error) {
      state = state.copyWith(
        stage: RecognitionStage.awaitingApproval,
        errorMessage: () => error.message,
        aiRawResponse: () => error.rawResponse,
      );
      return false;
    } on AppException catch (error) {
      state = state.copyWith(
        stage: RecognitionStage.awaitingApproval,
        errorMessage: () => error.message,
      );
      return false;
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('AI 分析失败', error: error, stackTrace: stackTrace);
      state = state.copyWith(
        stage: RecognitionStage.awaitingApproval,
        errorMessage: () => 'AI 分析失败，请稍后重试',
      );
      return false;
    }
  }

  /// 导入勾选的资产，并按需生成续费提醒任务。
  Future<AssetImportOutcome?> importSelected() async {
    final batchId = state.batchId;
    if (batchId == null || state.importing) return null;

    state = state.copyWith(importing: true, errorMessage: () => null);
    try {
      final summary = await ref
          .read(assetImportServiceProvider)
          .importDrafts(
            state.drafts,
            batchId: batchId,
            allowCreateForPossibleDuplicates: state.allowDuplicateCreation,
          );

      final taskMessages = <String>[];
      var createdTasks = 0;
      if (state.createRenewalTasks) {
        final repository = ref.read(assetRepositoryProvider);
        final linkService = ref.read(assetTaskLinkServiceProvider);
        for (final item in summary.items) {
          if (item.status != AssetImportStatus.created &&
              item.status != AssetImportStatus.updated) {
            continue;
          }
          final assetId = item.assetId;
          if (assetId == null) continue;
          final asset = await repository.findById(assetId);
          if (asset == null ||
              !asset.assetType.supportsRenewal ||
              asset.expiresAt == null) {
            continue;
          }
          try {
            final task = await linkService.createRenewalTask(asset);
            createdTasks++;
            taskMessages.add('${asset.name}：已创建提醒「${task.title}」');
          } on AppException catch (error) {
            taskMessages.add('${asset.name}：${error.message}');
          }
        }
      }

      ref
        ..invalidate(assetListProvider)
        ..invalidate(assetTypeCountsProvider)
        ..invalidate(assetDetailProvider)
        ..invalidate(assetLinkedTasksProvider);

      state = state.copyWith(importing: false, stage: RecognitionStage.idle);
      return AssetImportOutcome(
        summary: summary,
        taskMessages: taskMessages,
        createdTasks: createdTasks,
      );
    } on AppException catch (error) {
      state = state.copyWith(
        importing: false,
        errorMessage: () => error.message,
      );
      return null;
    } on Object catch (error, stackTrace) {
      LoggerUtils.e('资产导入失败', error: error, stackTrace: stackTrace);
      state = state.copyWith(
        importing: false,
        errorMessage: () => '资产导入失败，请重试',
      );
      return null;
    }
  }

  /// 清空状态并清理临时图片。
  Future<void> reset() async {
    final path = state.imagePath;
    state = const AssetScanState();
    if (path != null) {
      // 显式离开识别流程后立即释放临时文件，避免用户在相册/相机往返时堆积。
      ref.read(tempFileServiceProvider).unmarkActive(path);
      await ref.read(imageSourceServiceProvider).deleteQuietly(path);
    }
  }
}

final NotifierProvider<AssetScanController, AssetScanState>
assetScanControllerProvider =
    NotifierProvider<AssetScanController, AssetScanState>(
      AssetScanController.new,
    );
