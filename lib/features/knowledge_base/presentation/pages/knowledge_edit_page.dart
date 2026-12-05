import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/providers/app_providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/id_utils.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/knowledge_attachment.dart';
import '../../data/models/knowledge_category.dart';
import '../../data/models/knowledge_document.dart';
import '../../data/models/knowledge_version.dart';
import '../../domain/services/knowledge_document_service.dart';
import '../widgets/knowledge_markdown_view.dart';

/// 知识文档编辑页：Markdown 编辑 + 预览、草稿自动保存、版本与结构化模板。
class KnowledgeEditPage extends ConsumerStatefulWidget {
  const KnowledgeEditPage({
    super.key,
    this.documentId,
    this.initialCategoryId,
    this.draftId,
  });

  final String? documentId;

  /// 新建文档时预选的分类（从分类详情页进入）。
  final String? initialCategoryId;

  /// 恢复指定草稿（从草稿列表进入）。为空时使用新生成的草稿 ID。
  final String? draftId;

  @override
  ConsumerState<KnowledgeEditPage> createState() => _KnowledgeEditPageState();
}

class _KnowledgeEditPageState extends ConsumerState<KnowledgeEditPage> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _summary = TextEditingController();
  final TextEditingController _content = TextEditingController();
  final TextEditingController _tags = TextEditingController();
  final TextEditingController _codeLanguage = TextEditingController();
  final Map<String, TextEditingController> _metadata =
      <String, TextEditingController>{};

  KnowledgeDocument? _document;
  List<KnowledgeCategory> _categories = const <KnowledgeCategory>[];
  List<KnowledgeAttachment> _attachments = const <KnowledgeAttachment>[];
  KnowledgeDocumentType _type = KnowledgeDocumentType.note;
  String _categoryId = KnowledgeCategory.otherId;
  bool _aiAccess = false;
  bool _favorite = false;
  bool _pinned = false;
  bool _previewMode = false;
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  Timer? _draftTimer;
  String _draftId = '';
  bool _initialized = false;

  bool get _isEditing => widget.documentId != null;

  /// 结构化模板字段。
  static const Map<KnowledgeDocumentType, List<({String key, String label})>>
  _structuredFields =
      <KnowledgeDocumentType, List<({String key, String label})>>{
        KnowledgeDocumentType.incident: <({String key, String label})>[
          (key: 'occurred_at', label: '故障发生时间'),
          (key: 'impact', label: '影响范围'),
          (key: 'symptom', label: '故障现象'),
          (key: 'investigation', label: '排查过程'),
          (key: 'root_cause', label: '根本原因'),
          (key: 'solution', label: '解决方案'),
          (key: 'recovered_at', label: '恢复时间'),
          (key: 'follow_up', label: '后续优化措施'),
        ],
        KnowledgeDocumentType.runbook: <({String key, String label})>[
          (key: 'purpose', label: '操作目的'),
          (key: 'environment', label: '适用环境'),
          (key: 'prerequisites', label: '前置条件'),
          (key: 'steps', label: '操作步骤'),
          (key: 'verification', label: '验证方式'),
          (key: 'risks', label: '风险说明'),
          (key: 'rollback', label: '回滚方案'),
        ],
        KnowledgeDocumentType.checklist: <({String key, String label})>[
          (key: 'items', label: '检查项（每行一项）'),
        ],
      };

  @override
  void initState() {
    super.initState();
    _draftId = widget.draftId ?? IdUtils.next();
    _load();
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _title.dispose();
    _summary.dispose();
    _content.dispose();
    _tags.dispose();
    _codeLanguage.dispose();
    for (final controller in _metadata.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final categories = await ref
        .read(knowledgeCategoryServiceProvider)
        .flat(onlyEnabled: true);
    KnowledgeDocument? document;
    if (_isEditing) {
      document = await ref
          .read(knowledgeDocumentServiceProvider)
          .findById(widget.documentId!);
    }
    if (!mounted) return;
    if (_isEditing && document == null) {
      setState(() {
        _loading = false;
        _error = '文档不存在或已被删除';
      });
      return;
    }
    setState(() {
      _categories = categories;
      _document = document;
      if (document != null) {
        _title.text = document.title;
        _summary.text = document.summary ?? '';
        _content.text = document.content;
        _type = document.documentType;
        _categoryId = document.categoryId;
        _aiAccess = document.aiAccessEnabled;
        _favorite = document.isFavorite;
        _pinned = document.isPinned;
        _codeLanguage.text = document.codeLanguage ?? '';
        for (final entry in document.metadata.entries) {
          _setMetadataValue(
            entry.key,
            entry.value is List
                ? (entry.value as List).join('\n')
                : '${entry.value}',
          );
        }
      } else if (categories.isNotEmpty) {
        _categoryId = categories.first.id;
      }
      final initialCategoryId = widget.initialCategoryId;
      if (document == null && initialCategoryId != null) {
        final matched = categories.where(
          (item) => item.id == initialCategoryId,
        );
        if (matched.isNotEmpty) _categoryId = matched.first.id;
      }
      _loading = false;
    });
    _ensureMetadataControllers();
    if (document != null) {
      final tags = await ref
          .read(knowledgeTagDaoProvider)
          .tagsOfDocument(document.id);
      final attachments = await ref
          .read(knowledgeAttachmentServiceProvider)
          .listByDocument(document.id);
      if (!mounted) return;
      setState(() {
        _tags.text = tags.map((tag) => tag.name).join('，');
        _attachments = attachments;
      });
    }
    await _restoreDraftIfNeeded();
    _startAutosave();
    _initialized = true;
    // 监听内容变化以标记未保存状态。
    for (final controller in <TextEditingController>[
      _title,
      _summary,
      _content,
      _tags,
      _codeLanguage,
    ]) {
      controller.addListener(_markDirty);
    }
  }

  void _markDirty() {
    if (!_dirty && _initialized) {
      setState(() => _dirty = true);
    }
  }

  /// 写入结构化字段值：复用已有 controller，或新建并注册脏标记监听。
  /// 统一走这里可避免覆盖旧实例造成泄漏与监听丢失，也避免重复 addListener。
  void _setMetadataValue(String key, String text) {
    final existing = _metadata[key];
    if (existing != null) {
      if (existing.text != text) existing.text = text;
      return;
    }
    _metadata[key] = TextEditingController(text: text)..addListener(_markDirty);
  }

  void _ensureMetadataControllers() {
    for (final field
        in _structuredFields[_type] ?? const <({String key, String label})>[]) {
      if (!_metadata.containsKey(field.key)) {
        _metadata[field.key] = TextEditingController()..addListener(_markDirty);
      }
    }
  }

  void _startAutosave() {
    _draftTimer?.cancel();
    final seconds = ref
        .read(appSettingsServiceProvider)
        .knowledgeAutoSaveSeconds;
    if (seconds <= 0) return;
    _draftTimer = Timer.periodic(Duration(seconds: seconds), (_) {
      if (!_dirty) return;
      unawaited(_saveDraft());
    });
  }

  Future<void> _restoreDraftIfNeeded() async {
    final draftDao = ref.read(knowledgeDraftDaoProvider);
    final draft = _isEditing
        ? await draftDao.findByDocument(widget.documentId!)
        : await draftDao.findById(_draftId);
    if (draft == null || draft.isEmpty || !mounted) return;
    // 从草稿列表明确进入时直接恢复，不再二次询问。
    if (widget.draftId != null) {
      _applyDraft(draft);
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title: '发现未保存的草稿',
      message: '上次编辑（${draft.updatedAt.toLocal()}）的内容尚未正式保存，是否继续编辑草稿？',
      confirmText: '恢复草稿',
      cancelText: '放弃草稿',
    );
    if (!confirmed) {
      await draftDao.delete(draft.id);
      return;
    }
    _applyDraft(draft);
  }

  /// 把草稿内容写入编辑器（不触发二次确认）。
  void _applyDraft(KnowledgeDraft draft) {
    if (!mounted) return;
    setState(() {
      _draftId = draft.id;
      _title.text = draft.title;
      _summary.text = draft.summary ?? '';
      _content.text = draft.content;
      _type = draft.documentType;
      if (draft.categoryId != null) _categoryId = draft.categoryId!;
      _tags.text = draft.tags.join('，');
      final metadata = draft.metadata;
      for (final entry in metadata.entries) {
        _setMetadataValue(
          entry.key,
          entry.value is List
              ? (entry.value as List).join('\n')
              : '${entry.value}',
        );
      }
      _dirty = true;
    });
  }

  Map<String, dynamic> _buildMetadata() {
    final result = <String, dynamic>{};
    for (final entry in _metadata.entries) {
      final text = entry.value.text.trim();
      if (text.isEmpty) continue;
      result[entry.key] = entry.key == 'items'
          ? text
                .split('\n')
                .map((item) => item.trim())
                .where((item) => item.isNotEmpty)
                .toList()
          : text;
    }
    return result;
  }

  List<String> get _tagNames => _tags.text
      .split(RegExp(r'[，,]'))
      .map((item) => item.trim())
      .where((item) => item.isNotEmpty)
      .toSet()
      .take(AppConstants.maxKnowledgeTags)
      .toList(growable: false);

  Future<void> _saveDraft() async {
    if (!_dirty) return;
    try {
      await ref
          .read(knowledgeDraftDaoProvider)
          .save(
            KnowledgeDraft(
              id: _draftId,
              documentId: widget.documentId,
              baseRevision: _document?.revision,
              categoryId: _categoryId,
              title: _title.text,
              summary: _summary.text,
              content: _content.text,
              documentType: _type,
              metadata: _buildMetadata(),
              tags: _tagNames,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ),
          );
      if (mounted) setState(() => _dirty = false);
    } on Object {
      // 自动保存失败不打断编辑，下次保存会继续重试。
    }
  }

  void _generateStructuredContent() {
    final generated = KnowledgeDocumentService.buildStructuredMarkdown(
      _type,
      _buildMetadata(),
      _content.text,
    );
    if (generated.trim().isEmpty) {
      showAppSnack(context, '请先填写结构化字段或正文', isError: true);
      return;
    }
    setState(() {
      _content.text = generated;
      _dirty = true;
    });
    showAppSnack(context, '已根据结构化字段生成正文，可继续调整');
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final service = ref.read(knowledgeDocumentServiceProvider);
    final input = KnowledgeDocumentInput(
      title: _title.text,
      categoryId: _categoryId,
      summary: _summary.text,
      content: _content.text,
      documentType: _type,
      codeLanguage: _codeLanguage.text,
      metadata: _buildMetadata(),
      tagNames: _tagNames,
      isFavorite: _favorite,
      isPinned: _pinned,
      aiAccessEnabled: _aiAccess,
    );
    try {
      if (_isEditing) {
        await service.update(
          document: _document!,
          input: input,
          baseRevision: _document!.revision,
        );
      } else {
        await service.create(input);
      }
      await ref.read(knowledgeDraftDaoProvider).delete(_draftId);
      if (widget.documentId != null) {
        await ref
            .read(knowledgeDraftDaoProvider)
            .deleteByDocument(widget.documentId!);
      }
      if (!mounted) return;
      showAppSnack(context, _isEditing ? '文档已更新' : '文档已创建');
      Navigator.of(context).pop(true);
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    }
  }

  Future<void> _attachFile() async {
    final document = _document;
    if (document == null) {
      showAppSnack(context, '请先保存文档后再添加附件', isError: true);
      return;
    }
    try {
      final files = await FilePicker.pickFiles();
      final path = files.isEmpty ? null : files.single.path;
      if (path == null) return;
      await ref
          .read(knowledgeAttachmentServiceProvider)
          .attach(documentId: document.id, sourcePath: path);
      final attachments = await ref
          .read(knowledgeAttachmentServiceProvider)
          .listByDocument(document.id);
      if (!mounted) return;
      setState(() => _attachments = attachments);
      showAppSnack(context, '附件已添加');
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑文档' : '新增文档'),
        actions: <Widget>[
          IconButton(
            tooltip: _previewMode ? '编辑' : '预览',
            onPressed: () => setState(() => _previewMode = !_previewMode),
            icon: Icon(
              _previewMode ? Icons.edit_outlined : Icons.visibility_outlined,
            ),
          ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : '保存'),
          ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : _error != null && _document == null && _isEditing
          ? ErrorState(message: _error!)
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: <Widget>[
                if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer.withValues(
                        alpha: 0.6,
                      ),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    ),
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                if (!_previewMode) ...<Widget>[
                  TextField(
                    controller: _title,
                    maxLength: AppConstants.maxKnowledgeTitleLength,
                    decoration: const InputDecoration(
                      labelText: '标题',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _categoryId,
                          decoration: const InputDecoration(labelText: '分类'),
                          items: _categories
                              .map(
                                (item) => DropdownMenuItem<String>(
                                  value: item.id,
                                  child: Text(
                                    item.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value == null) return;
                            setState(() => _categoryId = value);
                            _markDirty();
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: DropdownButtonFormField<KnowledgeDocumentType>(
                          isExpanded: true,
                          initialValue: _type,
                          decoration: const InputDecoration(labelText: '类型'),
                          items: KnowledgeDocumentType.values
                              .map(
                                (item) =>
                                    DropdownMenuItem<KnowledgeDocumentType>(
                                      value: item,
                                      child: Text(item.label),
                                    ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value == null) return;
                            setState(() {
                              _type = value;
                              _ensureMetadataControllers();
                            });
                            _markDirty();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _summary,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: '摘要（可选）',
                      hintText: '留空时自动截取正文开头',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _tags,
                    decoration: const InputDecoration(
                      labelText: '标签',
                      hintText: '用逗号分隔，例如 nginx,https',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _codeLanguage,
                    decoration: const InputDecoration(
                      labelText: '主要代码语言（可选）',
                      hintText: '例如 bash、yaml',
                    ),
                  ),
                  if (_structuredFields[_type] != null) ...<Widget>[
                    const Divider(height: AppSpacing.xl),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '结构化字段',
                            style: theme.textTheme.titleSmall,
                          ),
                        ),
                        TextButton(
                          onPressed: _generateStructuredContent,
                          child: const Text('生成正文'),
                        ),
                      ],
                    ),
                    for (final field in _structuredFields[_type]!) ...<Widget>[
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _metadata[field.key],
                        maxLines: field.key == 'steps' ? 6 : 3,
                        decoration: InputDecoration(labelText: field.label),
                      ),
                    ],
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Markdown 正文',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        '${_content.text.length} 字符',
                        style: theme.textTheme.labelSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _content,
                    minLines: 12,
                    maxLines: 30,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      height: 1.5,
                    ),
                    decoration: const InputDecoration(
                      hintText:
                          '# 标题\n\n命令示例：\n```bash\nsystemctl status nginx\n```',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('允许 AI 读取'),
                    subtitle: const Text('默认关闭；开启后 AI 检索可能引用该文档内容'),
                    value: _aiAccess,
                    onChanged: (value) => setState(() => _aiAccess = value),
                  ),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('收藏'),
                          value: _favorite,
                          onChanged: (value) =>
                              setState(() => _favorite = value),
                        ),
                      ),
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('置顶'),
                          value: _pinned,
                          onChanged: (value) => setState(() => _pinned = value),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: AppSpacing.xl),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text('附件', style: theme.textTheme.titleSmall),
                      ),
                      TextButton.icon(
                        onPressed: _attachFile,
                        icon: const Icon(Icons.attach_file_rounded, size: 18),
                        label: const Text('添加'),
                      ),
                    ],
                  ),
                  if (_attachments.isEmpty)
                    Text(
                      '附件保存在应用私有目录，不会写入数据库。'
                      '单文件上限 ${AppConstants.maxKnowledgeAttachmentBytes ~/ (1024 * 1024)}MB。',
                      style: theme.textTheme.bodySmall,
                    )
                  else
                    for (final attachment in _attachments)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.attach_file_rounded),
                        title: Text(attachment.name),
                        subtitle: Text(attachment.file?.displaySize ?? ''),
                        trailing: IconButton(
                          tooltip: '移除',
                          onPressed: () async {
                            final document = _document;
                            if (document == null) return;
                            await ref
                                .read(knowledgeAttachmentServiceProvider)
                                .detach(
                                  documentId: document.id,
                                  fileId: attachment.fileId,
                                );
                            final list = await ref
                                .read(knowledgeAttachmentServiceProvider)
                                .listByDocument(document.id);
                            if (!mounted) return;
                            setState(() => _attachments = list);
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ),
                ] else ...<Widget>[
                  Text(
                    _title.text.trim().isEmpty ? '（未命名文档）' : _title.text,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  KnowledgeMarkdownView(content: _content.text),
                ],
              ],
            ),
    );
  }
}
