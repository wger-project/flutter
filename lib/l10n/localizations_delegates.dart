/*
 * This file is part of wger Workout Manager <https://github.com/wger-project>.
 * Copyright (c) 2026 wger Team
 *
 * wger Workout Manager is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:wger/l10n/generated/app_localizations.dart';

/// The app's strings plus the framework strings for material_ui widgets.
///
/// Use instead of `appLocalizationsDelegates`, whose generated
/// list registers the SDK Material delegate that material_ui widgets can't see.
///
/// A language translated on Weblate that Flutter has no strings for (Shona)
/// gets the English ones; without them every material widget throws.
const appLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
  _EnglishFallbackDelegate(GlobalCupertinoLocalizations.delegate),
  _EnglishFallbackDelegate(GlobalMaterialLocalizations.delegate),
  _EnglishFallbackDelegate(GlobalWidgetsLocalizations.delegate),
];

/// Loads [delegate] in English for exactly the locales it does not support.
class _EnglishFallbackDelegate extends LocalizationsDelegate<dynamic> {
  const _EnglishFallbackDelegate(this.delegate);

  final LocalizationsDelegate<dynamic> delegate;

  @override
  Type get type => delegate.type;

  @override
  bool isSupported(Locale locale) => !delegate.isSupported(locale);

  @override
  Future<dynamic> load(Locale locale) => delegate.load(const Locale('en'));

  @override
  bool shouldReload(_EnglishFallbackDelegate old) => false;
}
