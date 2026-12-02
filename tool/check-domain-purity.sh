#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Purity check for the domain layer (docs/SPEC.md, "Architecture and stack";
# docs/adr/0014-domain-layout-and-purity.md): every Dart file under
# lib/**/domain/** may import, export or include as a part only
#
# - the Dart libraries dart:async, collection, convert, core, math and
#   typed_data (never dart:io, dart:ui, dart:ffi or dart:isolate);
# - the packages meta and cryptography, and of timezone only timezone.dart
#   and data/* (standalone.dart imports dart:io); never package:flutter or
#   package:material_ui;
# - other domain files of this package, by package or relative URI after
#   resolving . and .., so the rule holds transitively.
#
# Conditional imports and exports are refused, whatever the condition: they
# let a second URI in. The directives are tokenized, not grepped (comments,
# annotations, raw and triple-quoted strings, several lines), and a directive
# whose URI cannot be read is an error.
#
# Usage: tool/check-domain-purity.sh
# Run from the repository root.
set -euo pipefail

python3 -I "$(dirname "$0")/check_domain_purity.py"
