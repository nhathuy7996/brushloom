import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

/// Strings for code that has no BuildContext (document messages, default
/// layer and artwork names, file errors). The app keeps it in step with the
/// chosen language; widgets use [L10nContext.l10n] instead.
AppLocalizations tr = lookupAppLocalizations(const Locale('vi'));

extension L10nContext on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
