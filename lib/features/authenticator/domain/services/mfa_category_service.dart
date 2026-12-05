import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/utils/id_utils.dart';
import '../../data/dao/mfa_category_dao.dart';
import '../../data/models/mfa_category.dart';

/// MFA 分类业务服务。
class MfaCategoryService {
  MfaCategoryService({required MfaCategoryDao dao}) : _dao = dao;

  final MfaCategoryDao _dao;

  static const int maxNameLength = 20;

  Future<List<MfaCategory>> all() => _dao.listAll();

  Future<List<MfaCategory>> enabled() => _dao.listAll(onlyEnabled: true);

  Future<MfaCategory?> findById(String id) => _dao.findById(id);

  /// 读取分类；不存在或已停用时抛出可读异常。
  Future<MfaCategory> requireEnabled(String id) async {
    final category = await _dao.findById(id);
    if (category == null) {
      throw const AppException(AppErrorType.validation, 'MFA 分类不存在');
    }
    if (!category.isEnabled && !category.isOther) {
      throw const AppException(AppErrorType.validation, '该 MFA 分类已停用');
    }
    return category;
  }

  Future<MfaCategory> create({
    required String name,
    String? description,
    String? iconKey,
    String? color,
  }) async {
    final normalized = _validateName(name);
    final existing = await _dao.findByNormalizedName(normalized);
    if (existing != null) {
      throw const AppException(AppErrorType.validation, '已存在同名分类');
    }
    final now = DateTime.now();
    final category = MfaCategory(
      id: IdUtils.next(),
      name: name.trim(),
      normalizedName: normalized,
      description: description?.trim().isEmpty ?? true
          ? null
          : description!.trim(),
      iconKey: iconKey,
      color: color,
      sortOrder: await _dao.nextSortOrder(),
      isSystem: false,
      isEnabled: true,
      createdAt: now,
      updatedAt: now,
    );
    await _dao.insert(category);
    return category;
  }

  Future<MfaCategory> update({
    required String id,
    required String name,
    String? description,
    String? iconKey,
    String? color,
  }) async {
    final current = await _dao.findById(id);
    if (current == null) {
      throw const AppException(AppErrorType.validation, 'MFA 分类不存在');
    }
    final normalized = _validateName(name);
    if (normalized != current.normalizedName) {
      final existing = await _dao.findByNormalizedName(normalized);
      if (existing != null && existing.id != id) {
        throw const AppException(AppErrorType.validation, '已存在同名分类');
      }
    }
    final updated = current.copyWith(
      name: name.trim(),
      normalizedName: normalized,
      description: () =>
          description?.trim().isEmpty ?? true ? null : description!.trim(),
      iconKey: () => iconKey,
      color: () => color,
      updatedAt: DateTime.now(),
    );
    await _dao.update(updated);
    return updated;
  }

  /// 启用/停用分类；“其他”分类不允许停用。
  Future<void> setEnabled(String id, bool enabled) async {
    final current = await _dao.findById(id);
    if (current == null) {
      throw const AppException(AppErrorType.validation, 'MFA 分类不存在');
    }
    if (!enabled && current.isOther) {
      throw const AppException(AppErrorType.validation, '「其他」分类必须保留，不能停用');
    }
    await _dao.update(
      current.copyWith(isEnabled: enabled, updatedAt: DateTime.now()),
    );
  }

  Future<void> reorder(List<String> orderedIds) => _dao.reorder(orderedIds);

  /// 删除分类：内置分类不允许删除；仍有账号时必须先迁移。
  Future<void> delete(String id) async {
    final current = await _dao.findById(id);
    if (current == null) return;
    if (current.isSystem) {
      throw const AppException(AppErrorType.validation, '内置分类不支持删除');
    }
    final count = await _dao.countAccounts(id);
    if (count > 0) {
      throw AppException(
        AppErrorType.validation,
        '该分类下仍有 $count 个账号，请先移动到其他分类',
      );
    }
    await _dao.delete(id);
  }

  String _validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const AppException(AppErrorType.validation, '分类名称不能为空');
    }
    if (trimmed.length > maxNameLength) {
      throw const AppException(
        AppErrorType.validation,
        '分类名称不能超过 $maxNameLength 个字符',
      );
    }
    return MfaCategory.normalize(trimmed);
  }
}
