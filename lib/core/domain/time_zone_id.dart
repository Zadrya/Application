// SPDX-License-Identifier: GPL-3.0-or-later

/// An IANA time zone identifier, such as "UTC", "Europe/Madrid" or
/// "America/Argentina/Buenos_Aires".
final _ianaZone = RegExp(r'^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$');

/// Whether [value] looks like an IANA time zone identifier. It says nothing
/// about whether the `timezone` database knows the zone (ADR 0021).
bool looksLikeIanaZone(String value) => _ianaZone.hasMatch(value);
