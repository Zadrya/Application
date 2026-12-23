// SPDX-License-Identifier: GPL-3.0-or-later

/// The canonical lowercase UUIDv7 with the RFC variant, as `UuidV7`
/// (lib/core/database/uuid_v7.dart) writes it.
final _uuidV7 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

/// Whether [value] is a canonical UUIDv7, the identifier of every record of
/// the journal.
bool isUuidV7(String value) => _uuidV7.hasMatch(value);
