// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zadrya/app.dart';
import 'package:zadrya/core/licenses/component_licenses.dart';
import 'package:zadrya/core/theme/font_licenses.dart';
import 'package:zadrya/core/time/time_zones.dart';

void main() {
  registerFontLicenses();
  registerComponentLicenses();
  // Once, before anything reads a zone (ADR 0021).
  initializeTimeZoneDatabase();
  runApp(const ProviderScope(child: ZadryaApp()));
}
