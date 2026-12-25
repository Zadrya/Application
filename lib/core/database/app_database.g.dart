// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $ExperiencesTable extends Experiences
    with TableInfo<$ExperiencesTable, ExperienceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExperiencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _locationTextMeta = const VerificationMeta(
    'locationText',
  );
  @override
  late final GeneratedColumn<String> locationText = GeneratedColumn<String>(
    'location_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _isFavoriteMeta = const VerificationMeta(
    'isFavorite',
  );
  @override
  late final GeneratedColumn<bool> isFavorite = GeneratedColumn<bool>(
    'is_favorite',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_favorite" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortAtMeta = const VerificationMeta('sortAt');
  @override
  late final GeneratedColumn<int> sortAt = GeneratedColumn<int>(
    'sort_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    locationText,
    notes,
    isFavorite,
    createdAt,
    sortAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'experience';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExperienceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    }
    if (data.containsKey('location_text')) {
      context.handle(
        _locationTextMeta,
        locationText.isAcceptableOrUnknown(
          data['location_text']!,
          _locationTextMeta,
        ),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('is_favorite')) {
      context.handle(
        _isFavoriteMeta,
        isFavorite.isAcceptableOrUnknown(data['is_favorite']!, _isFavoriteMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('sort_at')) {
      context.handle(
        _sortAtMeta,
        sortAt.isAcceptableOrUnknown(data['sort_at']!, _sortAtMeta),
      );
    } else if (isInserting) {
      context.missing(_sortAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ExperienceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExperienceRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      locationText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location_text'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      )!,
      isFavorite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_favorite'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      sortAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_at'],
      )!,
    );
  }

  @override
  $ExperiencesTable createAlias(String alias) {
    return $ExperiencesTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class ExperienceRow extends DataClass implements Insertable<ExperienceRow> {
  /// UUIDv7.
  final String id;

  /// The title, empty when the user gave none.
  final String title;

  /// Free text location; there is no GPS.
  final String locationText;

  /// Free text notes.
  final String notes;

  /// Pinned on top of the journal.
  final bool isFavorite;

  /// When the experience was created, UTC milliseconds.
  final int createdAt;

  /// The instant the journal sorts by, UTC milliseconds.
  final int sortAt;
  const ExperienceRow({
    required this.id,
    required this.title,
    required this.locationText,
    required this.notes,
    required this.isFavorite,
    required this.createdAt,
    required this.sortAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['location_text'] = Variable<String>(locationText);
    map['notes'] = Variable<String>(notes);
    map['is_favorite'] = Variable<bool>(isFavorite);
    map['created_at'] = Variable<int>(createdAt);
    map['sort_at'] = Variable<int>(sortAt);
    return map;
  }

  ExperiencesCompanion toCompanion(bool nullToAbsent) {
    return ExperiencesCompanion(
      id: Value(id),
      title: Value(title),
      locationText: Value(locationText),
      notes: Value(notes),
      isFavorite: Value(isFavorite),
      createdAt: Value(createdAt),
      sortAt: Value(sortAt),
    );
  }

  factory ExperienceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExperienceRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      locationText: serializer.fromJson<String>(json['locationText']),
      notes: serializer.fromJson<String>(json['notes']),
      isFavorite: serializer.fromJson<bool>(json['isFavorite']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      sortAt: serializer.fromJson<int>(json['sortAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'locationText': serializer.toJson<String>(locationText),
      'notes': serializer.toJson<String>(notes),
      'isFavorite': serializer.toJson<bool>(isFavorite),
      'createdAt': serializer.toJson<int>(createdAt),
      'sortAt': serializer.toJson<int>(sortAt),
    };
  }

  ExperienceRow copyWith({
    String? id,
    String? title,
    String? locationText,
    String? notes,
    bool? isFavorite,
    int? createdAt,
    int? sortAt,
  }) => ExperienceRow(
    id: id ?? this.id,
    title: title ?? this.title,
    locationText: locationText ?? this.locationText,
    notes: notes ?? this.notes,
    isFavorite: isFavorite ?? this.isFavorite,
    createdAt: createdAt ?? this.createdAt,
    sortAt: sortAt ?? this.sortAt,
  );
  ExperienceRow copyWithCompanion(ExperiencesCompanion data) {
    return ExperienceRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      locationText: data.locationText.present
          ? data.locationText.value
          : this.locationText,
      notes: data.notes.present ? data.notes.value : this.notes,
      isFavorite: data.isFavorite.present
          ? data.isFavorite.value
          : this.isFavorite,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      sortAt: data.sortAt.present ? data.sortAt.value : this.sortAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExperienceRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('locationText: $locationText, ')
          ..write('notes: $notes, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('createdAt: $createdAt, ')
          ..write('sortAt: $sortAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    locationText,
    notes,
    isFavorite,
    createdAt,
    sortAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExperienceRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.locationText == this.locationText &&
          other.notes == this.notes &&
          other.isFavorite == this.isFavorite &&
          other.createdAt == this.createdAt &&
          other.sortAt == this.sortAt);
}

class ExperiencesCompanion extends UpdateCompanion<ExperienceRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> locationText;
  final Value<String> notes;
  final Value<bool> isFavorite;
  final Value<int> createdAt;
  final Value<int> sortAt;
  final Value<int> rowid;
  const ExperiencesCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.locationText = const Value.absent(),
    this.notes = const Value.absent(),
    this.isFavorite = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.sortAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExperiencesCompanion.insert({
    required String id,
    this.title = const Value.absent(),
    this.locationText = const Value.absent(),
    this.notes = const Value.absent(),
    this.isFavorite = const Value.absent(),
    required int createdAt,
    required int sortAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       sortAt = Value(sortAt);
  static Insertable<ExperienceRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? locationText,
    Expression<String>? notes,
    Expression<bool>? isFavorite,
    Expression<int>? createdAt,
    Expression<int>? sortAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (locationText != null) 'location_text': locationText,
      if (notes != null) 'notes': notes,
      if (isFavorite != null) 'is_favorite': isFavorite,
      if (createdAt != null) 'created_at': createdAt,
      if (sortAt != null) 'sort_at': sortAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExperiencesCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? locationText,
    Value<String>? notes,
    Value<bool>? isFavorite,
    Value<int>? createdAt,
    Value<int>? sortAt,
    Value<int>? rowid,
  }) {
    return ExperiencesCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      locationText: locationText ?? this.locationText,
      notes: notes ?? this.notes,
      isFavorite: isFavorite ?? this.isFavorite,
      createdAt: createdAt ?? this.createdAt,
      sortAt: sortAt ?? this.sortAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (locationText.present) {
      map['location_text'] = Variable<String>(locationText.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (isFavorite.present) {
      map['is_favorite'] = Variable<bool>(isFavorite.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (sortAt.present) {
      map['sort_at'] = Variable<int>(sortAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExperiencesCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('locationText: $locationText, ')
          ..write('notes: $notes, ')
          ..write('isFavorite: $isFavorite, ')
          ..write('createdAt: $createdAt, ')
          ..write('sortAt: $sortAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CustomUnitsTable extends CustomUnits
    with TableInfo<$CustomUnitsTable, CustomUnitRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CustomUnitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _substanceRefMeta = const VerificationMeta(
    'substanceRef',
  );
  @override
  late final GeneratedColumn<String> substanceRef = GeneratedColumn<String>(
    'substance_ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unitMeta = const VerificationMeta('unit');
  @override
  late final GeneratedColumn<String> unit = GeneratedColumn<String>(
    'unit',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dosePerUnitMeta = const VerificationMeta(
    'dosePerUnit',
  );
  @override
  late final GeneratedColumn<double> dosePerUnit = GeneratedColumn<double>(
    'dose_per_unit',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isEstimateMeta = const VerificationMeta(
    'isEstimate',
  );
  @override
  late final GeneratedColumn<bool> isEstimate = GeneratedColumn<bool>(
    'is_estimate',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_estimate" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _archivedMeta = const VerificationMeta(
    'archived',
  );
  @override
  late final GeneratedColumn<bool> archived = GeneratedColumn<bool>(
    'archived',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("archived" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    substanceRef,
    name,
    unit,
    dosePerUnit,
    isEstimate,
    archived,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'custom_unit';
  @override
  VerificationContext validateIntegrity(
    Insertable<CustomUnitRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('substance_ref')) {
      context.handle(
        _substanceRefMeta,
        substanceRef.isAcceptableOrUnknown(
          data['substance_ref']!,
          _substanceRefMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_substanceRefMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('unit')) {
      context.handle(
        _unitMeta,
        unit.isAcceptableOrUnknown(data['unit']!, _unitMeta),
      );
    } else if (isInserting) {
      context.missing(_unitMeta);
    }
    if (data.containsKey('dose_per_unit')) {
      context.handle(
        _dosePerUnitMeta,
        dosePerUnit.isAcceptableOrUnknown(
          data['dose_per_unit']!,
          _dosePerUnitMeta,
        ),
      );
    }
    if (data.containsKey('is_estimate')) {
      context.handle(
        _isEstimateMeta,
        isEstimate.isAcceptableOrUnknown(data['is_estimate']!, _isEstimateMeta),
      );
    }
    if (data.containsKey('archived')) {
      context.handle(
        _archivedMeta,
        archived.isAcceptableOrUnknown(data['archived']!, _archivedMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CustomUnitRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CustomUnitRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      substanceRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}substance_ref'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      unit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unit'],
      )!,
      dosePerUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}dose_per_unit'],
      ),
      isEstimate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_estimate'],
      )!,
      archived: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}archived'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $CustomUnitsTable createAlias(String alias) {
    return $CustomUnitsTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class CustomUnitRow extends DataClass implements Insertable<CustomUnitRow> {
  /// UUIDv7.
  final String id;

  /// Canonical substance name or custom substance id.
  final String substanceRef;

  /// The unit's name, such as "blue pill".
  final String name;

  /// The unit itself, such as "pill".
  final String unit;

  /// The dose of one unit in the substance's units, null when unknown.
  final double? dosePerUnit;

  /// Whether [dosePerUnit] is an estimate.
  final bool isEstimate;

  /// Hidden from new ingestions but kept for the ones that use it.
  final bool archived;

  /// When the unit was created, UTC milliseconds.
  final int createdAt;
  const CustomUnitRow({
    required this.id,
    required this.substanceRef,
    required this.name,
    required this.unit,
    this.dosePerUnit,
    required this.isEstimate,
    required this.archived,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['substance_ref'] = Variable<String>(substanceRef);
    map['name'] = Variable<String>(name);
    map['unit'] = Variable<String>(unit);
    if (!nullToAbsent || dosePerUnit != null) {
      map['dose_per_unit'] = Variable<double>(dosePerUnit);
    }
    map['is_estimate'] = Variable<bool>(isEstimate);
    map['archived'] = Variable<bool>(archived);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  CustomUnitsCompanion toCompanion(bool nullToAbsent) {
    return CustomUnitsCompanion(
      id: Value(id),
      substanceRef: Value(substanceRef),
      name: Value(name),
      unit: Value(unit),
      dosePerUnit: dosePerUnit == null && nullToAbsent
          ? const Value.absent()
          : Value(dosePerUnit),
      isEstimate: Value(isEstimate),
      archived: Value(archived),
      createdAt: Value(createdAt),
    );
  }

  factory CustomUnitRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CustomUnitRow(
      id: serializer.fromJson<String>(json['id']),
      substanceRef: serializer.fromJson<String>(json['substanceRef']),
      name: serializer.fromJson<String>(json['name']),
      unit: serializer.fromJson<String>(json['unit']),
      dosePerUnit: serializer.fromJson<double?>(json['dosePerUnit']),
      isEstimate: serializer.fromJson<bool>(json['isEstimate']),
      archived: serializer.fromJson<bool>(json['archived']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'substanceRef': serializer.toJson<String>(substanceRef),
      'name': serializer.toJson<String>(name),
      'unit': serializer.toJson<String>(unit),
      'dosePerUnit': serializer.toJson<double?>(dosePerUnit),
      'isEstimate': serializer.toJson<bool>(isEstimate),
      'archived': serializer.toJson<bool>(archived),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  CustomUnitRow copyWith({
    String? id,
    String? substanceRef,
    String? name,
    String? unit,
    Value<double?> dosePerUnit = const Value.absent(),
    bool? isEstimate,
    bool? archived,
    int? createdAt,
  }) => CustomUnitRow(
    id: id ?? this.id,
    substanceRef: substanceRef ?? this.substanceRef,
    name: name ?? this.name,
    unit: unit ?? this.unit,
    dosePerUnit: dosePerUnit.present ? dosePerUnit.value : this.dosePerUnit,
    isEstimate: isEstimate ?? this.isEstimate,
    archived: archived ?? this.archived,
    createdAt: createdAt ?? this.createdAt,
  );
  CustomUnitRow copyWithCompanion(CustomUnitsCompanion data) {
    return CustomUnitRow(
      id: data.id.present ? data.id.value : this.id,
      substanceRef: data.substanceRef.present
          ? data.substanceRef.value
          : this.substanceRef,
      name: data.name.present ? data.name.value : this.name,
      unit: data.unit.present ? data.unit.value : this.unit,
      dosePerUnit: data.dosePerUnit.present
          ? data.dosePerUnit.value
          : this.dosePerUnit,
      isEstimate: data.isEstimate.present
          ? data.isEstimate.value
          : this.isEstimate,
      archived: data.archived.present ? data.archived.value : this.archived,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CustomUnitRow(')
          ..write('id: $id, ')
          ..write('substanceRef: $substanceRef, ')
          ..write('name: $name, ')
          ..write('unit: $unit, ')
          ..write('dosePerUnit: $dosePerUnit, ')
          ..write('isEstimate: $isEstimate, ')
          ..write('archived: $archived, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    substanceRef,
    name,
    unit,
    dosePerUnit,
    isEstimate,
    archived,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CustomUnitRow &&
          other.id == this.id &&
          other.substanceRef == this.substanceRef &&
          other.name == this.name &&
          other.unit == this.unit &&
          other.dosePerUnit == this.dosePerUnit &&
          other.isEstimate == this.isEstimate &&
          other.archived == this.archived &&
          other.createdAt == this.createdAt);
}

class CustomUnitsCompanion extends UpdateCompanion<CustomUnitRow> {
  final Value<String> id;
  final Value<String> substanceRef;
  final Value<String> name;
  final Value<String> unit;
  final Value<double?> dosePerUnit;
  final Value<bool> isEstimate;
  final Value<bool> archived;
  final Value<int> createdAt;
  final Value<int> rowid;
  const CustomUnitsCompanion({
    this.id = const Value.absent(),
    this.substanceRef = const Value.absent(),
    this.name = const Value.absent(),
    this.unit = const Value.absent(),
    this.dosePerUnit = const Value.absent(),
    this.isEstimate = const Value.absent(),
    this.archived = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CustomUnitsCompanion.insert({
    required String id,
    required String substanceRef,
    required String name,
    required String unit,
    this.dosePerUnit = const Value.absent(),
    this.isEstimate = const Value.absent(),
    this.archived = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       substanceRef = Value(substanceRef),
       name = Value(name),
       unit = Value(unit),
       createdAt = Value(createdAt);
  static Insertable<CustomUnitRow> custom({
    Expression<String>? id,
    Expression<String>? substanceRef,
    Expression<String>? name,
    Expression<String>? unit,
    Expression<double>? dosePerUnit,
    Expression<bool>? isEstimate,
    Expression<bool>? archived,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (substanceRef != null) 'substance_ref': substanceRef,
      if (name != null) 'name': name,
      if (unit != null) 'unit': unit,
      if (dosePerUnit != null) 'dose_per_unit': dosePerUnit,
      if (isEstimate != null) 'is_estimate': isEstimate,
      if (archived != null) 'archived': archived,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CustomUnitsCompanion copyWith({
    Value<String>? id,
    Value<String>? substanceRef,
    Value<String>? name,
    Value<String>? unit,
    Value<double?>? dosePerUnit,
    Value<bool>? isEstimate,
    Value<bool>? archived,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return CustomUnitsCompanion(
      id: id ?? this.id,
      substanceRef: substanceRef ?? this.substanceRef,
      name: name ?? this.name,
      unit: unit ?? this.unit,
      dosePerUnit: dosePerUnit ?? this.dosePerUnit,
      isEstimate: isEstimate ?? this.isEstimate,
      archived: archived ?? this.archived,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (substanceRef.present) {
      map['substance_ref'] = Variable<String>(substanceRef.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (unit.present) {
      map['unit'] = Variable<String>(unit.value);
    }
    if (dosePerUnit.present) {
      map['dose_per_unit'] = Variable<double>(dosePerUnit.value);
    }
    if (isEstimate.present) {
      map['is_estimate'] = Variable<bool>(isEstimate.value);
    }
    if (archived.present) {
      map['archived'] = Variable<bool>(archived.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CustomUnitsCompanion(')
          ..write('id: $id, ')
          ..write('substanceRef: $substanceRef, ')
          ..write('name: $name, ')
          ..write('unit: $unit, ')
          ..write('dosePerUnit: $dosePerUnit, ')
          ..write('isEstimate: $isEstimate, ')
          ..write('archived: $archived, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $IngestionsTable extends Ingestions
    with TableInfo<$IngestionsTable, IngestionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $IngestionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _experienceIdMeta = const VerificationMeta(
    'experienceId',
  );
  @override
  late final GeneratedColumn<String> experienceId = GeneratedColumn<String>(
    'experience_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES experience (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _substanceRefMeta = const VerificationMeta(
    'substanceRef',
  );
  @override
  late final GeneratedColumn<String> substanceRef = GeneratedColumn<String>(
    'substance_ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _routeMeta = const VerificationMeta('route');
  @override
  late final GeneratedColumn<String> route = GeneratedColumn<String>(
    'route',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _doseMeta = const VerificationMeta('dose');
  @override
  late final GeneratedColumn<double> dose = GeneratedColumn<double>(
    'dose',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _unitsMeta = const VerificationMeta('units');
  @override
  late final GeneratedColumn<String> units = GeneratedColumn<String>(
    'units',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isEstimateMeta = const VerificationMeta(
    'isEstimate',
  );
  @override
  late final GeneratedColumn<bool> isEstimate = GeneratedColumn<bool>(
    'is_estimate',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_estimate" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _estimateDeviationMeta = const VerificationMeta(
    'estimateDeviation',
  );
  @override
  late final GeneratedColumn<double> estimateDeviation =
      GeneratedColumn<double>(
        'estimate_deviation',
        aliasedName,
        true,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _startAtMeta = const VerificationMeta(
    'startAt',
  );
  @override
  late final GeneratedColumn<int> startAt = GeneratedColumn<int>(
    'start_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endAtMeta = const VerificationMeta('endAt');
  @override
  late final GeneratedColumn<int> endAt = GeneratedColumn<int>(
    'end_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _tzMeta = const VerificationMeta('tz');
  @override
  late final GeneratedColumn<String> tz = GeneratedColumn<String>(
    'tz',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stomachMeta = const VerificationMeta(
    'stomach',
  );
  @override
  late final GeneratedColumn<String> stomach = GeneratedColumn<String>(
    'stomach',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _consumerNameMeta = const VerificationMeta(
    'consumerName',
  );
  @override
  late final GeneratedColumn<String> consumerName = GeneratedColumn<String>(
    'consumer_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _isPlannedMeta = const VerificationMeta(
    'isPlanned',
  );
  @override
  late final GeneratedColumn<bool> isPlanned = GeneratedColumn<bool>(
    'is_planned',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_planned" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _customUnitIdMeta = const VerificationMeta(
    'customUnitId',
  );
  @override
  late final GeneratedColumn<String> customUnitId = GeneratedColumn<String>(
    'custom_unit_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES custom_unit (id) ON DELETE RESTRICT',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    experienceId,
    substanceRef,
    route,
    dose,
    units,
    isEstimate,
    estimateDeviation,
    startAt,
    endAt,
    tz,
    stomach,
    consumerName,
    notes,
    isPlanned,
    customUnitId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ingestion';
  @override
  VerificationContext validateIntegrity(
    Insertable<IngestionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('experience_id')) {
      context.handle(
        _experienceIdMeta,
        experienceId.isAcceptableOrUnknown(
          data['experience_id']!,
          _experienceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_experienceIdMeta);
    }
    if (data.containsKey('substance_ref')) {
      context.handle(
        _substanceRefMeta,
        substanceRef.isAcceptableOrUnknown(
          data['substance_ref']!,
          _substanceRefMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_substanceRefMeta);
    }
    if (data.containsKey('route')) {
      context.handle(
        _routeMeta,
        route.isAcceptableOrUnknown(data['route']!, _routeMeta),
      );
    } else if (isInserting) {
      context.missing(_routeMeta);
    }
    if (data.containsKey('dose')) {
      context.handle(
        _doseMeta,
        dose.isAcceptableOrUnknown(data['dose']!, _doseMeta),
      );
    }
    if (data.containsKey('units')) {
      context.handle(
        _unitsMeta,
        units.isAcceptableOrUnknown(data['units']!, _unitsMeta),
      );
    } else if (isInserting) {
      context.missing(_unitsMeta);
    }
    if (data.containsKey('is_estimate')) {
      context.handle(
        _isEstimateMeta,
        isEstimate.isAcceptableOrUnknown(data['is_estimate']!, _isEstimateMeta),
      );
    }
    if (data.containsKey('estimate_deviation')) {
      context.handle(
        _estimateDeviationMeta,
        estimateDeviation.isAcceptableOrUnknown(
          data['estimate_deviation']!,
          _estimateDeviationMeta,
        ),
      );
    }
    if (data.containsKey('start_at')) {
      context.handle(
        _startAtMeta,
        startAt.isAcceptableOrUnknown(data['start_at']!, _startAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startAtMeta);
    }
    if (data.containsKey('end_at')) {
      context.handle(
        _endAtMeta,
        endAt.isAcceptableOrUnknown(data['end_at']!, _endAtMeta),
      );
    }
    if (data.containsKey('tz')) {
      context.handle(_tzMeta, tz.isAcceptableOrUnknown(data['tz']!, _tzMeta));
    } else if (isInserting) {
      context.missing(_tzMeta);
    }
    if (data.containsKey('stomach')) {
      context.handle(
        _stomachMeta,
        stomach.isAcceptableOrUnknown(data['stomach']!, _stomachMeta),
      );
    }
    if (data.containsKey('consumer_name')) {
      context.handle(
        _consumerNameMeta,
        consumerName.isAcceptableOrUnknown(
          data['consumer_name']!,
          _consumerNameMeta,
        ),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('is_planned')) {
      context.handle(
        _isPlannedMeta,
        isPlanned.isAcceptableOrUnknown(data['is_planned']!, _isPlannedMeta),
      );
    }
    if (data.containsKey('custom_unit_id')) {
      context.handle(
        _customUnitIdMeta,
        customUnitId.isAcceptableOrUnknown(
          data['custom_unit_id']!,
          _customUnitIdMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  IngestionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return IngestionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      experienceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}experience_id'],
      )!,
      substanceRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}substance_ref'],
      )!,
      route: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route'],
      )!,
      dose: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}dose'],
      ),
      units: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}units'],
      )!,
      isEstimate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_estimate'],
      )!,
      estimateDeviation: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}estimate_deviation'],
      ),
      startAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}start_at'],
      )!,
      endAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}end_at'],
      ),
      tz: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tz'],
      )!,
      stomach: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stomach'],
      ),
      consumerName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}consumer_name'],
      ),
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      )!,
      isPlanned: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_planned'],
      )!,
      customUnitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}custom_unit_id'],
      ),
    );
  }

  @override
  $IngestionsTable createAlias(String alias) {
    return $IngestionsTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class IngestionRow extends DataClass implements Insertable<IngestionRow> {
  /// UUIDv7.
  final String id;

  /// The experience it belongs to; deleting the experience deletes it.
  final String experienceId;

  /// Canonical substance name from the dataset, or a custom substance id.
  final String substanceRef;

  /// Route of administration, as named in the dataset.
  final String route;

  /// The dose, null when unknown.
  final double? dose;

  /// The unit of [dose].
  final String units;

  /// Whether [dose] is an estimate.
  final bool isEstimate;

  /// Standard deviation of an estimated dose, in [units].
  final double? estimateDeviation;

  /// When the ingestion started, UTC milliseconds.
  final int startAt;

  /// When a time-range ingestion ended, UTC milliseconds; null for a single
  /// instant.
  final int? endAt;

  /// The IANA zone identifier at logging time, such as "Europe/Madrid".
  final String tz;

  /// Stomach fullness, null when not given.
  final String? stomach;

  /// A named companion, or null for the user.
  final String? consumerName;

  /// Free text notes.
  final String notes;

  /// A planned redose (UC-04), drawn dashed until it is turned into a real
  /// ingestion; only a planned ingestion may lie in the future (UC-02).
  final bool isPlanned;

  /// The custom unit the dose is counted in, if any. A unit in use cannot be
  /// deleted (it is archived instead).
  final String? customUnitId;
  const IngestionRow({
    required this.id,
    required this.experienceId,
    required this.substanceRef,
    required this.route,
    this.dose,
    required this.units,
    required this.isEstimate,
    this.estimateDeviation,
    required this.startAt,
    this.endAt,
    required this.tz,
    this.stomach,
    this.consumerName,
    required this.notes,
    required this.isPlanned,
    this.customUnitId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['experience_id'] = Variable<String>(experienceId);
    map['substance_ref'] = Variable<String>(substanceRef);
    map['route'] = Variable<String>(route);
    if (!nullToAbsent || dose != null) {
      map['dose'] = Variable<double>(dose);
    }
    map['units'] = Variable<String>(units);
    map['is_estimate'] = Variable<bool>(isEstimate);
    if (!nullToAbsent || estimateDeviation != null) {
      map['estimate_deviation'] = Variable<double>(estimateDeviation);
    }
    map['start_at'] = Variable<int>(startAt);
    if (!nullToAbsent || endAt != null) {
      map['end_at'] = Variable<int>(endAt);
    }
    map['tz'] = Variable<String>(tz);
    if (!nullToAbsent || stomach != null) {
      map['stomach'] = Variable<String>(stomach);
    }
    if (!nullToAbsent || consumerName != null) {
      map['consumer_name'] = Variable<String>(consumerName);
    }
    map['notes'] = Variable<String>(notes);
    map['is_planned'] = Variable<bool>(isPlanned);
    if (!nullToAbsent || customUnitId != null) {
      map['custom_unit_id'] = Variable<String>(customUnitId);
    }
    return map;
  }

  IngestionsCompanion toCompanion(bool nullToAbsent) {
    return IngestionsCompanion(
      id: Value(id),
      experienceId: Value(experienceId),
      substanceRef: Value(substanceRef),
      route: Value(route),
      dose: dose == null && nullToAbsent ? const Value.absent() : Value(dose),
      units: Value(units),
      isEstimate: Value(isEstimate),
      estimateDeviation: estimateDeviation == null && nullToAbsent
          ? const Value.absent()
          : Value(estimateDeviation),
      startAt: Value(startAt),
      endAt: endAt == null && nullToAbsent
          ? const Value.absent()
          : Value(endAt),
      tz: Value(tz),
      stomach: stomach == null && nullToAbsent
          ? const Value.absent()
          : Value(stomach),
      consumerName: consumerName == null && nullToAbsent
          ? const Value.absent()
          : Value(consumerName),
      notes: Value(notes),
      isPlanned: Value(isPlanned),
      customUnitId: customUnitId == null && nullToAbsent
          ? const Value.absent()
          : Value(customUnitId),
    );
  }

  factory IngestionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return IngestionRow(
      id: serializer.fromJson<String>(json['id']),
      experienceId: serializer.fromJson<String>(json['experienceId']),
      substanceRef: serializer.fromJson<String>(json['substanceRef']),
      route: serializer.fromJson<String>(json['route']),
      dose: serializer.fromJson<double?>(json['dose']),
      units: serializer.fromJson<String>(json['units']),
      isEstimate: serializer.fromJson<bool>(json['isEstimate']),
      estimateDeviation: serializer.fromJson<double?>(
        json['estimateDeviation'],
      ),
      startAt: serializer.fromJson<int>(json['startAt']),
      endAt: serializer.fromJson<int?>(json['endAt']),
      tz: serializer.fromJson<String>(json['tz']),
      stomach: serializer.fromJson<String?>(json['stomach']),
      consumerName: serializer.fromJson<String?>(json['consumerName']),
      notes: serializer.fromJson<String>(json['notes']),
      isPlanned: serializer.fromJson<bool>(json['isPlanned']),
      customUnitId: serializer.fromJson<String?>(json['customUnitId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'experienceId': serializer.toJson<String>(experienceId),
      'substanceRef': serializer.toJson<String>(substanceRef),
      'route': serializer.toJson<String>(route),
      'dose': serializer.toJson<double?>(dose),
      'units': serializer.toJson<String>(units),
      'isEstimate': serializer.toJson<bool>(isEstimate),
      'estimateDeviation': serializer.toJson<double?>(estimateDeviation),
      'startAt': serializer.toJson<int>(startAt),
      'endAt': serializer.toJson<int?>(endAt),
      'tz': serializer.toJson<String>(tz),
      'stomach': serializer.toJson<String?>(stomach),
      'consumerName': serializer.toJson<String?>(consumerName),
      'notes': serializer.toJson<String>(notes),
      'isPlanned': serializer.toJson<bool>(isPlanned),
      'customUnitId': serializer.toJson<String?>(customUnitId),
    };
  }

  IngestionRow copyWith({
    String? id,
    String? experienceId,
    String? substanceRef,
    String? route,
    Value<double?> dose = const Value.absent(),
    String? units,
    bool? isEstimate,
    Value<double?> estimateDeviation = const Value.absent(),
    int? startAt,
    Value<int?> endAt = const Value.absent(),
    String? tz,
    Value<String?> stomach = const Value.absent(),
    Value<String?> consumerName = const Value.absent(),
    String? notes,
    bool? isPlanned,
    Value<String?> customUnitId = const Value.absent(),
  }) => IngestionRow(
    id: id ?? this.id,
    experienceId: experienceId ?? this.experienceId,
    substanceRef: substanceRef ?? this.substanceRef,
    route: route ?? this.route,
    dose: dose.present ? dose.value : this.dose,
    units: units ?? this.units,
    isEstimate: isEstimate ?? this.isEstimate,
    estimateDeviation: estimateDeviation.present
        ? estimateDeviation.value
        : this.estimateDeviation,
    startAt: startAt ?? this.startAt,
    endAt: endAt.present ? endAt.value : this.endAt,
    tz: tz ?? this.tz,
    stomach: stomach.present ? stomach.value : this.stomach,
    consumerName: consumerName.present ? consumerName.value : this.consumerName,
    notes: notes ?? this.notes,
    isPlanned: isPlanned ?? this.isPlanned,
    customUnitId: customUnitId.present ? customUnitId.value : this.customUnitId,
  );
  IngestionRow copyWithCompanion(IngestionsCompanion data) {
    return IngestionRow(
      id: data.id.present ? data.id.value : this.id,
      experienceId: data.experienceId.present
          ? data.experienceId.value
          : this.experienceId,
      substanceRef: data.substanceRef.present
          ? data.substanceRef.value
          : this.substanceRef,
      route: data.route.present ? data.route.value : this.route,
      dose: data.dose.present ? data.dose.value : this.dose,
      units: data.units.present ? data.units.value : this.units,
      isEstimate: data.isEstimate.present
          ? data.isEstimate.value
          : this.isEstimate,
      estimateDeviation: data.estimateDeviation.present
          ? data.estimateDeviation.value
          : this.estimateDeviation,
      startAt: data.startAt.present ? data.startAt.value : this.startAt,
      endAt: data.endAt.present ? data.endAt.value : this.endAt,
      tz: data.tz.present ? data.tz.value : this.tz,
      stomach: data.stomach.present ? data.stomach.value : this.stomach,
      consumerName: data.consumerName.present
          ? data.consumerName.value
          : this.consumerName,
      notes: data.notes.present ? data.notes.value : this.notes,
      isPlanned: data.isPlanned.present ? data.isPlanned.value : this.isPlanned,
      customUnitId: data.customUnitId.present
          ? data.customUnitId.value
          : this.customUnitId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('IngestionRow(')
          ..write('id: $id, ')
          ..write('experienceId: $experienceId, ')
          ..write('substanceRef: $substanceRef, ')
          ..write('route: $route, ')
          ..write('dose: $dose, ')
          ..write('units: $units, ')
          ..write('isEstimate: $isEstimate, ')
          ..write('estimateDeviation: $estimateDeviation, ')
          ..write('startAt: $startAt, ')
          ..write('endAt: $endAt, ')
          ..write('tz: $tz, ')
          ..write('stomach: $stomach, ')
          ..write('consumerName: $consumerName, ')
          ..write('notes: $notes, ')
          ..write('isPlanned: $isPlanned, ')
          ..write('customUnitId: $customUnitId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    experienceId,
    substanceRef,
    route,
    dose,
    units,
    isEstimate,
    estimateDeviation,
    startAt,
    endAt,
    tz,
    stomach,
    consumerName,
    notes,
    isPlanned,
    customUnitId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IngestionRow &&
          other.id == this.id &&
          other.experienceId == this.experienceId &&
          other.substanceRef == this.substanceRef &&
          other.route == this.route &&
          other.dose == this.dose &&
          other.units == this.units &&
          other.isEstimate == this.isEstimate &&
          other.estimateDeviation == this.estimateDeviation &&
          other.startAt == this.startAt &&
          other.endAt == this.endAt &&
          other.tz == this.tz &&
          other.stomach == this.stomach &&
          other.consumerName == this.consumerName &&
          other.notes == this.notes &&
          other.isPlanned == this.isPlanned &&
          other.customUnitId == this.customUnitId);
}

class IngestionsCompanion extends UpdateCompanion<IngestionRow> {
  final Value<String> id;
  final Value<String> experienceId;
  final Value<String> substanceRef;
  final Value<String> route;
  final Value<double?> dose;
  final Value<String> units;
  final Value<bool> isEstimate;
  final Value<double?> estimateDeviation;
  final Value<int> startAt;
  final Value<int?> endAt;
  final Value<String> tz;
  final Value<String?> stomach;
  final Value<String?> consumerName;
  final Value<String> notes;
  final Value<bool> isPlanned;
  final Value<String?> customUnitId;
  final Value<int> rowid;
  const IngestionsCompanion({
    this.id = const Value.absent(),
    this.experienceId = const Value.absent(),
    this.substanceRef = const Value.absent(),
    this.route = const Value.absent(),
    this.dose = const Value.absent(),
    this.units = const Value.absent(),
    this.isEstimate = const Value.absent(),
    this.estimateDeviation = const Value.absent(),
    this.startAt = const Value.absent(),
    this.endAt = const Value.absent(),
    this.tz = const Value.absent(),
    this.stomach = const Value.absent(),
    this.consumerName = const Value.absent(),
    this.notes = const Value.absent(),
    this.isPlanned = const Value.absent(),
    this.customUnitId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  IngestionsCompanion.insert({
    required String id,
    required String experienceId,
    required String substanceRef,
    required String route,
    this.dose = const Value.absent(),
    required String units,
    this.isEstimate = const Value.absent(),
    this.estimateDeviation = const Value.absent(),
    required int startAt,
    this.endAt = const Value.absent(),
    required String tz,
    this.stomach = const Value.absent(),
    this.consumerName = const Value.absent(),
    this.notes = const Value.absent(),
    this.isPlanned = const Value.absent(),
    this.customUnitId = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       experienceId = Value(experienceId),
       substanceRef = Value(substanceRef),
       route = Value(route),
       units = Value(units),
       startAt = Value(startAt),
       tz = Value(tz);
  static Insertable<IngestionRow> custom({
    Expression<String>? id,
    Expression<String>? experienceId,
    Expression<String>? substanceRef,
    Expression<String>? route,
    Expression<double>? dose,
    Expression<String>? units,
    Expression<bool>? isEstimate,
    Expression<double>? estimateDeviation,
    Expression<int>? startAt,
    Expression<int>? endAt,
    Expression<String>? tz,
    Expression<String>? stomach,
    Expression<String>? consumerName,
    Expression<String>? notes,
    Expression<bool>? isPlanned,
    Expression<String>? customUnitId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (experienceId != null) 'experience_id': experienceId,
      if (substanceRef != null) 'substance_ref': substanceRef,
      if (route != null) 'route': route,
      if (dose != null) 'dose': dose,
      if (units != null) 'units': units,
      if (isEstimate != null) 'is_estimate': isEstimate,
      if (estimateDeviation != null) 'estimate_deviation': estimateDeviation,
      if (startAt != null) 'start_at': startAt,
      if (endAt != null) 'end_at': endAt,
      if (tz != null) 'tz': tz,
      if (stomach != null) 'stomach': stomach,
      if (consumerName != null) 'consumer_name': consumerName,
      if (notes != null) 'notes': notes,
      if (isPlanned != null) 'is_planned': isPlanned,
      if (customUnitId != null) 'custom_unit_id': customUnitId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  IngestionsCompanion copyWith({
    Value<String>? id,
    Value<String>? experienceId,
    Value<String>? substanceRef,
    Value<String>? route,
    Value<double?>? dose,
    Value<String>? units,
    Value<bool>? isEstimate,
    Value<double?>? estimateDeviation,
    Value<int>? startAt,
    Value<int?>? endAt,
    Value<String>? tz,
    Value<String?>? stomach,
    Value<String?>? consumerName,
    Value<String>? notes,
    Value<bool>? isPlanned,
    Value<String?>? customUnitId,
    Value<int>? rowid,
  }) {
    return IngestionsCompanion(
      id: id ?? this.id,
      experienceId: experienceId ?? this.experienceId,
      substanceRef: substanceRef ?? this.substanceRef,
      route: route ?? this.route,
      dose: dose ?? this.dose,
      units: units ?? this.units,
      isEstimate: isEstimate ?? this.isEstimate,
      estimateDeviation: estimateDeviation ?? this.estimateDeviation,
      startAt: startAt ?? this.startAt,
      endAt: endAt ?? this.endAt,
      tz: tz ?? this.tz,
      stomach: stomach ?? this.stomach,
      consumerName: consumerName ?? this.consumerName,
      notes: notes ?? this.notes,
      isPlanned: isPlanned ?? this.isPlanned,
      customUnitId: customUnitId ?? this.customUnitId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (experienceId.present) {
      map['experience_id'] = Variable<String>(experienceId.value);
    }
    if (substanceRef.present) {
      map['substance_ref'] = Variable<String>(substanceRef.value);
    }
    if (route.present) {
      map['route'] = Variable<String>(route.value);
    }
    if (dose.present) {
      map['dose'] = Variable<double>(dose.value);
    }
    if (units.present) {
      map['units'] = Variable<String>(units.value);
    }
    if (isEstimate.present) {
      map['is_estimate'] = Variable<bool>(isEstimate.value);
    }
    if (estimateDeviation.present) {
      map['estimate_deviation'] = Variable<double>(estimateDeviation.value);
    }
    if (startAt.present) {
      map['start_at'] = Variable<int>(startAt.value);
    }
    if (endAt.present) {
      map['end_at'] = Variable<int>(endAt.value);
    }
    if (tz.present) {
      map['tz'] = Variable<String>(tz.value);
    }
    if (stomach.present) {
      map['stomach'] = Variable<String>(stomach.value);
    }
    if (consumerName.present) {
      map['consumer_name'] = Variable<String>(consumerName.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (isPlanned.present) {
      map['is_planned'] = Variable<bool>(isPlanned.value);
    }
    if (customUnitId.present) {
      map['custom_unit_id'] = Variable<String>(customUnitId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('IngestionsCompanion(')
          ..write('id: $id, ')
          ..write('experienceId: $experienceId, ')
          ..write('substanceRef: $substanceRef, ')
          ..write('route: $route, ')
          ..write('dose: $dose, ')
          ..write('units: $units, ')
          ..write('isEstimate: $isEstimate, ')
          ..write('estimateDeviation: $estimateDeviation, ')
          ..write('startAt: $startAt, ')
          ..write('endAt: $endAt, ')
          ..write('tz: $tz, ')
          ..write('stomach: $stomach, ')
          ..write('consumerName: $consumerName, ')
          ..write('notes: $notes, ')
          ..write('isPlanned: $isPlanned, ')
          ..write('customUnitId: $customUnitId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SubstanceColorsTable extends SubstanceColors
    with TableInfo<$SubstanceColorsTable, SubstanceColorRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SubstanceColorsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _substanceRefMeta = const VerificationMeta(
    'substanceRef',
  );
  @override
  late final GeneratedColumn<String> substanceRef = GeneratedColumn<String>(
    'substance_ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorArgbMeta = const VerificationMeta(
    'colorArgb',
  );
  @override
  late final GeneratedColumn<int> colorArgb = GeneratedColumn<int>(
    'color_argb',
    aliasedName,
    false,
    check: () => ComparableExpr(colorArgb).isBetweenValues(0, 0xFFFFFFFF),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [substanceRef, colorArgb];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'substance_color';
  @override
  VerificationContext validateIntegrity(
    Insertable<SubstanceColorRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('substance_ref')) {
      context.handle(
        _substanceRefMeta,
        substanceRef.isAcceptableOrUnknown(
          data['substance_ref']!,
          _substanceRefMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_substanceRefMeta);
    }
    if (data.containsKey('color_argb')) {
      context.handle(
        _colorArgbMeta,
        colorArgb.isAcceptableOrUnknown(data['color_argb']!, _colorArgbMeta),
      );
    } else if (isInserting) {
      context.missing(_colorArgbMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {substanceRef};
  @override
  SubstanceColorRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SubstanceColorRow(
      substanceRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}substance_ref'],
      )!,
      colorArgb: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_argb'],
      )!,
    );
  }

  @override
  $SubstanceColorsTable createAlias(String alias) {
    return $SubstanceColorsTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class SubstanceColorRow extends DataClass
    implements Insertable<SubstanceColorRow> {
  /// Canonical substance name or custom substance id.
  final String substanceRef;

  /// The color as 0xAARRGGBB.
  final int colorArgb;
  const SubstanceColorRow({
    required this.substanceRef,
    required this.colorArgb,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['substance_ref'] = Variable<String>(substanceRef);
    map['color_argb'] = Variable<int>(colorArgb);
    return map;
  }

  SubstanceColorsCompanion toCompanion(bool nullToAbsent) {
    return SubstanceColorsCompanion(
      substanceRef: Value(substanceRef),
      colorArgb: Value(colorArgb),
    );
  }

  factory SubstanceColorRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SubstanceColorRow(
      substanceRef: serializer.fromJson<String>(json['substanceRef']),
      colorArgb: serializer.fromJson<int>(json['colorArgb']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'substanceRef': serializer.toJson<String>(substanceRef),
      'colorArgb': serializer.toJson<int>(colorArgb),
    };
  }

  SubstanceColorRow copyWith({String? substanceRef, int? colorArgb}) =>
      SubstanceColorRow(
        substanceRef: substanceRef ?? this.substanceRef,
        colorArgb: colorArgb ?? this.colorArgb,
      );
  SubstanceColorRow copyWithCompanion(SubstanceColorsCompanion data) {
    return SubstanceColorRow(
      substanceRef: data.substanceRef.present
          ? data.substanceRef.value
          : this.substanceRef,
      colorArgb: data.colorArgb.present ? data.colorArgb.value : this.colorArgb,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SubstanceColorRow(')
          ..write('substanceRef: $substanceRef, ')
          ..write('colorArgb: $colorArgb')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(substanceRef, colorArgb);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SubstanceColorRow &&
          other.substanceRef == this.substanceRef &&
          other.colorArgb == this.colorArgb);
}

class SubstanceColorsCompanion extends UpdateCompanion<SubstanceColorRow> {
  final Value<String> substanceRef;
  final Value<int> colorArgb;
  final Value<int> rowid;
  const SubstanceColorsCompanion({
    this.substanceRef = const Value.absent(),
    this.colorArgb = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SubstanceColorsCompanion.insert({
    required String substanceRef,
    required int colorArgb,
    this.rowid = const Value.absent(),
  }) : substanceRef = Value(substanceRef),
       colorArgb = Value(colorArgb);
  static Insertable<SubstanceColorRow> custom({
    Expression<String>? substanceRef,
    Expression<int>? colorArgb,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (substanceRef != null) 'substance_ref': substanceRef,
      if (colorArgb != null) 'color_argb': colorArgb,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SubstanceColorsCompanion copyWith({
    Value<String>? substanceRef,
    Value<int>? colorArgb,
    Value<int>? rowid,
  }) {
    return SubstanceColorsCompanion(
      substanceRef: substanceRef ?? this.substanceRef,
      colorArgb: colorArgb ?? this.colorArgb,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (substanceRef.present) {
      map['substance_ref'] = Variable<String>(substanceRef.value);
    }
    if (colorArgb.present) {
      map['color_argb'] = Variable<int>(colorArgb.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SubstanceColorsCompanion(')
          ..write('substanceRef: $substanceRef, ')
          ..write('colorArgb: $colorArgb, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CustomSubstancesTable extends CustomSubstances
    with TableInfo<$CustomSubstancesTable, CustomSubstanceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CustomSubstancesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unitsMeta = const VerificationMeta('units');
  @override
  late final GeneratedColumn<String> units = GeneratedColumn<String>(
    'units',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, units, description];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'custom_substance';
  @override
  VerificationContext validateIntegrity(
    Insertable<CustomSubstanceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('units')) {
      context.handle(
        _unitsMeta,
        units.isAcceptableOrUnknown(data['units']!, _unitsMeta),
      );
    } else if (isInserting) {
      context.missing(_unitsMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CustomSubstanceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CustomSubstanceRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      units: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}units'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
    );
  }

  @override
  $CustomSubstancesTable createAlias(String alias) {
    return $CustomSubstancesTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class CustomSubstanceRow extends DataClass
    implements Insertable<CustomSubstanceRow> {
  /// UUIDv7.
  final String id;

  /// The substance's name.
  final String name;

  /// Its default units, such as "mg".
  final String units;

  /// Free text description.
  final String description;
  const CustomSubstanceRow({
    required this.id,
    required this.name,
    required this.units,
    required this.description,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['units'] = Variable<String>(units);
    map['description'] = Variable<String>(description);
    return map;
  }

  CustomSubstancesCompanion toCompanion(bool nullToAbsent) {
    return CustomSubstancesCompanion(
      id: Value(id),
      name: Value(name),
      units: Value(units),
      description: Value(description),
    );
  }

  factory CustomSubstanceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CustomSubstanceRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      units: serializer.fromJson<String>(json['units']),
      description: serializer.fromJson<String>(json['description']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'units': serializer.toJson<String>(units),
      'description': serializer.toJson<String>(description),
    };
  }

  CustomSubstanceRow copyWith({
    String? id,
    String? name,
    String? units,
    String? description,
  }) => CustomSubstanceRow(
    id: id ?? this.id,
    name: name ?? this.name,
    units: units ?? this.units,
    description: description ?? this.description,
  );
  CustomSubstanceRow copyWithCompanion(CustomSubstancesCompanion data) {
    return CustomSubstanceRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      units: data.units.present ? data.units.value : this.units,
      description: data.description.present
          ? data.description.value
          : this.description,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CustomSubstanceRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('units: $units, ')
          ..write('description: $description')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, units, description);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CustomSubstanceRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.units == this.units &&
          other.description == this.description);
}

class CustomSubstancesCompanion extends UpdateCompanion<CustomSubstanceRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> units;
  final Value<String> description;
  final Value<int> rowid;
  const CustomSubstancesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.units = const Value.absent(),
    this.description = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CustomSubstancesCompanion.insert({
    required String id,
    required String name,
    required String units,
    this.description = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       units = Value(units);
  static Insertable<CustomSubstanceRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? units,
    Expression<String>? description,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (units != null) 'units': units,
      if (description != null) 'description': description,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CustomSubstancesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? units,
    Value<String>? description,
    Value<int>? rowid,
  }) {
    return CustomSubstancesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      units: units ?? this.units,
      description: description ?? this.description,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (units.present) {
      map['units'] = Variable<String>(units.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CustomSubstancesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('units: $units, ')
          ..write('description: $description, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ShulginRatingsTable extends ShulginRatings
    with TableInfo<$ShulginRatingsTable, ShulginRatingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShulginRatingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _experienceIdMeta = const VerificationMeta(
    'experienceId',
  );
  @override
  late final GeneratedColumn<String> experienceId = GeneratedColumn<String>(
    'experience_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES experience (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<int> at = GeneratedColumn<int>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _optionMeta = const VerificationMeta('option');
  @override
  late final GeneratedColumn<String> option = GeneratedColumn<String>(
    'option',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, experienceId, at, option];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shulgin_rating';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShulginRatingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('experience_id')) {
      context.handle(
        _experienceIdMeta,
        experienceId.isAcceptableOrUnknown(
          data['experience_id']!,
          _experienceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_experienceIdMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('option')) {
      context.handle(
        _optionMeta,
        option.isAcceptableOrUnknown(data['option']!, _optionMeta),
      );
    } else if (isInserting) {
      context.missing(_optionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ShulginRatingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShulginRatingRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      experienceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}experience_id'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}at'],
      )!,
      option: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}option'],
      )!,
    );
  }

  @override
  $ShulginRatingsTable createAlias(String alias) {
    return $ShulginRatingsTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class ShulginRatingRow extends DataClass
    implements Insertable<ShulginRatingRow> {
  /// UUIDv7.
  final String id;

  /// The experience it belongs to; deleting the experience deletes it.
  final String experienceId;

  /// When the rating applies, UTC milliseconds.
  final int at;

  /// The scale from minus to four plus.
  final String option;
  const ShulginRatingRow({
    required this.id,
    required this.experienceId,
    required this.at,
    required this.option,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['experience_id'] = Variable<String>(experienceId);
    map['at'] = Variable<int>(at);
    map['option'] = Variable<String>(option);
    return map;
  }

  ShulginRatingsCompanion toCompanion(bool nullToAbsent) {
    return ShulginRatingsCompanion(
      id: Value(id),
      experienceId: Value(experienceId),
      at: Value(at),
      option: Value(option),
    );
  }

  factory ShulginRatingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShulginRatingRow(
      id: serializer.fromJson<String>(json['id']),
      experienceId: serializer.fromJson<String>(json['experienceId']),
      at: serializer.fromJson<int>(json['at']),
      option: serializer.fromJson<String>(json['option']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'experienceId': serializer.toJson<String>(experienceId),
      'at': serializer.toJson<int>(at),
      'option': serializer.toJson<String>(option),
    };
  }

  ShulginRatingRow copyWith({
    String? id,
    String? experienceId,
    int? at,
    String? option,
  }) => ShulginRatingRow(
    id: id ?? this.id,
    experienceId: experienceId ?? this.experienceId,
    at: at ?? this.at,
    option: option ?? this.option,
  );
  ShulginRatingRow copyWithCompanion(ShulginRatingsCompanion data) {
    return ShulginRatingRow(
      id: data.id.present ? data.id.value : this.id,
      experienceId: data.experienceId.present
          ? data.experienceId.value
          : this.experienceId,
      at: data.at.present ? data.at.value : this.at,
      option: data.option.present ? data.option.value : this.option,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShulginRatingRow(')
          ..write('id: $id, ')
          ..write('experienceId: $experienceId, ')
          ..write('at: $at, ')
          ..write('option: $option')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, experienceId, at, option);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShulginRatingRow &&
          other.id == this.id &&
          other.experienceId == this.experienceId &&
          other.at == this.at &&
          other.option == this.option);
}

class ShulginRatingsCompanion extends UpdateCompanion<ShulginRatingRow> {
  final Value<String> id;
  final Value<String> experienceId;
  final Value<int> at;
  final Value<String> option;
  final Value<int> rowid;
  const ShulginRatingsCompanion({
    this.id = const Value.absent(),
    this.experienceId = const Value.absent(),
    this.at = const Value.absent(),
    this.option = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ShulginRatingsCompanion.insert({
    required String id,
    required String experienceId,
    required int at,
    required String option,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       experienceId = Value(experienceId),
       at = Value(at),
       option = Value(option);
  static Insertable<ShulginRatingRow> custom({
    Expression<String>? id,
    Expression<String>? experienceId,
    Expression<int>? at,
    Expression<String>? option,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (experienceId != null) 'experience_id': experienceId,
      if (at != null) 'at': at,
      if (option != null) 'option': option,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ShulginRatingsCompanion copyWith({
    Value<String>? id,
    Value<String>? experienceId,
    Value<int>? at,
    Value<String>? option,
    Value<int>? rowid,
  }) {
    return ShulginRatingsCompanion(
      id: id ?? this.id,
      experienceId: experienceId ?? this.experienceId,
      at: at ?? this.at,
      option: option ?? this.option,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (experienceId.present) {
      map['experience_id'] = Variable<String>(experienceId.value);
    }
    if (at.present) {
      map['at'] = Variable<int>(at.value);
    }
    if (option.present) {
      map['option'] = Variable<String>(option.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ShulginRatingsCompanion(')
          ..write('id: $id, ')
          ..write('experienceId: $experienceId, ')
          ..write('at: $at, ')
          ..write('option: $option, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TimedNotesTable extends TimedNotes
    with TableInfo<$TimedNotesTable, TimedNoteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TimedNotesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _experienceIdMeta = const VerificationMeta(
    'experienceId',
  );
  @override
  late final GeneratedColumn<String> experienceId = GeneratedColumn<String>(
    'experience_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES experience (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _atMeta = const VerificationMeta('at');
  @override
  late final GeneratedColumn<int> at = GeneratedColumn<int>(
    'at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteTextMeta = const VerificationMeta(
    'noteText',
  );
  @override
  late final GeneratedColumn<String> noteText = GeneratedColumn<String>(
    'text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorArgbMeta = const VerificationMeta(
    'colorArgb',
  );
  @override
  late final GeneratedColumn<int> colorArgb = GeneratedColumn<int>(
    'color_argb',
    aliasedName,
    false,
    check: () => ComparableExpr(colorArgb).isBetweenValues(0, 0xFFFFFFFF),
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _showInTimelineMeta = const VerificationMeta(
    'showInTimeline',
  );
  @override
  late final GeneratedColumn<bool> showInTimeline = GeneratedColumn<bool>(
    'show_in_timeline',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("show_in_timeline" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    experienceId,
    at,
    noteText,
    colorArgb,
    showInTimeline,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'timed_note';
  @override
  VerificationContext validateIntegrity(
    Insertable<TimedNoteRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('experience_id')) {
      context.handle(
        _experienceIdMeta,
        experienceId.isAcceptableOrUnknown(
          data['experience_id']!,
          _experienceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_experienceIdMeta);
    }
    if (data.containsKey('at')) {
      context.handle(_atMeta, at.isAcceptableOrUnknown(data['at']!, _atMeta));
    } else if (isInserting) {
      context.missing(_atMeta);
    }
    if (data.containsKey('text')) {
      context.handle(
        _noteTextMeta,
        noteText.isAcceptableOrUnknown(data['text']!, _noteTextMeta),
      );
    } else if (isInserting) {
      context.missing(_noteTextMeta);
    }
    if (data.containsKey('color_argb')) {
      context.handle(
        _colorArgbMeta,
        colorArgb.isAcceptableOrUnknown(data['color_argb']!, _colorArgbMeta),
      );
    } else if (isInserting) {
      context.missing(_colorArgbMeta);
    }
    if (data.containsKey('show_in_timeline')) {
      context.handle(
        _showInTimelineMeta,
        showInTimeline.isAcceptableOrUnknown(
          data['show_in_timeline']!,
          _showInTimelineMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TimedNoteRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TimedNoteRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      experienceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}experience_id'],
      )!,
      at: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}at'],
      )!,
      noteText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text'],
      )!,
      colorArgb: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_argb'],
      )!,
      showInTimeline: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_in_timeline'],
      )!,
    );
  }

  @override
  $TimedNotesTable createAlias(String alias) {
    return $TimedNotesTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class TimedNoteRow extends DataClass implements Insertable<TimedNoteRow> {
  /// UUIDv7.
  final String id;

  /// The experience it belongs to; deleting the experience deletes it.
  final String experienceId;

  /// When the note applies, UTC milliseconds.
  final int at;

  /// The note.
  final String noteText;

  /// The marker color as 0xAARRGGBB.
  final int colorArgb;

  /// Whether the note is drawn on the timeline.
  final bool showInTimeline;
  const TimedNoteRow({
    required this.id,
    required this.experienceId,
    required this.at,
    required this.noteText,
    required this.colorArgb,
    required this.showInTimeline,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['experience_id'] = Variable<String>(experienceId);
    map['at'] = Variable<int>(at);
    map['text'] = Variable<String>(noteText);
    map['color_argb'] = Variable<int>(colorArgb);
    map['show_in_timeline'] = Variable<bool>(showInTimeline);
    return map;
  }

  TimedNotesCompanion toCompanion(bool nullToAbsent) {
    return TimedNotesCompanion(
      id: Value(id),
      experienceId: Value(experienceId),
      at: Value(at),
      noteText: Value(noteText),
      colorArgb: Value(colorArgb),
      showInTimeline: Value(showInTimeline),
    );
  }

  factory TimedNoteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TimedNoteRow(
      id: serializer.fromJson<String>(json['id']),
      experienceId: serializer.fromJson<String>(json['experienceId']),
      at: serializer.fromJson<int>(json['at']),
      noteText: serializer.fromJson<String>(json['noteText']),
      colorArgb: serializer.fromJson<int>(json['colorArgb']),
      showInTimeline: serializer.fromJson<bool>(json['showInTimeline']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'experienceId': serializer.toJson<String>(experienceId),
      'at': serializer.toJson<int>(at),
      'noteText': serializer.toJson<String>(noteText),
      'colorArgb': serializer.toJson<int>(colorArgb),
      'showInTimeline': serializer.toJson<bool>(showInTimeline),
    };
  }

  TimedNoteRow copyWith({
    String? id,
    String? experienceId,
    int? at,
    String? noteText,
    int? colorArgb,
    bool? showInTimeline,
  }) => TimedNoteRow(
    id: id ?? this.id,
    experienceId: experienceId ?? this.experienceId,
    at: at ?? this.at,
    noteText: noteText ?? this.noteText,
    colorArgb: colorArgb ?? this.colorArgb,
    showInTimeline: showInTimeline ?? this.showInTimeline,
  );
  TimedNoteRow copyWithCompanion(TimedNotesCompanion data) {
    return TimedNoteRow(
      id: data.id.present ? data.id.value : this.id,
      experienceId: data.experienceId.present
          ? data.experienceId.value
          : this.experienceId,
      at: data.at.present ? data.at.value : this.at,
      noteText: data.noteText.present ? data.noteText.value : this.noteText,
      colorArgb: data.colorArgb.present ? data.colorArgb.value : this.colorArgb,
      showInTimeline: data.showInTimeline.present
          ? data.showInTimeline.value
          : this.showInTimeline,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TimedNoteRow(')
          ..write('id: $id, ')
          ..write('experienceId: $experienceId, ')
          ..write('at: $at, ')
          ..write('noteText: $noteText, ')
          ..write('colorArgb: $colorArgb, ')
          ..write('showInTimeline: $showInTimeline')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, experienceId, at, noteText, colorArgb, showInTimeline);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TimedNoteRow &&
          other.id == this.id &&
          other.experienceId == this.experienceId &&
          other.at == this.at &&
          other.noteText == this.noteText &&
          other.colorArgb == this.colorArgb &&
          other.showInTimeline == this.showInTimeline);
}

class TimedNotesCompanion extends UpdateCompanion<TimedNoteRow> {
  final Value<String> id;
  final Value<String> experienceId;
  final Value<int> at;
  final Value<String> noteText;
  final Value<int> colorArgb;
  final Value<bool> showInTimeline;
  final Value<int> rowid;
  const TimedNotesCompanion({
    this.id = const Value.absent(),
    this.experienceId = const Value.absent(),
    this.at = const Value.absent(),
    this.noteText = const Value.absent(),
    this.colorArgb = const Value.absent(),
    this.showInTimeline = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  TimedNotesCompanion.insert({
    required String id,
    required String experienceId,
    required int at,
    required String noteText,
    required int colorArgb,
    this.showInTimeline = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       experienceId = Value(experienceId),
       at = Value(at),
       noteText = Value(noteText),
       colorArgb = Value(colorArgb);
  static Insertable<TimedNoteRow> custom({
    Expression<String>? id,
    Expression<String>? experienceId,
    Expression<int>? at,
    Expression<String>? noteText,
    Expression<int>? colorArgb,
    Expression<bool>? showInTimeline,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (experienceId != null) 'experience_id': experienceId,
      if (at != null) 'at': at,
      if (noteText != null) 'text': noteText,
      if (colorArgb != null) 'color_argb': colorArgb,
      if (showInTimeline != null) 'show_in_timeline': showInTimeline,
      if (rowid != null) 'rowid': rowid,
    });
  }

  TimedNotesCompanion copyWith({
    Value<String>? id,
    Value<String>? experienceId,
    Value<int>? at,
    Value<String>? noteText,
    Value<int>? colorArgb,
    Value<bool>? showInTimeline,
    Value<int>? rowid,
  }) {
    return TimedNotesCompanion(
      id: id ?? this.id,
      experienceId: experienceId ?? this.experienceId,
      at: at ?? this.at,
      noteText: noteText ?? this.noteText,
      colorArgb: colorArgb ?? this.colorArgb,
      showInTimeline: showInTimeline ?? this.showInTimeline,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (experienceId.present) {
      map['experience_id'] = Variable<String>(experienceId.value);
    }
    if (at.present) {
      map['at'] = Variable<int>(at.value);
    }
    if (noteText.present) {
      map['text'] = Variable<String>(noteText.value);
    }
    if (colorArgb.present) {
      map['color_argb'] = Variable<int>(colorArgb.value);
    }
    if (showInTimeline.present) {
      map['show_in_timeline'] = Variable<bool>(showInTimeline.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TimedNotesCompanion(')
          ..write('id: $id, ')
          ..write('experienceId: $experienceId, ')
          ..write('at: $at, ')
          ..write('noteText: $noteText, ')
          ..write('colorArgb: $colorArgb, ')
          ..write('showInTimeline: $showInTimeline, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RemindersTable extends Reminders
    with TableInfo<$RemindersTable, ReminderRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RemindersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _scheduleMeta = const VerificationMeta(
    'schedule',
  );
  @override
  late final GeneratedColumn<String> schedule = GeneratedColumn<String>(
    'schedule',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paramsMeta = const VerificationMeta('params');
  @override
  late final GeneratedColumn<String> params = GeneratedColumn<String>(
    'params',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, kind, enabled, schedule, params];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reminder';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReminderRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('schedule')) {
      context.handle(
        _scheduleMeta,
        schedule.isAcceptableOrUnknown(data['schedule']!, _scheduleMeta),
      );
    } else if (isInserting) {
      context.missing(_scheduleMeta);
    }
    if (data.containsKey('params')) {
      context.handle(
        _paramsMeta,
        params.isAcceptableOrUnknown(data['params']!, _paramsMeta),
      );
    } else if (isInserting) {
      context.missing(_paramsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReminderRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReminderRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      schedule: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}schedule'],
      )!,
      params: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}params'],
      )!,
    );
  }

  @override
  $RemindersTable createAlias(String alias) {
    return $RemindersTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class ReminderRow extends DataClass implements Insertable<ReminderRow> {
  /// UUIDv7.
  final String id;

  /// hydration, supplement, redose, frequency or planned.
  final String kind;

  /// Whether it fires; off until the user turns it on.
  final bool enabled;

  /// When it fires, as JSON.
  final String schedule;

  /// Kind-specific parameters, as JSON.
  final String params;
  const ReminderRow({
    required this.id,
    required this.kind,
    required this.enabled,
    required this.schedule,
    required this.params,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['kind'] = Variable<String>(kind);
    map['enabled'] = Variable<bool>(enabled);
    map['schedule'] = Variable<String>(schedule);
    map['params'] = Variable<String>(params);
    return map;
  }

  RemindersCompanion toCompanion(bool nullToAbsent) {
    return RemindersCompanion(
      id: Value(id),
      kind: Value(kind),
      enabled: Value(enabled),
      schedule: Value(schedule),
      params: Value(params),
    );
  }

  factory ReminderRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReminderRow(
      id: serializer.fromJson<String>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      schedule: serializer.fromJson<String>(json['schedule']),
      params: serializer.fromJson<String>(json['params']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(kind),
      'enabled': serializer.toJson<bool>(enabled),
      'schedule': serializer.toJson<String>(schedule),
      'params': serializer.toJson<String>(params),
    };
  }

  ReminderRow copyWith({
    String? id,
    String? kind,
    bool? enabled,
    String? schedule,
    String? params,
  }) => ReminderRow(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    enabled: enabled ?? this.enabled,
    schedule: schedule ?? this.schedule,
    params: params ?? this.params,
  );
  ReminderRow copyWithCompanion(RemindersCompanion data) {
    return ReminderRow(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      schedule: data.schedule.present ? data.schedule.value : this.schedule,
      params: data.params.present ? data.params.value : this.params,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReminderRow(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('enabled: $enabled, ')
          ..write('schedule: $schedule, ')
          ..write('params: $params')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, kind, enabled, schedule, params);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReminderRow &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.enabled == this.enabled &&
          other.schedule == this.schedule &&
          other.params == this.params);
}

class RemindersCompanion extends UpdateCompanion<ReminderRow> {
  final Value<String> id;
  final Value<String> kind;
  final Value<bool> enabled;
  final Value<String> schedule;
  final Value<String> params;
  final Value<int> rowid;
  const RemindersCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.enabled = const Value.absent(),
    this.schedule = const Value.absent(),
    this.params = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RemindersCompanion.insert({
    required String id,
    required String kind,
    this.enabled = const Value.absent(),
    required String schedule,
    required String params,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       schedule = Value(schedule),
       params = Value(params);
  static Insertable<ReminderRow> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<bool>? enabled,
    Expression<String>? schedule,
    Expression<String>? params,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (enabled != null) 'enabled': enabled,
      if (schedule != null) 'schedule': schedule,
      if (params != null) 'params': params,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RemindersCompanion copyWith({
    Value<String>? id,
    Value<String>? kind,
    Value<bool>? enabled,
    Value<String>? schedule,
    Value<String>? params,
    Value<int>? rowid,
  }) {
    return RemindersCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      enabled: enabled ?? this.enabled,
      schedule: schedule ?? this.schedule,
      params: params ?? this.params,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (schedule.present) {
      map['schedule'] = Variable<String>(schedule.value);
    }
    if (params.present) {
      map['params'] = Variable<String>(params.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RemindersCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('enabled: $enabled, ')
          ..write('schedule: $schedule, ')
          ..write('params: $params, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings
    with TableInfo<$SettingsTable, SettingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'setting';
  @override
  VerificationContext validateIntegrity(
    Insertable<SettingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  SettingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SettingRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class SettingRow extends DataClass implements Insertable<SettingRow> {
  /// The preference's name.
  final String key;

  /// Its value, as JSON.
  final String value;
  const SettingRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(key: Value(key), value: Value(value));
  }

  factory SettingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SettingRow(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  SettingRow copyWith({String? key, String? value}) =>
      SettingRow(key: key ?? this.key, value: value ?? this.value);
  SettingRow copyWithCompanion(SettingsCompanion data) {
    return SettingRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SettingRow(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SettingRow &&
          other.key == this.key &&
          other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<SettingRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<SettingRow> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DatasetStatesTable extends DatasetStates
    with TableInfo<$DatasetStatesTable, DatasetStateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DatasetStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _activeVersionMeta = const VerificationMeta(
    'activeVersion',
  );
  @override
  late final GeneratedColumn<String> activeVersion = GeneratedColumn<String>(
    'active_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _schemaVersionMeta = const VerificationMeta(
    'schemaVersion',
  );
  @override
  late final GeneratedColumn<String> schemaVersion = GeneratedColumn<String>(
    'schema_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sha256Meta = const VerificationMeta('sha256');
  @override
  late final GeneratedColumn<String> sha256 = GeneratedColumn<String>(
    'sha256',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _installedAtMeta = const VerificationMeta(
    'installedAt',
  );
  @override
  late final GeneratedColumn<int> installedAt = GeneratedColumn<int>(
    'installed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastCheckAtMeta = const VerificationMeta(
    'lastCheckAt',
  );
  @override
  late final GeneratedColumn<int> lastCheckAt = GeneratedColumn<int>(
    'last_check_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    activeVersion,
    schemaVersion,
    source,
    sha256,
    installedAt,
    lastCheckAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'dataset_state';
  @override
  VerificationContext validateIntegrity(
    Insertable<DatasetStateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('active_version')) {
      context.handle(
        _activeVersionMeta,
        activeVersion.isAcceptableOrUnknown(
          data['active_version']!,
          _activeVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_activeVersionMeta);
    }
    if (data.containsKey('schema_version')) {
      context.handle(
        _schemaVersionMeta,
        schemaVersion.isAcceptableOrUnknown(
          data['schema_version']!,
          _schemaVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_schemaVersionMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('sha256')) {
      context.handle(
        _sha256Meta,
        sha256.isAcceptableOrUnknown(data['sha256']!, _sha256Meta),
      );
    } else if (isInserting) {
      context.missing(_sha256Meta);
    }
    if (data.containsKey('installed_at')) {
      context.handle(
        _installedAtMeta,
        installedAt.isAcceptableOrUnknown(
          data['installed_at']!,
          _installedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_installedAtMeta);
    }
    if (data.containsKey('last_check_at')) {
      context.handle(
        _lastCheckAtMeta,
        lastCheckAt.isAcceptableOrUnknown(
          data['last_check_at']!,
          _lastCheckAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DatasetStateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DatasetStateRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      activeVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}active_version'],
      )!,
      schemaVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}schema_version'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      sha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sha256'],
      )!,
      installedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}installed_at'],
      )!,
      lastCheckAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_check_at'],
      ),
    );
  }

  @override
  $DatasetStatesTable createAlias(String alias) {
    return $DatasetStatesTable(attachedDatabase, alias);
  }

  @override
  bool get isStrict => true;
}

class DatasetStateRow extends DataClass implements Insertable<DatasetStateRow> {
  /// Always 1, so the table holds at most one row. It is the rowid, so
  /// writes name it explicitly (an upsert without it would pick rowid 2 and
  /// fail the check).
  final int id;

  /// The dataset version, such as "2026.11.20".
  final String activeVersion;

  /// The dataset schema version, such as "1.0.0".
  final String schemaVersion;

  /// bundled or downloaded.
  final String source;

  /// SHA-256 of the dataset file, lowercase hexadecimal.
  final String sha256;

  /// When this dataset became active, UTC milliseconds.
  final int installedAt;

  /// When updates were last checked, UTC milliseconds; null if never.
  final int? lastCheckAt;
  const DatasetStateRow({
    required this.id,
    required this.activeVersion,
    required this.schemaVersion,
    required this.source,
    required this.sha256,
    required this.installedAt,
    this.lastCheckAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['active_version'] = Variable<String>(activeVersion);
    map['schema_version'] = Variable<String>(schemaVersion);
    map['source'] = Variable<String>(source);
    map['sha256'] = Variable<String>(sha256);
    map['installed_at'] = Variable<int>(installedAt);
    if (!nullToAbsent || lastCheckAt != null) {
      map['last_check_at'] = Variable<int>(lastCheckAt);
    }
    return map;
  }

  DatasetStatesCompanion toCompanion(bool nullToAbsent) {
    return DatasetStatesCompanion(
      id: Value(id),
      activeVersion: Value(activeVersion),
      schemaVersion: Value(schemaVersion),
      source: Value(source),
      sha256: Value(sha256),
      installedAt: Value(installedAt),
      lastCheckAt: lastCheckAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastCheckAt),
    );
  }

  factory DatasetStateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DatasetStateRow(
      id: serializer.fromJson<int>(json['id']),
      activeVersion: serializer.fromJson<String>(json['activeVersion']),
      schemaVersion: serializer.fromJson<String>(json['schemaVersion']),
      source: serializer.fromJson<String>(json['source']),
      sha256: serializer.fromJson<String>(json['sha256']),
      installedAt: serializer.fromJson<int>(json['installedAt']),
      lastCheckAt: serializer.fromJson<int?>(json['lastCheckAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'activeVersion': serializer.toJson<String>(activeVersion),
      'schemaVersion': serializer.toJson<String>(schemaVersion),
      'source': serializer.toJson<String>(source),
      'sha256': serializer.toJson<String>(sha256),
      'installedAt': serializer.toJson<int>(installedAt),
      'lastCheckAt': serializer.toJson<int?>(lastCheckAt),
    };
  }

  DatasetStateRow copyWith({
    int? id,
    String? activeVersion,
    String? schemaVersion,
    String? source,
    String? sha256,
    int? installedAt,
    Value<int?> lastCheckAt = const Value.absent(),
  }) => DatasetStateRow(
    id: id ?? this.id,
    activeVersion: activeVersion ?? this.activeVersion,
    schemaVersion: schemaVersion ?? this.schemaVersion,
    source: source ?? this.source,
    sha256: sha256 ?? this.sha256,
    installedAt: installedAt ?? this.installedAt,
    lastCheckAt: lastCheckAt.present ? lastCheckAt.value : this.lastCheckAt,
  );
  DatasetStateRow copyWithCompanion(DatasetStatesCompanion data) {
    return DatasetStateRow(
      id: data.id.present ? data.id.value : this.id,
      activeVersion: data.activeVersion.present
          ? data.activeVersion.value
          : this.activeVersion,
      schemaVersion: data.schemaVersion.present
          ? data.schemaVersion.value
          : this.schemaVersion,
      source: data.source.present ? data.source.value : this.source,
      sha256: data.sha256.present ? data.sha256.value : this.sha256,
      installedAt: data.installedAt.present
          ? data.installedAt.value
          : this.installedAt,
      lastCheckAt: data.lastCheckAt.present
          ? data.lastCheckAt.value
          : this.lastCheckAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DatasetStateRow(')
          ..write('id: $id, ')
          ..write('activeVersion: $activeVersion, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('source: $source, ')
          ..write('sha256: $sha256, ')
          ..write('installedAt: $installedAt, ')
          ..write('lastCheckAt: $lastCheckAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    activeVersion,
    schemaVersion,
    source,
    sha256,
    installedAt,
    lastCheckAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DatasetStateRow &&
          other.id == this.id &&
          other.activeVersion == this.activeVersion &&
          other.schemaVersion == this.schemaVersion &&
          other.source == this.source &&
          other.sha256 == this.sha256 &&
          other.installedAt == this.installedAt &&
          other.lastCheckAt == this.lastCheckAt);
}

class DatasetStatesCompanion extends UpdateCompanion<DatasetStateRow> {
  final Value<int> id;
  final Value<String> activeVersion;
  final Value<String> schemaVersion;
  final Value<String> source;
  final Value<String> sha256;
  final Value<int> installedAt;
  final Value<int?> lastCheckAt;
  const DatasetStatesCompanion({
    this.id = const Value.absent(),
    this.activeVersion = const Value.absent(),
    this.schemaVersion = const Value.absent(),
    this.source = const Value.absent(),
    this.sha256 = const Value.absent(),
    this.installedAt = const Value.absent(),
    this.lastCheckAt = const Value.absent(),
  });
  DatasetStatesCompanion.insert({
    this.id = const Value.absent(),
    required String activeVersion,
    required String schemaVersion,
    required String source,
    required String sha256,
    required int installedAt,
    this.lastCheckAt = const Value.absent(),
  }) : activeVersion = Value(activeVersion),
       schemaVersion = Value(schemaVersion),
       source = Value(source),
       sha256 = Value(sha256),
       installedAt = Value(installedAt);
  static Insertable<DatasetStateRow> custom({
    Expression<int>? id,
    Expression<String>? activeVersion,
    Expression<String>? schemaVersion,
    Expression<String>? source,
    Expression<String>? sha256,
    Expression<int>? installedAt,
    Expression<int>? lastCheckAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (activeVersion != null) 'active_version': activeVersion,
      if (schemaVersion != null) 'schema_version': schemaVersion,
      if (source != null) 'source': source,
      if (sha256 != null) 'sha256': sha256,
      if (installedAt != null) 'installed_at': installedAt,
      if (lastCheckAt != null) 'last_check_at': lastCheckAt,
    });
  }

  DatasetStatesCompanion copyWith({
    Value<int>? id,
    Value<String>? activeVersion,
    Value<String>? schemaVersion,
    Value<String>? source,
    Value<String>? sha256,
    Value<int>? installedAt,
    Value<int?>? lastCheckAt,
  }) {
    return DatasetStatesCompanion(
      id: id ?? this.id,
      activeVersion: activeVersion ?? this.activeVersion,
      schemaVersion: schemaVersion ?? this.schemaVersion,
      source: source ?? this.source,
      sha256: sha256 ?? this.sha256,
      installedAt: installedAt ?? this.installedAt,
      lastCheckAt: lastCheckAt ?? this.lastCheckAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (activeVersion.present) {
      map['active_version'] = Variable<String>(activeVersion.value);
    }
    if (schemaVersion.present) {
      map['schema_version'] = Variable<String>(schemaVersion.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (sha256.present) {
      map['sha256'] = Variable<String>(sha256.value);
    }
    if (installedAt.present) {
      map['installed_at'] = Variable<int>(installedAt.value);
    }
    if (lastCheckAt.present) {
      map['last_check_at'] = Variable<int>(lastCheckAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DatasetStatesCompanion(')
          ..write('id: $id, ')
          ..write('activeVersion: $activeVersion, ')
          ..write('schemaVersion: $schemaVersion, ')
          ..write('source: $source, ')
          ..write('sha256: $sha256, ')
          ..write('installedAt: $installedAt, ')
          ..write('lastCheckAt: $lastCheckAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ExperiencesTable experiences = $ExperiencesTable(this);
  late final $CustomUnitsTable customUnits = $CustomUnitsTable(this);
  late final $IngestionsTable ingestions = $IngestionsTable(this);
  late final $SubstanceColorsTable substanceColors = $SubstanceColorsTable(
    this,
  );
  late final $CustomSubstancesTable customSubstances = $CustomSubstancesTable(
    this,
  );
  late final $ShulginRatingsTable shulginRatings = $ShulginRatingsTable(this);
  late final $TimedNotesTable timedNotes = $TimedNotesTable(this);
  late final $RemindersTable reminders = $RemindersTable(this);
  late final $SettingsTable settings = $SettingsTable(this);
  late final $DatasetStatesTable datasetStates = $DatasetStatesTable(this);
  late final Index experienceSortAt = Index(
    'experience_sort_at',
    'CREATE INDEX experience_sort_at ON experience (sort_at)',
  );
  late final Index ingestionStartAt = Index(
    'ingestion_start_at',
    'CREATE INDEX ingestion_start_at ON ingestion (start_at)',
  );
  late final Index ingestionSubstanceRefStartAt = Index(
    'ingestion_substance_ref_start_at',
    'CREATE INDEX ingestion_substance_ref_start_at ON ingestion (substance_ref, start_at)',
  );
  late final Index ingestionConsumerName = Index(
    'ingestion_consumer_name',
    'CREATE INDEX ingestion_consumer_name ON ingestion (consumer_name)',
  );
  late final Index ingestionExperienceId = Index(
    'ingestion_experience_id',
    'CREATE INDEX ingestion_experience_id ON ingestion (experience_id)',
  );
  late final Index shulginRatingExperienceId = Index(
    'shulgin_rating_experience_id',
    'CREATE INDEX shulgin_rating_experience_id ON shulgin_rating (experience_id)',
  );
  late final Index timedNoteExperienceId = Index(
    'timed_note_experience_id',
    'CREATE INDEX timed_note_experience_id ON timed_note (experience_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    experiences,
    customUnits,
    ingestions,
    substanceColors,
    customSubstances,
    shulginRatings,
    timedNotes,
    reminders,
    settings,
    datasetStates,
    experienceSortAt,
    ingestionStartAt,
    ingestionSubstanceRefStartAt,
    ingestionConsumerName,
    ingestionExperienceId,
    shulginRatingExperienceId,
    timedNoteExperienceId,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'experience',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('ingestion', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'experience',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('shulgin_rating', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'experience',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('timed_note', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$ExperiencesTableCreateCompanionBuilder =
    ExperiencesCompanion Function({
      required String id,
      Value<String> title,
      Value<String> locationText,
      Value<String> notes,
      Value<bool> isFavorite,
      required int createdAt,
      required int sortAt,
      Value<int> rowid,
    });
typedef $$ExperiencesTableUpdateCompanionBuilder =
    ExperiencesCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String> locationText,
      Value<String> notes,
      Value<bool> isFavorite,
      Value<int> createdAt,
      Value<int> sortAt,
      Value<int> rowid,
    });

final class $$ExperiencesTableReferences
    extends BaseReferences<_$AppDatabase, $ExperiencesTable, ExperienceRow> {
  $$ExperiencesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$IngestionsTable, List<IngestionRow>>
  _ingestionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.ingestions,
    aliasName: 'experience__id__ingestion__experience_id',
  );

  $$IngestionsTableProcessedTableManager get ingestionsRefs {
    final manager = $$IngestionsTableTableManager(
      $_db,
      $_db.ingestions,
    ).filter((f) => f.experienceId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_ingestionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ShulginRatingsTable, List<ShulginRatingRow>>
  _shulginRatingsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.shulginRatings,
    aliasName: 'experience__id__shulgin_rating__experience_id',
  );

  $$ShulginRatingsTableProcessedTableManager get shulginRatingsRefs {
    final manager = $$ShulginRatingsTableTableManager(
      $_db,
      $_db.shulginRatings,
    ).filter((f) => f.experienceId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_shulginRatingsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$TimedNotesTable, List<TimedNoteRow>>
  _timedNotesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.timedNotes,
    aliasName: 'experience__id__timed_note__experience_id',
  );

  $$TimedNotesTableProcessedTableManager get timedNotesRefs {
    final manager = $$TimedNotesTableTableManager(
      $_db,
      $_db.timedNotes,
    ).filter((f) => f.experienceId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_timedNotesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ExperiencesTableFilterComposer
    extends Composer<_$AppDatabase, $ExperiencesTable> {
  $$ExperiencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locationText => $composableBuilder(
    column: $table.locationText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortAt => $composableBuilder(
    column: $table.sortAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> ingestionsRefs(
    Expression<bool> Function($$IngestionsTableFilterComposer f) f,
  ) {
    final $$IngestionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.ingestions,
      getReferencedColumn: (t) => t.experienceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$IngestionsTableFilterComposer(
            $db: $db,
            $table: $db.ingestions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> shulginRatingsRefs(
    Expression<bool> Function($$ShulginRatingsTableFilterComposer f) f,
  ) {
    final $$ShulginRatingsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.shulginRatings,
      getReferencedColumn: (t) => t.experienceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShulginRatingsTableFilterComposer(
            $db: $db,
            $table: $db.shulginRatings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> timedNotesRefs(
    Expression<bool> Function($$TimedNotesTableFilterComposer f) f,
  ) {
    final $$TimedNotesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.timedNotes,
      getReferencedColumn: (t) => t.experienceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TimedNotesTableFilterComposer(
            $db: $db,
            $table: $db.timedNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExperiencesTableOrderingComposer
    extends Composer<_$AppDatabase, $ExperiencesTable> {
  $$ExperiencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locationText => $composableBuilder(
    column: $table.locationText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortAt => $composableBuilder(
    column: $table.sortAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ExperiencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExperiencesTable> {
  $$ExperiencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get locationText => $composableBuilder(
    column: $table.locationText,
    builder: (column) => column,
  );

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<bool> get isFavorite => $composableBuilder(
    column: $table.isFavorite,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get sortAt =>
      $composableBuilder(column: $table.sortAt, builder: (column) => column);

  Expression<T> ingestionsRefs<T extends Object>(
    Expression<T> Function($$IngestionsTableAnnotationComposer a) f,
  ) {
    final $$IngestionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.ingestions,
      getReferencedColumn: (t) => t.experienceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$IngestionsTableAnnotationComposer(
            $db: $db,
            $table: $db.ingestions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> shulginRatingsRefs<T extends Object>(
    Expression<T> Function($$ShulginRatingsTableAnnotationComposer a) f,
  ) {
    final $$ShulginRatingsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.shulginRatings,
      getReferencedColumn: (t) => t.experienceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShulginRatingsTableAnnotationComposer(
            $db: $db,
            $table: $db.shulginRatings,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> timedNotesRefs<T extends Object>(
    Expression<T> Function($$TimedNotesTableAnnotationComposer a) f,
  ) {
    final $$TimedNotesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.timedNotes,
      getReferencedColumn: (t) => t.experienceId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$TimedNotesTableAnnotationComposer(
            $db: $db,
            $table: $db.timedNotes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExperiencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExperiencesTable,
          ExperienceRow,
          $$ExperiencesTableFilterComposer,
          $$ExperiencesTableOrderingComposer,
          $$ExperiencesTableAnnotationComposer,
          $$ExperiencesTableCreateCompanionBuilder,
          $$ExperiencesTableUpdateCompanionBuilder,
          (ExperienceRow, $$ExperiencesTableReferences),
          ExperienceRow,
          PrefetchHooks Function({
            bool ingestionsRefs,
            bool shulginRatingsRefs,
            bool timedNotesRefs,
          })
        > {
  $$ExperiencesTableTableManager(_$AppDatabase db, $ExperiencesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExperiencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExperiencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ExperiencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> locationText = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> sortAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExperiencesCompanion(
                id: id,
                title: title,
                locationText: locationText,
                notes: notes,
                isFavorite: isFavorite,
                createdAt: createdAt,
                sortAt: sortAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> title = const Value.absent(),
                Value<String> locationText = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<bool> isFavorite = const Value.absent(),
                required int createdAt,
                required int sortAt,
                Value<int> rowid = const Value.absent(),
              }) => ExperiencesCompanion.insert(
                id: id,
                title: title,
                locationText: locationText,
                notes: notes,
                isFavorite: isFavorite,
                createdAt: createdAt,
                sortAt: sortAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ExperiencesTable, ExperienceRow>(table),
                  $$ExperiencesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                ingestionsRefs = false,
                shulginRatingsRefs = false,
                timedNotesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (ingestionsRefs) db.ingestions,
                    if (shulginRatingsRefs) db.shulginRatings,
                    if (timedNotesRefs) db.timedNotes,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (ingestionsRefs)
                        await $_getPrefetchedDataByColumns<
                          ExperienceRow,
                          $ExperiencesTable,
                          IngestionRow,
                          $IngestionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExperiencesTableReferences
                              ._ingestionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExperiencesTableReferences(
                                db,
                                table,
                                p0,
                              ).ingestionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'experience_id',
                          typedResults: items,
                        ),
                      if (shulginRatingsRefs)
                        await $_getPrefetchedDataByColumns<
                          ExperienceRow,
                          $ExperiencesTable,
                          ShulginRatingRow,
                          $ShulginRatingsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExperiencesTableReferences
                              ._shulginRatingsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExperiencesTableReferences(
                                db,
                                table,
                                p0,
                              ).shulginRatingsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'experience_id',
                          typedResults: items,
                        ),
                      if (timedNotesRefs)
                        await $_getPrefetchedDataByColumns<
                          ExperienceRow,
                          $ExperiencesTable,
                          TimedNoteRow,
                          $TimedNotesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExperiencesTableReferences
                              ._timedNotesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExperiencesTableReferences(
                                db,
                                table,
                                p0,
                              ).timedNotesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'experience_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ExperiencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExperiencesTable,
      ExperienceRow,
      $$ExperiencesTableFilterComposer,
      $$ExperiencesTableOrderingComposer,
      $$ExperiencesTableAnnotationComposer,
      $$ExperiencesTableCreateCompanionBuilder,
      $$ExperiencesTableUpdateCompanionBuilder,
      (ExperienceRow, $$ExperiencesTableReferences),
      ExperienceRow,
      PrefetchHooks Function({
        bool ingestionsRefs,
        bool shulginRatingsRefs,
        bool timedNotesRefs,
      })
    >;
typedef $$CustomUnitsTableCreateCompanionBuilder =
    CustomUnitsCompanion Function({
      required String id,
      required String substanceRef,
      required String name,
      required String unit,
      Value<double?> dosePerUnit,
      Value<bool> isEstimate,
      Value<bool> archived,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$CustomUnitsTableUpdateCompanionBuilder =
    CustomUnitsCompanion Function({
      Value<String> id,
      Value<String> substanceRef,
      Value<String> name,
      Value<String> unit,
      Value<double?> dosePerUnit,
      Value<bool> isEstimate,
      Value<bool> archived,
      Value<int> createdAt,
      Value<int> rowid,
    });

final class $$CustomUnitsTableReferences
    extends BaseReferences<_$AppDatabase, $CustomUnitsTable, CustomUnitRow> {
  $$CustomUnitsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$IngestionsTable, List<IngestionRow>>
  _ingestionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.ingestions,
    aliasName: 'custom_unit__id__ingestion__custom_unit_id',
  );

  $$IngestionsTableProcessedTableManager get ingestionsRefs {
    final manager = $$IngestionsTableTableManager(
      $_db,
      $_db.ingestions,
    ).filter((f) => f.customUnitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_ingestionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CustomUnitsTableFilterComposer
    extends Composer<_$AppDatabase, $CustomUnitsTable> {
  $$CustomUnitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get unit => $composableBuilder(
    column: $table.unit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get dosePerUnit => $composableBuilder(
    column: $table.dosePerUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isEstimate => $composableBuilder(
    column: $table.isEstimate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> ingestionsRefs(
    Expression<bool> Function($$IngestionsTableFilterComposer f) f,
  ) {
    final $$IngestionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.ingestions,
      getReferencedColumn: (t) => t.customUnitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$IngestionsTableFilterComposer(
            $db: $db,
            $table: $db.ingestions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CustomUnitsTableOrderingComposer
    extends Composer<_$AppDatabase, $CustomUnitsTable> {
  $$CustomUnitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get unit => $composableBuilder(
    column: $table.unit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get dosePerUnit => $composableBuilder(
    column: $table.dosePerUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isEstimate => $composableBuilder(
    column: $table.isEstimate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get archived => $composableBuilder(
    column: $table.archived,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CustomUnitsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CustomUnitsTable> {
  $$CustomUnitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => column,
  );

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get unit =>
      $composableBuilder(column: $table.unit, builder: (column) => column);

  GeneratedColumn<double> get dosePerUnit => $composableBuilder(
    column: $table.dosePerUnit,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isEstimate => $composableBuilder(
    column: $table.isEstimate,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get archived =>
      $composableBuilder(column: $table.archived, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> ingestionsRefs<T extends Object>(
    Expression<T> Function($$IngestionsTableAnnotationComposer a) f,
  ) {
    final $$IngestionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.ingestions,
      getReferencedColumn: (t) => t.customUnitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$IngestionsTableAnnotationComposer(
            $db: $db,
            $table: $db.ingestions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CustomUnitsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CustomUnitsTable,
          CustomUnitRow,
          $$CustomUnitsTableFilterComposer,
          $$CustomUnitsTableOrderingComposer,
          $$CustomUnitsTableAnnotationComposer,
          $$CustomUnitsTableCreateCompanionBuilder,
          $$CustomUnitsTableUpdateCompanionBuilder,
          (CustomUnitRow, $$CustomUnitsTableReferences),
          CustomUnitRow,
          PrefetchHooks Function({bool ingestionsRefs})
        > {
  $$CustomUnitsTableTableManager(_$AppDatabase db, $CustomUnitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CustomUnitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CustomUnitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CustomUnitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> substanceRef = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> unit = const Value.absent(),
                Value<double?> dosePerUnit = const Value.absent(),
                Value<bool> isEstimate = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CustomUnitsCompanion(
                id: id,
                substanceRef: substanceRef,
                name: name,
                unit: unit,
                dosePerUnit: dosePerUnit,
                isEstimate: isEstimate,
                archived: archived,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String substanceRef,
                required String name,
                required String unit,
                Value<double?> dosePerUnit = const Value.absent(),
                Value<bool> isEstimate = const Value.absent(),
                Value<bool> archived = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => CustomUnitsCompanion.insert(
                id: id,
                substanceRef: substanceRef,
                name: name,
                unit: unit,
                dosePerUnit: dosePerUnit,
                isEstimate: isEstimate,
                archived: archived,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CustomUnitsTable, CustomUnitRow>(table),
                  $$CustomUnitsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({ingestionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (ingestionsRefs) db.ingestions],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (ingestionsRefs)
                    await $_getPrefetchedDataByColumns<
                      CustomUnitRow,
                      $CustomUnitsTable,
                      IngestionRow,
                      $IngestionsTable
                    >(
                      currentTable: table,
                      referencedTable: $$CustomUnitsTableReferences
                          ._ingestionsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$CustomUnitsTableReferences(
                            db,
                            table,
                            p0,
                          ).ingestionsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'custom_unit_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$CustomUnitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CustomUnitsTable,
      CustomUnitRow,
      $$CustomUnitsTableFilterComposer,
      $$CustomUnitsTableOrderingComposer,
      $$CustomUnitsTableAnnotationComposer,
      $$CustomUnitsTableCreateCompanionBuilder,
      $$CustomUnitsTableUpdateCompanionBuilder,
      (CustomUnitRow, $$CustomUnitsTableReferences),
      CustomUnitRow,
      PrefetchHooks Function({bool ingestionsRefs})
    >;
typedef $$IngestionsTableCreateCompanionBuilder = IngestionsCompanion Function({
  required String id,
  required String experienceId,
  required String substanceRef,
  required String route,
  Value<double?> dose,
  required String units,
  Value<bool> isEstimate,
  Value<double?> estimateDeviation,
  required int startAt,
  Value<int?> endAt,
  required String tz,
  Value<String?> stomach,
  Value<String?> consumerName,
  Value<String> notes,
  Value<bool> isPlanned,
  Value<String?> customUnitId,
  Value<int> rowid,
});
typedef $$IngestionsTableUpdateCompanionBuilder = IngestionsCompanion Function({
  Value<String> id,
  Value<String> experienceId,
  Value<String> substanceRef,
  Value<String> route,
  Value<double?> dose,
  Value<String> units,
  Value<bool> isEstimate,
  Value<double?> estimateDeviation,
  Value<int> startAt,
  Value<int?> endAt,
  Value<String> tz,
  Value<String?> stomach,
  Value<String?> consumerName,
  Value<String> notes,
  Value<bool> isPlanned,
  Value<String?> customUnitId,
  Value<int> rowid,
});

final class $$IngestionsTableReferences
    extends BaseReferences<_$AppDatabase, $IngestionsTable, IngestionRow> {
  $$IngestionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExperiencesTable _experienceIdTable(_$AppDatabase db) =>
      db.experiences.createAlias('ingestion__experience_id__experience__id');

  $$ExperiencesTableProcessedTableManager get experienceId {
    final $_column = $_itemColumn<String>('experience_id')!;

    final manager = $$ExperiencesTableTableManager(
      $_db,
      $_db.experiences,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_experienceIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CustomUnitsTable _customUnitIdTable(_$AppDatabase db) =>
      db.customUnits.createAlias('ingestion__custom_unit_id__custom_unit__id');

  $$CustomUnitsTableProcessedTableManager? get customUnitId {
    final $_column = $_itemColumn<String>('custom_unit_id');
    if ($_column == null) return null;
    final manager = $$CustomUnitsTableTableManager(
      $_db,
      $_db.customUnits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_customUnitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$IngestionsTableFilterComposer
    extends Composer<_$AppDatabase, $IngestionsTable> {
  $$IngestionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get route => $composableBuilder(
    column: $table.route,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get dose => $composableBuilder(
    column: $table.dose,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get units => $composableBuilder(
    column: $table.units,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isEstimate => $composableBuilder(
    column: $table.isEstimate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get estimateDeviation => $composableBuilder(
    column: $table.estimateDeviation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startAt => $composableBuilder(
    column: $table.startAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endAt => $composableBuilder(
    column: $table.endAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tz => $composableBuilder(
    column: $table.tz,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stomach => $composableBuilder(
    column: $table.stomach,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get consumerName => $composableBuilder(
    column: $table.consumerName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPlanned => $composableBuilder(
    column: $table.isPlanned,
    builder: (column) => ColumnFilters(column),
  );

  $$ExperiencesTableFilterComposer get experienceId {
    final $$ExperiencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableFilterComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomUnitsTableFilterComposer get customUnitId {
    final $$CustomUnitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customUnitId,
      referencedTable: $db.customUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomUnitsTableFilterComposer(
            $db: $db,
            $table: $db.customUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$IngestionsTableOrderingComposer
    extends Composer<_$AppDatabase, $IngestionsTable> {
  $$IngestionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get route => $composableBuilder(
    column: $table.route,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get dose => $composableBuilder(
    column: $table.dose,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get units => $composableBuilder(
    column: $table.units,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isEstimate => $composableBuilder(
    column: $table.isEstimate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get estimateDeviation => $composableBuilder(
    column: $table.estimateDeviation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startAt => $composableBuilder(
    column: $table.startAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endAt => $composableBuilder(
    column: $table.endAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tz => $composableBuilder(
    column: $table.tz,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stomach => $composableBuilder(
    column: $table.stomach,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get consumerName => $composableBuilder(
    column: $table.consumerName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPlanned => $composableBuilder(
    column: $table.isPlanned,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExperiencesTableOrderingComposer get experienceId {
    final $$ExperiencesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableOrderingComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomUnitsTableOrderingComposer get customUnitId {
    final $$CustomUnitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customUnitId,
      referencedTable: $db.customUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomUnitsTableOrderingComposer(
            $db: $db,
            $table: $db.customUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$IngestionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $IngestionsTable> {
  $$IngestionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => column,
  );

  GeneratedColumn<String> get route =>
      $composableBuilder(column: $table.route, builder: (column) => column);

  GeneratedColumn<double> get dose =>
      $composableBuilder(column: $table.dose, builder: (column) => column);

  GeneratedColumn<String> get units =>
      $composableBuilder(column: $table.units, builder: (column) => column);

  GeneratedColumn<bool> get isEstimate => $composableBuilder(
    column: $table.isEstimate,
    builder: (column) => column,
  );

  GeneratedColumn<double> get estimateDeviation => $composableBuilder(
    column: $table.estimateDeviation,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startAt =>
      $composableBuilder(column: $table.startAt, builder: (column) => column);

  GeneratedColumn<int> get endAt =>
      $composableBuilder(column: $table.endAt, builder: (column) => column);

  GeneratedColumn<String> get tz =>
      $composableBuilder(column: $table.tz, builder: (column) => column);

  GeneratedColumn<String> get stomach =>
      $composableBuilder(column: $table.stomach, builder: (column) => column);

  GeneratedColumn<String> get consumerName => $composableBuilder(
    column: $table.consumerName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<bool> get isPlanned =>
      $composableBuilder(column: $table.isPlanned, builder: (column) => column);

  $$ExperiencesTableAnnotationComposer get experienceId {
    final $$ExperiencesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableAnnotationComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CustomUnitsTableAnnotationComposer get customUnitId {
    final $$CustomUnitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.customUnitId,
      referencedTable: $db.customUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CustomUnitsTableAnnotationComposer(
            $db: $db,
            $table: $db.customUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$IngestionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $IngestionsTable,
          IngestionRow,
          $$IngestionsTableFilterComposer,
          $$IngestionsTableOrderingComposer,
          $$IngestionsTableAnnotationComposer,
          $$IngestionsTableCreateCompanionBuilder,
          $$IngestionsTableUpdateCompanionBuilder,
          (IngestionRow, $$IngestionsTableReferences),
          IngestionRow,
          PrefetchHooks Function({bool experienceId, bool customUnitId})
        > {
  $$IngestionsTableTableManager(_$AppDatabase db, $IngestionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$IngestionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$IngestionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$IngestionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> experienceId = const Value.absent(),
                Value<String> substanceRef = const Value.absent(),
                Value<String> route = const Value.absent(),
                Value<double?> dose = const Value.absent(),
                Value<String> units = const Value.absent(),
                Value<bool> isEstimate = const Value.absent(),
                Value<double?> estimateDeviation = const Value.absent(),
                Value<int> startAt = const Value.absent(),
                Value<int?> endAt = const Value.absent(),
                Value<String> tz = const Value.absent(),
                Value<String?> stomach = const Value.absent(),
                Value<String?> consumerName = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<bool> isPlanned = const Value.absent(),
                Value<String?> customUnitId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => IngestionsCompanion(
                id: id,
                experienceId: experienceId,
                substanceRef: substanceRef,
                route: route,
                dose: dose,
                units: units,
                isEstimate: isEstimate,
                estimateDeviation: estimateDeviation,
                startAt: startAt,
                endAt: endAt,
                tz: tz,
                stomach: stomach,
                consumerName: consumerName,
                notes: notes,
                isPlanned: isPlanned,
                customUnitId: customUnitId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String experienceId,
                required String substanceRef,
                required String route,
                Value<double?> dose = const Value.absent(),
                required String units,
                Value<bool> isEstimate = const Value.absent(),
                Value<double?> estimateDeviation = const Value.absent(),
                required int startAt,
                Value<int?> endAt = const Value.absent(),
                required String tz,
                Value<String?> stomach = const Value.absent(),
                Value<String?> consumerName = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<bool> isPlanned = const Value.absent(),
                Value<String?> customUnitId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => IngestionsCompanion.insert(
                id: id,
                experienceId: experienceId,
                substanceRef: substanceRef,
                route: route,
                dose: dose,
                units: units,
                isEstimate: isEstimate,
                estimateDeviation: estimateDeviation,
                startAt: startAt,
                endAt: endAt,
                tz: tz,
                stomach: stomach,
                consumerName: consumerName,
                notes: notes,
                isPlanned: isPlanned,
                customUnitId: customUnitId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$IngestionsTable, IngestionRow>(table),
                  $$IngestionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({experienceId = false, customUnitId = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (experienceId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.experienceId,
                            referencedTable: $$IngestionsTableReferences
                                ._experienceIdTable(db),
                            referencedColumn: $$IngestionsTableReferences
                                ._experienceIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (customUnitId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.customUnitId,
                            referencedTable: $$IngestionsTableReferences
                                ._customUnitIdTable(db),
                            referencedColumn: $$IngestionsTableReferences
                                ._customUnitIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [];
                  },
                );
              },
        ),
      );
}

typedef $$IngestionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $IngestionsTable,
      IngestionRow,
      $$IngestionsTableFilterComposer,
      $$IngestionsTableOrderingComposer,
      $$IngestionsTableAnnotationComposer,
      $$IngestionsTableCreateCompanionBuilder,
      $$IngestionsTableUpdateCompanionBuilder,
      (IngestionRow, $$IngestionsTableReferences),
      IngestionRow,
      PrefetchHooks Function({bool experienceId, bool customUnitId})
    >;
typedef $$SubstanceColorsTableCreateCompanionBuilder =
    SubstanceColorsCompanion Function({
      required String substanceRef,
      required int colorArgb,
      Value<int> rowid,
    });
typedef $$SubstanceColorsTableUpdateCompanionBuilder =
    SubstanceColorsCompanion Function({
      Value<String> substanceRef,
      Value<int> colorArgb,
      Value<int> rowid,
    });

class $$SubstanceColorsTableFilterComposer
    extends Composer<_$AppDatabase, $SubstanceColorsTable> {
  $$SubstanceColorsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SubstanceColorsTableOrderingComposer
    extends Composer<_$AppDatabase, $SubstanceColorsTable> {
  $$SubstanceColorsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SubstanceColorsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SubstanceColorsTable> {
  $$SubstanceColorsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get substanceRef => $composableBuilder(
    column: $table.substanceRef,
    builder: (column) => column,
  );

  GeneratedColumn<int> get colorArgb =>
      $composableBuilder(column: $table.colorArgb, builder: (column) => column);
}

class $$SubstanceColorsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SubstanceColorsTable,
          SubstanceColorRow,
          $$SubstanceColorsTableFilterComposer,
          $$SubstanceColorsTableOrderingComposer,
          $$SubstanceColorsTableAnnotationComposer,
          $$SubstanceColorsTableCreateCompanionBuilder,
          $$SubstanceColorsTableUpdateCompanionBuilder,
          (
            SubstanceColorRow,
            BaseReferences<
              _$AppDatabase,
              $SubstanceColorsTable,
              SubstanceColorRow
            >,
          ),
          SubstanceColorRow,
          PrefetchHooks Function()
        > {
  $$SubstanceColorsTableTableManager(
    _$AppDatabase db,
    $SubstanceColorsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SubstanceColorsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SubstanceColorsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SubstanceColorsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> substanceRef = const Value.absent(),
                Value<int> colorArgb = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SubstanceColorsCompanion(
                substanceRef: substanceRef,
                colorArgb: colorArgb,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String substanceRef,
                required int colorArgb,
                Value<int> rowid = const Value.absent(),
              }) => SubstanceColorsCompanion.insert(
                substanceRef: substanceRef,
                colorArgb: colorArgb,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SubstanceColorsTable, SubstanceColorRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SubstanceColorsTable,
                    SubstanceColorRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SubstanceColorsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SubstanceColorsTable,
      SubstanceColorRow,
      $$SubstanceColorsTableFilterComposer,
      $$SubstanceColorsTableOrderingComposer,
      $$SubstanceColorsTableAnnotationComposer,
      $$SubstanceColorsTableCreateCompanionBuilder,
      $$SubstanceColorsTableUpdateCompanionBuilder,
      (
        SubstanceColorRow,
        BaseReferences<_$AppDatabase, $SubstanceColorsTable, SubstanceColorRow>,
      ),
      SubstanceColorRow,
      PrefetchHooks Function()
    >;
typedef $$CustomSubstancesTableCreateCompanionBuilder =
    CustomSubstancesCompanion Function({
      required String id,
      required String name,
      required String units,
      Value<String> description,
      Value<int> rowid,
    });
typedef $$CustomSubstancesTableUpdateCompanionBuilder =
    CustomSubstancesCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> units,
      Value<String> description,
      Value<int> rowid,
    });

class $$CustomSubstancesTableFilterComposer
    extends Composer<_$AppDatabase, $CustomSubstancesTable> {
  $$CustomSubstancesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get units => $composableBuilder(
    column: $table.units,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CustomSubstancesTableOrderingComposer
    extends Composer<_$AppDatabase, $CustomSubstancesTable> {
  $$CustomSubstancesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get units => $composableBuilder(
    column: $table.units,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CustomSubstancesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CustomSubstancesTable> {
  $$CustomSubstancesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get units =>
      $composableBuilder(column: $table.units, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );
}

class $$CustomSubstancesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CustomSubstancesTable,
          CustomSubstanceRow,
          $$CustomSubstancesTableFilterComposer,
          $$CustomSubstancesTableOrderingComposer,
          $$CustomSubstancesTableAnnotationComposer,
          $$CustomSubstancesTableCreateCompanionBuilder,
          $$CustomSubstancesTableUpdateCompanionBuilder,
          (
            CustomSubstanceRow,
            BaseReferences<
              _$AppDatabase,
              $CustomSubstancesTable,
              CustomSubstanceRow
            >,
          ),
          CustomSubstanceRow,
          PrefetchHooks Function()
        > {
  $$CustomSubstancesTableTableManager(
    _$AppDatabase db,
    $CustomSubstancesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CustomSubstancesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CustomSubstancesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CustomSubstancesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> units = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CustomSubstancesCompanion(
                id: id,
                name: name,
                units: units,
                description: description,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String units,
                Value<String> description = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CustomSubstancesCompanion.insert(
                id: id,
                name: name,
                units: units,
                description: description,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CustomSubstancesTable, CustomSubstanceRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $CustomSubstancesTable,
                    CustomSubstanceRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CustomSubstancesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CustomSubstancesTable,
      CustomSubstanceRow,
      $$CustomSubstancesTableFilterComposer,
      $$CustomSubstancesTableOrderingComposer,
      $$CustomSubstancesTableAnnotationComposer,
      $$CustomSubstancesTableCreateCompanionBuilder,
      $$CustomSubstancesTableUpdateCompanionBuilder,
      (
        CustomSubstanceRow,
        BaseReferences<
          _$AppDatabase,
          $CustomSubstancesTable,
          CustomSubstanceRow
        >,
      ),
      CustomSubstanceRow,
      PrefetchHooks Function()
    >;
typedef $$ShulginRatingsTableCreateCompanionBuilder =
    ShulginRatingsCompanion Function({
      required String id,
      required String experienceId,
      required int at,
      required String option,
      Value<int> rowid,
    });
typedef $$ShulginRatingsTableUpdateCompanionBuilder =
    ShulginRatingsCompanion Function({
      Value<String> id,
      Value<String> experienceId,
      Value<int> at,
      Value<String> option,
      Value<int> rowid,
    });

final class $$ShulginRatingsTableReferences
    extends
        BaseReferences<_$AppDatabase, $ShulginRatingsTable, ShulginRatingRow> {
  $$ShulginRatingsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ExperiencesTable _experienceIdTable(_$AppDatabase db) => db
      .experiences
      .createAlias('shulgin_rating__experience_id__experience__id');

  $$ExperiencesTableProcessedTableManager get experienceId {
    final $_column = $_itemColumn<String>('experience_id')!;

    final manager = $$ExperiencesTableTableManager(
      $_db,
      $_db.experiences,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_experienceIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ShulginRatingsTableFilterComposer
    extends Composer<_$AppDatabase, $ShulginRatingsTable> {
  $$ShulginRatingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get option => $composableBuilder(
    column: $table.option,
    builder: (column) => ColumnFilters(column),
  );

  $$ExperiencesTableFilterComposer get experienceId {
    final $$ExperiencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableFilterComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShulginRatingsTableOrderingComposer
    extends Composer<_$AppDatabase, $ShulginRatingsTable> {
  $$ShulginRatingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get option => $composableBuilder(
    column: $table.option,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExperiencesTableOrderingComposer get experienceId {
    final $$ExperiencesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableOrderingComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShulginRatingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShulginRatingsTable> {
  $$ShulginRatingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get option =>
      $composableBuilder(column: $table.option, builder: (column) => column);

  $$ExperiencesTableAnnotationComposer get experienceId {
    final $$ExperiencesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableAnnotationComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShulginRatingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShulginRatingsTable,
          ShulginRatingRow,
          $$ShulginRatingsTableFilterComposer,
          $$ShulginRatingsTableOrderingComposer,
          $$ShulginRatingsTableAnnotationComposer,
          $$ShulginRatingsTableCreateCompanionBuilder,
          $$ShulginRatingsTableUpdateCompanionBuilder,
          (ShulginRatingRow, $$ShulginRatingsTableReferences),
          ShulginRatingRow,
          PrefetchHooks Function({bool experienceId})
        > {
  $$ShulginRatingsTableTableManager(
    _$AppDatabase db,
    $ShulginRatingsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShulginRatingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShulginRatingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShulginRatingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> experienceId = const Value.absent(),
                Value<int> at = const Value.absent(),
                Value<String> option = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ShulginRatingsCompanion(
                id: id,
                experienceId: experienceId,
                at: at,
                option: option,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String experienceId,
                required int at,
                required String option,
                Value<int> rowid = const Value.absent(),
              }) => ShulginRatingsCompanion.insert(
                id: id,
                experienceId: experienceId,
                at: at,
                option: option,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShulginRatingsTable, ShulginRatingRow>(table),
                  $$ShulginRatingsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({experienceId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (experienceId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.experienceId,
                        referencedTable: $$ShulginRatingsTableReferences
                            ._experienceIdTable(db),
                        referencedColumn: $$ShulginRatingsTableReferences
                            ._experienceIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ShulginRatingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShulginRatingsTable,
      ShulginRatingRow,
      $$ShulginRatingsTableFilterComposer,
      $$ShulginRatingsTableOrderingComposer,
      $$ShulginRatingsTableAnnotationComposer,
      $$ShulginRatingsTableCreateCompanionBuilder,
      $$ShulginRatingsTableUpdateCompanionBuilder,
      (ShulginRatingRow, $$ShulginRatingsTableReferences),
      ShulginRatingRow,
      PrefetchHooks Function({bool experienceId})
    >;
typedef $$TimedNotesTableCreateCompanionBuilder = TimedNotesCompanion Function({
  required String id,
  required String experienceId,
  required int at,
  required String noteText,
  required int colorArgb,
  Value<bool> showInTimeline,
  Value<int> rowid,
});
typedef $$TimedNotesTableUpdateCompanionBuilder = TimedNotesCompanion Function({
  Value<String> id,
  Value<String> experienceId,
  Value<int> at,
  Value<String> noteText,
  Value<int> colorArgb,
  Value<bool> showInTimeline,
  Value<int> rowid,
});

final class $$TimedNotesTableReferences
    extends BaseReferences<_$AppDatabase, $TimedNotesTable, TimedNoteRow> {
  $$TimedNotesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExperiencesTable _experienceIdTable(_$AppDatabase db) =>
      db.experiences.createAlias('timed_note__experience_id__experience__id');

  $$ExperiencesTableProcessedTableManager get experienceId {
    final $_column = $_itemColumn<String>('experience_id')!;

    final manager = $$ExperiencesTableTableManager(
      $_db,
      $_db.experiences,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_experienceIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$TimedNotesTableFilterComposer
    extends Composer<_$AppDatabase, $TimedNotesTable> {
  $$TimedNotesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get noteText => $composableBuilder(
    column: $table.noteText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showInTimeline => $composableBuilder(
    column: $table.showInTimeline,
    builder: (column) => ColumnFilters(column),
  );

  $$ExperiencesTableFilterComposer get experienceId {
    final $$ExperiencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableFilterComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TimedNotesTableOrderingComposer
    extends Composer<_$AppDatabase, $TimedNotesTable> {
  $$TimedNotesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get at => $composableBuilder(
    column: $table.at,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get noteText => $composableBuilder(
    column: $table.noteText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get colorArgb => $composableBuilder(
    column: $table.colorArgb,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showInTimeline => $composableBuilder(
    column: $table.showInTimeline,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExperiencesTableOrderingComposer get experienceId {
    final $$ExperiencesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableOrderingComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TimedNotesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TimedNotesTable> {
  $$TimedNotesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get at =>
      $composableBuilder(column: $table.at, builder: (column) => column);

  GeneratedColumn<String> get noteText =>
      $composableBuilder(column: $table.noteText, builder: (column) => column);

  GeneratedColumn<int> get colorArgb =>
      $composableBuilder(column: $table.colorArgb, builder: (column) => column);

  GeneratedColumn<bool> get showInTimeline => $composableBuilder(
    column: $table.showInTimeline,
    builder: (column) => column,
  );

  $$ExperiencesTableAnnotationComposer get experienceId {
    final $$ExperiencesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.experienceId,
      referencedTable: $db.experiences,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExperiencesTableAnnotationComposer(
            $db: $db,
            $table: $db.experiences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$TimedNotesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TimedNotesTable,
          TimedNoteRow,
          $$TimedNotesTableFilterComposer,
          $$TimedNotesTableOrderingComposer,
          $$TimedNotesTableAnnotationComposer,
          $$TimedNotesTableCreateCompanionBuilder,
          $$TimedNotesTableUpdateCompanionBuilder,
          (TimedNoteRow, $$TimedNotesTableReferences),
          TimedNoteRow,
          PrefetchHooks Function({bool experienceId})
        > {
  $$TimedNotesTableTableManager(_$AppDatabase db, $TimedNotesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TimedNotesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TimedNotesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TimedNotesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> experienceId = const Value.absent(),
                Value<int> at = const Value.absent(),
                Value<String> noteText = const Value.absent(),
                Value<int> colorArgb = const Value.absent(),
                Value<bool> showInTimeline = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TimedNotesCompanion(
                id: id,
                experienceId: experienceId,
                at: at,
                noteText: noteText,
                colorArgb: colorArgb,
                showInTimeline: showInTimeline,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String experienceId,
                required int at,
                required String noteText,
                required int colorArgb,
                Value<bool> showInTimeline = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => TimedNotesCompanion.insert(
                id: id,
                experienceId: experienceId,
                at: at,
                noteText: noteText,
                colorArgb: colorArgb,
                showInTimeline: showInTimeline,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TimedNotesTable, TimedNoteRow>(table),
                  $$TimedNotesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({experienceId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (experienceId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.experienceId,
                        referencedTable: $$TimedNotesTableReferences
                            ._experienceIdTable(db),
                        referencedColumn: $$TimedNotesTableReferences
                            ._experienceIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$TimedNotesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TimedNotesTable,
      TimedNoteRow,
      $$TimedNotesTableFilterComposer,
      $$TimedNotesTableOrderingComposer,
      $$TimedNotesTableAnnotationComposer,
      $$TimedNotesTableCreateCompanionBuilder,
      $$TimedNotesTableUpdateCompanionBuilder,
      (TimedNoteRow, $$TimedNotesTableReferences),
      TimedNoteRow,
      PrefetchHooks Function({bool experienceId})
    >;
typedef $$RemindersTableCreateCompanionBuilder = RemindersCompanion Function({
  required String id,
  required String kind,
  Value<bool> enabled,
  required String schedule,
  required String params,
  Value<int> rowid,
});
typedef $$RemindersTableUpdateCompanionBuilder = RemindersCompanion Function({
  Value<String> id,
  Value<String> kind,
  Value<bool> enabled,
  Value<String> schedule,
  Value<String> params,
  Value<int> rowid,
});

class $$RemindersTableFilterComposer
    extends Composer<_$AppDatabase, $RemindersTable> {
  $$RemindersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get schedule => $composableBuilder(
    column: $table.schedule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get params => $composableBuilder(
    column: $table.params,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RemindersTableOrderingComposer
    extends Composer<_$AppDatabase, $RemindersTable> {
  $$RemindersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get schedule => $composableBuilder(
    column: $table.schedule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get params => $composableBuilder(
    column: $table.params,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RemindersTableAnnotationComposer
    extends Composer<_$AppDatabase, $RemindersTable> {
  $$RemindersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<String> get schedule =>
      $composableBuilder(column: $table.schedule, builder: (column) => column);

  GeneratedColumn<String> get params =>
      $composableBuilder(column: $table.params, builder: (column) => column);
}

class $$RemindersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RemindersTable,
          ReminderRow,
          $$RemindersTableFilterComposer,
          $$RemindersTableOrderingComposer,
          $$RemindersTableAnnotationComposer,
          $$RemindersTableCreateCompanionBuilder,
          $$RemindersTableUpdateCompanionBuilder,
          (
            ReminderRow,
            BaseReferences<_$AppDatabase, $RemindersTable, ReminderRow>,
          ),
          ReminderRow,
          PrefetchHooks Function()
        > {
  $$RemindersTableTableManager(_$AppDatabase db, $RemindersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RemindersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RemindersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RemindersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<String> schedule = const Value.absent(),
                Value<String> params = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RemindersCompanion(
                id: id,
                kind: kind,
                enabled: enabled,
                schedule: schedule,
                params: params,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String kind,
                Value<bool> enabled = const Value.absent(),
                required String schedule,
                required String params,
                Value<int> rowid = const Value.absent(),
              }) => RemindersCompanion.insert(
                id: id,
                kind: kind,
                enabled: enabled,
                schedule: schedule,
                params: params,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RemindersTable, ReminderRow>(table),
                  BaseReferences<_$AppDatabase, $RemindersTable, ReminderRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RemindersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RemindersTable,
      ReminderRow,
      $$RemindersTableFilterComposer,
      $$RemindersTableOrderingComposer,
      $$RemindersTableAnnotationComposer,
      $$RemindersTableCreateCompanionBuilder,
      $$RemindersTableUpdateCompanionBuilder,
      (
        ReminderRow,
        BaseReferences<_$AppDatabase, $RemindersTable, ReminderRow>,
      ),
      ReminderRow,
      PrefetchHooks Function()
    >;
typedef $$SettingsTableCreateCompanionBuilder = SettingsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$SettingsTableUpdateCompanionBuilder = SettingsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$SettingsTableFilterComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SettingsTable,
          SettingRow,
          $$SettingsTableFilterComposer,
          $$SettingsTableOrderingComposer,
          $$SettingsTableAnnotationComposer,
          $$SettingsTableCreateCompanionBuilder,
          $$SettingsTableUpdateCompanionBuilder,
          (
            SettingRow,
            BaseReferences<_$AppDatabase, $SettingsTable, SettingRow>,
          ),
          SettingRow,
          PrefetchHooks Function()
        > {
  $$SettingsTableTableManager(_$AppDatabase db, $SettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingsTable, SettingRow>(table),
                  BaseReferences<_$AppDatabase, $SettingsTable, SettingRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SettingsTable,
      SettingRow,
      $$SettingsTableFilterComposer,
      $$SettingsTableOrderingComposer,
      $$SettingsTableAnnotationComposer,
      $$SettingsTableCreateCompanionBuilder,
      $$SettingsTableUpdateCompanionBuilder,
      (SettingRow, BaseReferences<_$AppDatabase, $SettingsTable, SettingRow>),
      SettingRow,
      PrefetchHooks Function()
    >;
typedef $$DatasetStatesTableCreateCompanionBuilder =
    DatasetStatesCompanion Function({
      Value<int> id,
      required String activeVersion,
      required String schemaVersion,
      required String source,
      required String sha256,
      required int installedAt,
      Value<int?> lastCheckAt,
    });
typedef $$DatasetStatesTableUpdateCompanionBuilder =
    DatasetStatesCompanion Function({
      Value<int> id,
      Value<String> activeVersion,
      Value<String> schemaVersion,
      Value<String> source,
      Value<String> sha256,
      Value<int> installedAt,
      Value<int?> lastCheckAt,
    });

class $$DatasetStatesTableFilterComposer
    extends Composer<_$AppDatabase, $DatasetStatesTable> {
  $$DatasetStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get activeVersion => $composableBuilder(
    column: $table.activeVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastCheckAt => $composableBuilder(
    column: $table.lastCheckAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DatasetStatesTableOrderingComposer
    extends Composer<_$AppDatabase, $DatasetStatesTable> {
  $$DatasetStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get activeVersion => $composableBuilder(
    column: $table.activeVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sha256 => $composableBuilder(
    column: $table.sha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastCheckAt => $composableBuilder(
    column: $table.lastCheckAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DatasetStatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $DatasetStatesTable> {
  $$DatasetStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get activeVersion => $composableBuilder(
    column: $table.activeVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get schemaVersion => $composableBuilder(
    column: $table.schemaVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get sha256 =>
      $composableBuilder(column: $table.sha256, builder: (column) => column);

  GeneratedColumn<int> get installedAt => $composableBuilder(
    column: $table.installedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastCheckAt => $composableBuilder(
    column: $table.lastCheckAt,
    builder: (column) => column,
  );
}

class $$DatasetStatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DatasetStatesTable,
          DatasetStateRow,
          $$DatasetStatesTableFilterComposer,
          $$DatasetStatesTableOrderingComposer,
          $$DatasetStatesTableAnnotationComposer,
          $$DatasetStatesTableCreateCompanionBuilder,
          $$DatasetStatesTableUpdateCompanionBuilder,
          (
            DatasetStateRow,
            BaseReferences<_$AppDatabase, $DatasetStatesTable, DatasetStateRow>,
          ),
          DatasetStateRow,
          PrefetchHooks Function()
        > {
  $$DatasetStatesTableTableManager(_$AppDatabase db, $DatasetStatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DatasetStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DatasetStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DatasetStatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> activeVersion = const Value.absent(),
                Value<String> schemaVersion = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> sha256 = const Value.absent(),
                Value<int> installedAt = const Value.absent(),
                Value<int?> lastCheckAt = const Value.absent(),
              }) => DatasetStatesCompanion(
                id: id,
                activeVersion: activeVersion,
                schemaVersion: schemaVersion,
                source: source,
                sha256: sha256,
                installedAt: installedAt,
                lastCheckAt: lastCheckAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String activeVersion,
                required String schemaVersion,
                required String source,
                required String sha256,
                required int installedAt,
                Value<int?> lastCheckAt = const Value.absent(),
              }) => DatasetStatesCompanion.insert(
                id: id,
                activeVersion: activeVersion,
                schemaVersion: schemaVersion,
                source: source,
                sha256: sha256,
                installedAt: installedAt,
                lastCheckAt: lastCheckAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DatasetStatesTable, DatasetStateRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $DatasetStatesTable,
                    DatasetStateRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DatasetStatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DatasetStatesTable,
      DatasetStateRow,
      $$DatasetStatesTableFilterComposer,
      $$DatasetStatesTableOrderingComposer,
      $$DatasetStatesTableAnnotationComposer,
      $$DatasetStatesTableCreateCompanionBuilder,
      $$DatasetStatesTableUpdateCompanionBuilder,
      (
        DatasetStateRow,
        BaseReferences<_$AppDatabase, $DatasetStatesTable, DatasetStateRow>,
      ),
      DatasetStateRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ExperiencesTableTableManager get experiences =>
      $$ExperiencesTableTableManager(_db, _db.experiences);
  $$CustomUnitsTableTableManager get customUnits =>
      $$CustomUnitsTableTableManager(_db, _db.customUnits);
  $$IngestionsTableTableManager get ingestions =>
      $$IngestionsTableTableManager(_db, _db.ingestions);
  $$SubstanceColorsTableTableManager get substanceColors =>
      $$SubstanceColorsTableTableManager(_db, _db.substanceColors);
  $$CustomSubstancesTableTableManager get customSubstances =>
      $$CustomSubstancesTableTableManager(_db, _db.customSubstances);
  $$ShulginRatingsTableTableManager get shulginRatings =>
      $$ShulginRatingsTableTableManager(_db, _db.shulginRatings);
  $$TimedNotesTableTableManager get timedNotes =>
      $$TimedNotesTableTableManager(_db, _db.timedNotes);
  $$RemindersTableTableManager get reminders =>
      $$RemindersTableTableManager(_db, _db.reminders);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
  $$DatasetStatesTableTableManager get datasetStates =>
      $$DatasetStatesTableTableManager(_db, _db.datasetStates);
}
