import 'package:flutter/material.dart';

import '../../data/models/knowledge_document.dart';

/// 知识分类图标映射：`iconKey` 来自数据库，具体图标由展示层决定。
IconData knowledgeCategoryIconOf(String? key) {
  switch (key) {
    case 'terminal':
      return Icons.terminal_rounded;
    case 'deployed_code':
      return Icons.view_in_ar_outlined;
    case 'grid_view':
      return Icons.grid_view_rounded;
    case 'storage':
      return Icons.storage_rounded;
    case 'language':
      return Icons.language_rounded;
    case 'cloud':
      return Icons.cloud_outlined;
    case 'lan':
      return Icons.lan_outlined;
    case 'shield':
      return Icons.shield_outlined;
    case 'account_tree':
      return Icons.account_tree_outlined;
    case 'monitoring':
      return Icons.monitor_heart_outlined;
    case 'backup':
      return Icons.backup_outlined;
    case 'code':
      return Icons.code_rounded;
    case 'report':
      return Icons.report_outlined;
    case 'rule':
      return Icons.rule_rounded;
    default:
      return Icons.folder_outlined;
  }
}

/// 知识文档类型图标。
IconData knowledgeDocumentTypeIconOf(KnowledgeDocumentType type) {
  switch (type) {
    case KnowledgeDocumentType.note:
      return Icons.description_outlined;
    case KnowledgeDocumentType.command:
      return Icons.terminal_rounded;
    case KnowledgeDocumentType.script:
      return Icons.code_rounded;
    case KnowledgeDocumentType.runbook:
      return Icons.checklist_rtl_rounded;
    case KnowledgeDocumentType.incident:
      return Icons.report_problem_outlined;
    case KnowledgeDocumentType.tutorial:
      return Icons.school_outlined;
    case KnowledgeDocumentType.reference:
      return Icons.menu_book_outlined;
    case KnowledgeDocumentType.checklist:
      return Icons.fact_check_outlined;
  }
}
