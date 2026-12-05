import '../../core/services/temp_file_service.dart';
import '../../core/utils/logger_utils.dart';
import '../../features/knowledge_base/data/dao/knowledge_version_dao.dart';
import '../../features/knowledge_base/domain/services/knowledge_attachment_service.dart';

/// 启动时的存储维护结果（全部为实际删除/释放的数量）。
class StartupMaintenanceResult {
  const StartupMaintenanceResult({
    this.tempBytesFreed = 0,
    this.emptyDraftsRemoved = 0,
    this.staleDraftsRemoved = 0,
    this.orphanAttachmentsRemoved = 0,
  });

  final int tempBytesFreed;
  final int emptyDraftsRemoved;
  final int staleDraftsRemoved;
  final int orphanAttachmentsRemoved;

  bool get hasWork =>
      tempBytesFreed > 0 ||
      emptyDraftsRemoved > 0 ||
      staleDraftsRemoved > 0 ||
      orphanAttachmentsRemoved > 0;
}

/// 启动阶段的存储维护。
///
/// 执行时机：数据库就绪之后、UI 启动之前（无任何用户写入在进行）。
///
/// 只处理**可再生成或已失效**的数据：
/// - 应用临时目录中超过 24 小时的 OCR/图片中间文件；
/// - 空白草稿（1 小时前创建且标题正文均为空）；
/// - 超过 [staleDraftAge] 未更新的草稿；
/// - 已无任何文档、历史版本、草稿引用的附件文件。
///
/// 不删除：任务与执行记录、IT 资产、知识文档与历史版本、正式附件、
/// 用户主动保存的备份、MFA 数据与安全存储中的密钥。
class StartupMaintenanceService {
  StartupMaintenanceService({
    required TempFileService tempFiles,
    required KnowledgeDraftDao draftDao,
    required KnowledgeAttachmentService attachmentService,
    this.staleDraftAge = const Duration(days: 30),
  }) : _tempFiles = tempFiles,
       _draftDao = draftDao,
       _attachmentService = attachmentService;

  final TempFileService _tempFiles;
  final KnowledgeDraftDao _draftDao;
  final KnowledgeAttachmentService _attachmentService;
  final Duration staleDraftAge;

  Future<StartupMaintenanceResult> run() async {
    var tempBytes = 0;
    var emptyDrafts = 0;
    var staleDrafts = 0;
    var orphans = 0;

    try {
      tempBytes = await _tempFiles.cleanupExpired();
    } on Object catch (error) {
      LoggerUtils.w('清理过期临时文件失败：$error');
    }
    try {
      emptyDrafts = await _draftDao.deleteEmpty();
      staleDrafts = await _draftDao.deleteUpdatedBefore(
        DateTime.now().subtract(staleDraftAge),
      );
    } on Object catch (error) {
      LoggerUtils.w('清理草稿失败：$error');
    }
    try {
      orphans = await _attachmentService.purgeUnreferenced();
    } on Object catch (error) {
      LoggerUtils.w('清理孤立附件失败：$error');
    }

    final result = StartupMaintenanceResult(
      tempBytesFreed: tempBytes,
      emptyDraftsRemoved: emptyDrafts,
      staleDraftsRemoved: staleDrafts,
      orphanAttachmentsRemoved: orphans,
    );
    if (result.hasWork) {
      LoggerUtils.i(
        '启动存储维护：临时文件 ${(tempBytes / 1024).toStringAsFixed(1)}KB，'
        '空草稿 $emptyDrafts，过期草稿 $staleDrafts，孤立附件 $orphans',
      );
    }
    return result;
  }
}
