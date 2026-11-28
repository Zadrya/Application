// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/router.dart';

/// The root widget of the app: the five tabs of [routerProvider], in the
/// system language when it is supported (English or Spanish) and in English
/// otherwise, and in the "Night" theme that matches the system brightness.
///
/// It needs a ProviderScope above it.
class ZadryaApp extends ConsumerWidget {
  /// Creates the root widget.
  const new({super.key});

  /// The app's messages, then the Material, Cupertino and widgets
  /// localizations of material_ui (Cupertino ones are needed in Spanish too).
  static const List<LocalizationsDelegate<Object?>> localizationsDelegates = [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      routerConfig: ref.watch(routerProvider),
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
