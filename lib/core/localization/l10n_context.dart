import 'package:flutter/widgets.dart';

import '../../l10n/generated/app_localizations.dart';

/// Widget 层的文案入口：`context.l10n.commonSave`。
///
/// 通过 `AppLocalizations.of(context)` 建立依赖关系，
/// 因此用户切换语言后这些 Widget 会随 `Localizations` 自动重建，
/// 不需要监听任何 Provider，也不需要重启应用。
extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
