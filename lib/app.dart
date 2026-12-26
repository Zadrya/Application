// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/platform/lost_pick_data.dart';
import 'package:zadrya/core/theme/app_theme.dart';
import 'package:zadrya/features/backup/application/export_service.dart';
import 'package:zadrya/features/journal/application/substance_color_assigner.dart';
import 'package:zadrya/features/reminders/application/reminder_scheduler.dart';
import 'package:zadrya/features/settings/application/settings_providers.dart';
import 'package:zadrya/features/surfaces/application/live_display_controller.dart';
import 'package:zadrya/features/surfaces/application/surface_writer.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';
import 'package:zadrya/navigation/app_link_inbox.dart';
import 'package:zadrya/navigation/notification_taps.dart';
import 'package:zadrya/navigation/router.dart';

/// The root widget of the app: the five tabs of [routerProvider], in the
/// language and the "Night" theme chosen in Settings. Both follow the system
/// by default, and whenever the setting cannot be read (before the database
/// is open, or on a read failure): the system language when it is supported
/// (English or Spanish) and English otherwise, and the theme that matches the
/// system brightness (docs/adr/0029-settings-screen.md).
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
    // Started here and waited for by nothing on screen (ADR 0044, ADR 0050).
    ref
      ..listen(exportStartupSweepProvider, (_, _) {})
      ..listen(lostPickSweepProvider, (_, _) {})
      // For the whole run, so that a wipe always drops the link that waits
      // (docs/adr/0056-deep-links.md).
      ..listen(appLinkInboxProvider, (_, _) {})
      ..listen(notificationTapsProvider, (_, _) {})
      ..listen(reminderSchedulerProvider, (_, _) {})
      ..listen(substanceColorAssignerProvider, (_, _) {})
      ..listen(surfaceWriterProvider, (_, _) {})
      ..listen(liveDisplayControllerProvider, (_, _) {});
    final theme =
        ref.watch(themePreferenceSettingProvider).value?.value ??
        ThemePreference.system;
    final language =
        ref.watch(languagePreferenceSettingProvider).value?.value ??
        LanguagePreference.system;
    return MaterialApp.router(
      routerConfig: ref.watch(routerProvider),
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: switch (theme) {
        ThemePreference.system => ThemeMode.system,
        ThemePreference.light => ThemeMode.light,
        ThemePreference.dark => ThemeMode.dark,
      },
      locale: switch (language) {
        LanguagePreference.system => null,
        LanguagePreference.en => const Locale('en'),
        LanguagePreference.es => const Locale('es'),
      },
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
