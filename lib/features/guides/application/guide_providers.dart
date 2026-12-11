// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zadrya/features/guides/data/guide_repository.dart';
import 'package:zadrya/features/guides/domain/guide_catalog.dart';

export 'package:zadrya/features/guides/domain/guide_catalog.dart';

part 'guide_providers.g.dart';

/// The bundled guides (docs/adr/0028-guides.md). Widget tests override it.
@Riverpod(keepAlive: true)
GuideRepository guideRepository(Ref ref) => GuideRepository(rootBundle);

/// The guides for the app language [languageCode], read once and kept for
/// the life of the app.
@Riverpod(keepAlive: true)
Future<GuideCatalog> guideCatalog(Ref ref, String languageCode) =>
    ref.watch(guideRepositoryProvider).load(languageCode);
