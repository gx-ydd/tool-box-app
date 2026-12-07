import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/providers/app_providers.dart';
// 明文密钥读取 Provider 不通过统一导出入口暴露，只能由 MFA 模块内部引用。
import '../../../../app/providers/mfa_providers.dart'
    show mfaSecretStoreProvider;
import '../../../../app/router/route_path.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/exceptions/app_exception.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/widgets/app_states.dart';
import '../../data/models/mfa_account.dart';
import '../../data/models/mfa_category.dart';
import '../../domain/services/mfa_lock_service.dart';
import '../../domain/services/mfa_secret_store.dart';
import '../../domain/services/totp_service.dart';
import '../widgets/mfa_widgets.dart';

/// 虚拟 MFA 身份验证器首页。
///
/// 安全约定：
/// - 进入页面必须完成本机身份验证；
/// - 验证码用设备真实时间计算，使用单个共享 Timer 刷新，不做计数器递增；
/// - 密钥只缓存在内存，锁定/退出即清除；
/// - 不在日志、通知或工作台展示真实验证码。
class MfaListPage extends ConsumerStatefulWidget {
  const MfaListPage({super.key});

  @override
  ConsumerState<MfaListPage> createState() => _MfaListPageState();
}

class _MfaListPageState extends ConsumerState<MfaListPage>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _loading = true;
  bool _unlocked = false;
  List<MfaAccount> _accounts = const <MfaAccount>[];
  Map<String, MfaCategory> _categories = <String, MfaCategory>{};
  final Map<String, String> _secrets = <String, String>{};
  final Map<String, TotpWindow> _windows = <String, TotpWindow>{};
  bool _searching = false;
  String _query = '';
  final TextEditingController _searchController = TextEditingController();

  /// 在 initState 取好服务实例。
  ///
  /// Riverpod 3 的 `ref` 依赖 BuildContext：在 `dispose()` 或元素已失活后调用
  /// `ref.read` 会抛「Using "ref" when a widget is about to or has been unmounted」。
  /// 因此凡是 dispose、定时器、监听回调里要用的服务，都在 initState 存成字段。
  late final MfaLockService _lockService;
  late final TotpService _totpService;
  bool _disposed = false;

  /// 加载序列号：多次 `_load` 交错返回时只接受最后一次的结果。
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lockService = ref.read(mfaLockServiceProvider);
    _totpService = ref.read(totpServiceProvider);
    _lockService.state.addListener(_onLockChanged);
    _unlocked = _lockService.isUnlocked;
    if (_unlocked) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _lockService.state.removeListener(_onLockChanged);
    _stopTimer();
    _clearSecrets();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 回到前台必须以服务端的真实时间判定会话是否仍有效，
      // 不能因为页面还显示着旧验证码就认为仍处于解锁状态。
      final stillUnlocked = _lockService.ensureUnlocked();
      if (!stillUnlocked) return;
      if (_unlocked) {
        _tick();
        _load(silent: true);
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      // 主框架会按设置锁定；此处兜底清理缓存，锁定事件由监听器统一处理。
      _clearSecrets();
      _stopTimer();
    }
  }

  void _clearSecrets() {
    _secrets.clear();
    _windows.clear();
  }

  void _onLockChanged() {
    if (_disposed || !mounted) return;
    final unlocked = _lockService.isUnlocked;
    if (unlocked == _unlocked) {
      // 会话代际变化但仍在解锁态时，缓存仍可用；无需重建。
      return;
    }
    if (!unlocked) {
      _stopTimer();
      _clearSecrets();
    }
    if (!mounted) return;
    setState(() {
      _unlocked = unlocked;
    });
    if (unlocked) _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (_disposed || !mounted) return;
    if (!_lockService.isUnlocked) return;
    final token = ++_loadToken;
    final generation = _lockService.sessionGeneration;
    if (!silent) {
      setState(() => _loading = true);
    }
    // await 期间页面可能已被销毁，先把用到的服务取出来，避免再次访问 ref。
    final accountService = ref.read(mfaAccountServiceProvider);
    final categoryService = ref.read(mfaCategoryServiceProvider);
    final secretStore = ref.read(mfaSecretStoreProvider);
    try {
      final accounts = await accountService.all();
      final categories = await categoryService.all();
      if (!_isLoadResultValid(token, generation)) return;
      final secrets = <String, String>{};
      for (final account in accounts) {
        if (!account.canGenerateCode) continue;
        try {
          secrets[account.id] = await secretStore.readRef(
            MfaSecretStore.resolveRef(account.id, account.secretRef),
          );
        } on AppException {
          // 密钥缺失的账号在列表上会显示异常状态，不伪造验证码。
          continue;
        }
        // 每个账号读取后都重新校验：期间锁定立即放弃本次加载。
        if (!_isLoadResultValid(token, generation)) return;
      }
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _categories = <String, MfaCategory>{
          for (final category in categories) category.id: category,
        };
        _secrets
          ..clear()
          ..addAll(secrets);
        _windows.clear();
        _loading = false;
      });
      _tick();
      _startTimer();
    } on AppException catch (error) {
      if (!_isLoadResultValid(token, generation)) return;
      setState(() => _loading = false);
      showAppSnack(context, error.message, isError: true);
    }
  }

  /// 异步结果是否仍然可以写入界面。
  bool _isLoadResultValid(int token, int generation) {
    if (_disposed || !mounted) return false;
    if (token != _loadToken) return false;
    if (generation != _lockService.sessionGeneration) return false;
    return true;
  }

  void _startTimer() {
    _timer?.cancel();
    // 单个共享 Timer：每秒按真实 Unix 时间重新计算全部验证码。
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _tick() {
    if (_disposed || !mounted) return;
    if (_secrets.isEmpty) return;
    // 关键修复：每次生成验证码前校验会话，过期/被锁定立即停止刷新，
    // 不能继续用内存中的密钥生成新的验证码。
    if (!_lockService.ensureUnlocked()) return;
    final totp = _totpService;
    final now = DateTime.now();
    final next = <String, TotpWindow>{};
    for (final account in _accounts) {
      final secret = _secrets[account.id];
      if (secret == null) continue;
      try {
        next[account.id] = totp.generateWindow(
          secret: secret,
          algorithm: account.algorithm,
          digits: account.digits,
          periodSeconds: account.periodSeconds,
          at: now,
        );
      } on AppException {
        // 参数异常时跳过，不影响其他账号。
      }
    }
    setState(() {
      _windows
        ..clear()
        ..addAll(next);
    });
  }

  List<MfaAccount> get _visibleAccounts {
    if (_query.trim().isEmpty) return _accounts;
    final query = _query.trim().toLowerCase();
    return _accounts
        .where(
          (item) =>
              item.issuer.toLowerCase().contains(query) ||
              item.accountName.toLowerCase().contains(query) ||
              item.displayName.toLowerCase().contains(query),
        )
        .toList(growable: false);
  }

  Future<void> _copyCode(MfaAccount account) async {
    // 复制前校验会话：锁定/过期后即使界面上还残留旧验证码也不允许复制。
    if (!_lockService.ensureUnlocked()) {
      if (mounted) showAppSnack(context, '验证器已锁定，请重新验证身份', isError: true);
      return;
    }
    final window = _windows[account.id];
    if (window == null) {
      showAppSnack(context, '该账号暂时无法生成验证码', isError: true);
      return;
    }
    final settings = ref.read(appSettingsServiceProvider);
    await ref
        .read(secureClipboardServiceProvider)
        .copy(
          window.code,
          sensitive: true,
          clearAfter: Duration(seconds: settings.mfaClipboardClearSeconds),
        );
    try {
      await ref.read(mfaAccountServiceProvider).generateWindow(account);
    } on AppException {
      // 仅记录使用时间，失败不阻塞复制。
    }
    // 真实用户操作才续期空闲计时（自动刷新不会续期）。
    _lockService.touch();
    if (mounted) {
      showAppSnack(
        context,
        '验证码已复制，${settings.mfaClipboardClearSeconds} 秒后自动清理',
      );
    }
  }

  Future<void> _showAccountMenu(MfaAccount account) async {
    final theme = Theme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Text(
                account.displayName,
                style: theme.textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: Icon(
                account.isFavorite
                    ? Icons.star_rounded
                    : Icons.star_border_rounded,
              ),
              title: Text(account.isFavorite ? '取消收藏' : '收藏'),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await ref
                    .read(mfaAccountServiceProvider)
                    .toggleFavorite(account, !account.isFavorite);
                await _load(silent: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑账号'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                context.push(RoutePath.mfaAccountOf(account.id));
              },
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_move_outline),
              title: const Text('移动分类'),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await _moveCategory(account);
              },
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: theme.colorScheme.error,
              ),
              title: Text(
                '删除账号',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await _delete(account);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _moveCategory(MfaAccount account) async {
    final categories = _categories.values.toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final selected = await showModalBottomSheet<MfaCategory>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            for (final category in categories)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(category.name),
                selected: category.id == account.categoryId,
                onTap: () => Navigator.of(sheetContext).pop(category),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    try {
      await ref
          .read(mfaAccountServiceProvider)
          .moveToCategory(account, selected.id);
      await _load(silent: true);
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _delete(MfaAccount account) async {
    final confirmed = await showConfirmDialog(
      context,
      title: '删除验证器账号',
      message:
          '删除后本地验证码将无法生成，但不会自动解除远程平台的 MFA 绑定。'
          '请确认你仍保留其他登录方式或恢复码。\n\n账号：${account.displayName}',
      confirmText: '删除',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(mfaAccountServiceProvider).delete(account);
      await _load(silent: true);
      if (mounted) showAppSnack(context, '账号已删除');
    } on AppException catch (error) {
      if (mounted) showAppSnack(context, error.message, isError: true);
    }
  }

  Future<void> _showSettings() async {
    final settings = ref.read(appSettingsServiceProvider);
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SwitchListTile(
                title: const Text('默认隐藏验证码'),
                subtitle: const Text('点击卡片可临时显示'),
                value: settings.mfaMaskCodes,
                onChanged: (value) async {
                  await settings.setMfaMaskCodes(value);
                  setSheetState(() {});
                  if (mounted) setState(() {});
                },
              ),
              ListTile(
                title: const Text('自动锁定时间'),
                subtitle: Text('${settings.mfaIdleLockSeconds} 秒无操作后锁定'),
                trailing: DropdownButton<int>(
                  value: settings.mfaIdleLockSeconds,
                  items: const <int>[0, 30, 60, 120, 300]
                      .map(
                        (value) => DropdownMenuItem<int>(
                          value: value,
                          child: Text(value == 0 ? '不自动锁定' : '$value 秒'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) async {
                    if (value == null) return;
                    await settings.setMfaIdleLockSeconds(value);
                    ref.read(mfaLockServiceProvider).updateIdleSeconds(value);
                    setSheetState(() {});
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: const Text('分类管理'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push(RoutePath.mfaCategories);
                },
              ),
              ListTile(
                leading: const Icon(Icons.backup_outlined),
                title: const Text('加密备份与恢复'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  context.push(RoutePath.mfaBackup);
                },
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline_rounded),
                title: const Text('立即锁定'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  ref.read(mfaLockServiceProvider).lock();
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final masked = ref.watch(appSettingsServiceProvider).mfaMaskCodes;
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: '搜索服务商或账号',
                  border: InputBorder.none,
                  filled: false,
                ),
                onChanged: (value) => setState(() => _query = value),
              )
            : const Text('身份验证器'),
        actions: <Widget>[
          IconButton(
            tooltip: '搜索',
            onPressed: () {
              setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _query = '';
                  _searchController.clear();
                }
              });
            },
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
          ),
          IconButton(
            tooltip: '设置',
            onPressed: _showSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: '新增账号',
            onPressed: () async {
              await context.push(RoutePath.mfaAdd);
              if (_unlocked) await _load(silent: true);
            },
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: !_unlocked
          ? MfaLockGate(
              onUnlocked: () async {
                // 身份验证弹窗期间页面可能已被关闭。
                if (!mounted) return;
                setState(() => _unlocked = true);
                await _load();
              },
            )
          : _buildBody(theme, masked),
    );
  }

  Widget _buildBody(ThemeData theme, bool masked) {
    if (_loading) return const LoadingView(message: '正在读取验证器…');
    final accounts = _visibleAccounts;
    if (accounts.isEmpty) {
      return EmptyState(
        icon: Icons.shield_outlined,
        title: _query.isEmpty ? '还没有验证器账号' : '没有匹配的账号',
        message: _query.isEmpty
            ? '点击右上角「+」扫描二维码或手动录入 Base32 密钥。密钥只保存在本机安全存储中。'
            : null,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      itemCount: accounts.length,
      itemBuilder: (context, index) {
        final account = accounts[index];
        final window = _windows[account.id];
        final category = _categories[account.categoryId];
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              onTap: () => _copyCode(account),
              onLongPress: () => _showAccountMenu(account),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                      ),
                      child: Icon(
                        account.isFavorite
                            ? Icons.verified_user_rounded
                            : Icons.shield_outlined,
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  account.serviceLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                              if (category != null) ...<Widget>[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    category.name,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          Text(
                            account.accountName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          if (window != null)
                            MfaCodeText(
                              code: window.code,
                              masked: masked,
                              digits: account.digits,
                            )
                          else
                            Text(
                              account.storageStatus == MfaStorageStatus.missing
                                  ? '本地密钥缺失，请重新录入'
                                  : '暂不可用',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (window != null)
                      MfaCountdownRing(window: window)
                    else
                      Icon(
                        Icons.error_outline_rounded,
                        color: theme.colorScheme.error,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
