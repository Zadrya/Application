// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import WidgetKit

/// The widgets of the app (docs/adr/0057-ios-widget-extension.md).
@main
struct ZadryaWidgetBundle: WidgetBundle {
  var body: some Widget {
    ActiveExperienceWidget()
  }
}
