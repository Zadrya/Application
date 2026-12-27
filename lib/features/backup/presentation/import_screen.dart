// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/core/widgets/holds_tab.dart';
import 'package:zadrya/core/widgets/route_leave.dart';
import 'package:zadrya/core/widgets/wrapping_button.dart';
import 'package:zadrya/features/backup/application/import_flow.dart';
import 'package:zadrya/features/backup/domain/import_format.dart';
import 'package:zadrya/features/backup/domain/import_plan.dart';
import 'package:zadrya/features/backup/presentation/backup_widgets.dart';
import 'package:zadrya/features/backup/presentation/import_labels.dart';
import 'package:zadrya/features/backup/presentation/import_password_screen.dart';
import 'package:zadrya/features/backup/presentation/import_preview.dart';
import 'package:zadrya/features/onboarding/application/launch_controller.dart';
import 'package:zadrya/l10n/generated/app_localizations.dart';

/// Settings > Import (UC-12): shows each state of [ImportFlow]
/// (docs/adr/0050-import-flow.md, "The screens"). Leaving it cancels the
/// import; the password has a screen of its own, over the tabs.
///
/// It is also the import of the first launch
/// (docs/adr/0051-onboarding-import.md, "The screens").
class ImportScreen extends ConsumerStatefulWidget {
  /// Creates the screen of Settings.
  const new({required VoidCallback this.onExport, super.key})
    : endsOnboarding = false;

  /// Creates the screen of the first launch. The launch takes it away once the
  /// import is written.
  const new onboarding({super.key}) : endsOnboarding = true, onExport = null;

  /// Opens the export over this screen, which keeps its import. Null in the
  /// first launch, which has nothing to export.
  final VoidCallback? onExport;

  /// Whether it belongs to the first launch. Fixed, so that the screen does
  /// not change while it goes.
  final bool endsOnboarding;

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen>
    with RouteLeave<ImportScreen>, HoldsTab<ImportScreen> {
  late final ImportFlow _flow;
  late final ProviderContainer _container;
  late final ProviderSubscription<ImportFlowState> _subscription;
  late ScaffoldMessengerState _messenger;
  late AppLocalizations _l10n;

  /// What is drawn: the state of the flow until the screen is left, so that it
  /// does not change while it slides away.
  late ImportFlowState _shown;

  /// What a retry makes again.
  ImportMode _mode = ImportMode.merge;
  bool _stopping = false;
  bool _askingPassword = false;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    _flow = ref.read(importFlowProvider.notifier);
    // Not ref.listen, which stops while the password screen or another tab
    // hides this one.
    _subscription = _container.listen(
      importFlowProvider,
      (_, next) => _follow(next),
    );
    _shown = _subscription.read();
  }

  @override
  void dispose() {
    _subscription.close();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
    _l10n = AppLocalizations.of(context);
    // Its tab is shown again: ask for a password that was needed meanwhile.
    if (TickerMode.valuesOf(context).enabled && _shown is ImportFlowPassword) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _askPassword());
    }
  }

  @override
  void onLeave() {
    // Leaving a write says how it ended, since nothing else will, unless a
    // cancel under way already does.
    final says = _shown is ImportFlowWriting && !_stopping;
    unawaited(Future.microtask(() => _cancel(says: says)));
  }

  /// Whether the import ended the first launch. The flow alone cannot say it:
  /// it is idle after a write that was committed and after one taken back.
  bool get _onboardingEnded =>
      widget.endsOnboarding &&
      (_container.read(lastOnboardingImportProvider) != null ||
          _container.read(launchControllerProvider) is! LaunchChoice);

  /// Ends the import; with [says], tells the user how.
  Future<void> _cancel({required bool says}) async {
    await _flow.cancel();
    if (!says || !_messenger.mounted) return;
    // Too late: the summary over the tabs says so, or the failed launch.
    if (_onboardingEnded) return;
    final done = _container.read(importFlowProvider) is ImportFlowDone;
    _messenger.showSnackBar(
      SnackBar(
        content: Text(done ? _l10n.importTooLate : _l10n.importCancelled),
      ),
    );
  }

  Future<void> _stop() async {
    setState(() => _stopping = true);
    await _cancel(says: true);
    if (mounted) setState(() => _stopping = false);
  }

  /// Opens the password screen over the tabs, so that its protection never
  /// stays on behind another one (ADR 0039, ADR 0045), and only while this tab
  /// is shown: a file from the cloud can arrive while the user is elsewhere.
  Future<void> _askPassword() async {
    if (!mounted ||
        hasLeft ||
        _askingPassword ||
        _shown is! ImportFlowPassword ||
        !TickerMode.getValuesNotifier(context).value.enabled) {
      return;
    }
    _askingPassword = true;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => const ImportPasswordScreen()),
    );
    _askingPassword = false;
  }

  void _follow(ImportFlowState state) {
    // Once written, the launch takes this screen away: until then it does not
    // go back to its start.
    if (hasLeft || _onboardingEnded) return;
    setState(() => _shown = state);
    switch (state) {
      case ImportFlowPlanning(:final mode) || ImportFlowWriting(:final mode):
        _mode = mode;
      case ImportFlowPassword():
        unawaited(_askPassword());
      default:
    }
  }

  void _pick() => unawaited(_flow.pick());

  void _choose(ImportMode mode) => unawaited(_flow.choose(mode));

  void _close() {
    if (!hasLeft) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Semantics(header: true, child: Text(l10n.settingsImport)),
      ),
      body: SafeArea(child: _body(l10n, _shown)),
    );
  }

  Widget _body(AppLocalizations l10n, ImportFlowState state) => switch (state) {
    ImportFlowIdle() => _Page([
      Text(l10n.importIntro, style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: 24),
      ImportHeading(l10n.importFormatsTitle),
      NoticeLine(
        icon: Icons.description_outlined,
        text: l10n.importFormatZadrya,
      ),
      const SizedBox(height: 8),
      NoticeLine(icon: Icons.description_outlined, text: l10n.importFormatPwj),
      const SizedBox(height: 24),
      WrappingButton(l10n.importPick, onPressed: _pick),
    ]),
    ImportFlowPicking() => _progress(l10n.importStagePicking),
    ImportFlowReading() => _progress(l10n.importStageReading),
    ImportFlowPlanning() => _progress(l10n.importStagePlanning),
    ImportFlowWriting(:final mode) => _progress(
      mode == ImportMode.merge
          ? l10n.importStageMerging
          : l10n.importStageReplacing,
    ),
    // Behind the password screen, or while its tab is not shown.
    ImportFlowPassword() || ImportFlowDecrypting() => _Page([
      NoticeLine(icon: Icons.lock_outline, text: l10n.importPasswordNeeded),
      const SizedBox(height: 24),
      WrappingButton(
        l10n.importPasswordEnter,
        onPressed: () => unawaited(_askPassword()),
      ),
      const SizedBox(height: 12),
      _cancelButton(),
    ]),
    final ImportFlowPreview preview => ImportPreviewView(
      preview,
      key: ObjectKey(preview),
      onChoose: _choose,
      onAnswer: (taken) => unawaited(_flow.answer(preview, taken)),
      onConfirm: () => unawaited(_flow.confirm(preview, importWording(l10n))),
      onExport: widget.onExport,
      onCancel: () => unawaited(_stop()),
      endsOnboarding: widget.endsOnboarding,
    ),
    ImportFlowMergeRefused(:final unreadable) => _Page([
      BackupFailureView(
        title: l10n.importMergeRefusedTitle,
        body: [
          l10n.importMergeRefusedBody,
          l10n.importNothingChanged,
          if (unreadable.isNotEmpty) l10n.importMergeRefusedRows,
        ].join(' '),
        details: [
          for (final MapEntry(key: kind, value: count) in unreadable.entries)
            importRows(l10n, kind, count),
        ],
      ),
      Text(l10n.importMergeRefusedReplace),
      const SizedBox(height: 16),
      WrappingButton(
        l10n.importMergeRefusedAction,
        onPressed: () => _choose(ImportMode.replace),
      ),
      const SizedBox(height: 12),
      _cancelButton(),
    ]),
    ImportFlowRefused(:final refusal) => _refused(l10n, refusal.kind),
    ImportFlowFailed(:final problem, :final keepsFile) => _Page([
      BackupFailureView(
        title: l10n.importStoppedTitle,
        body:
            '${importProblemText(l10n, problem)} '
            '${l10n.importNothingChanged}',
      ),
      WrappingButton(
        l10n.importTryAgain,
        onPressed: keepsFile ? () => _choose(_mode) : _pick,
      ),
      if (keepsFile) ...[
        const SizedBox(height: 12),
        WrappingButton.outlined(l10n.importPickAnother, onPressed: _pick),
      ],
    ]),
    ImportFlowDone(:final summary) => ImportSummaryView(
      summary,
      onClose: _close,
      onPickAnother: _pick,
    ),
  };

  Widget _refused(AppLocalizations l10n, ImportRefusalKind kind) {
    final (title, body) = importRefusalTexts(l10n, kind);
    return _Page([
      BackupFailureView(
        title: title,
        body: '$body ${l10n.importNothingChanged}',
      ),
      WrappingButton(l10n.importPick, onPressed: _pick),
    ]);
  }

  Widget _progress(String text) => BackupProgressView(
    text: _stopping ? _l10n.importStageStopping : text,
    onCancel: _stopping ? null : () => unawaited(_stop()),
  );

  Widget _cancelButton() => WrappingButton.outlined(
    MaterialLocalizations.of(context).cancelButtonLabel,
    onPressed: () => unawaited(_stop()),
  );
}

/// A page that scrolls when it does not fit.
class _Page extends StatelessWidget {
  const new(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
