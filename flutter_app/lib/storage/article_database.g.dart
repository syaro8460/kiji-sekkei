// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'article_database.dart';

// ignore_for_file: type=lint
class $DraftsTable extends Drafts with TableInfo<$DraftsTable, DraftRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DraftsTable(this.attachedDatabase, [this._alias]);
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
    requiredDuringInsert: true,
  );
  static const VerificationMeta _articleTypeMeta = const VerificationMeta(
    'articleType',
  );
  @override
  late final GeneratedColumn<String> articleType = GeneratedColumn<String>(
    'article_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionsMeta = const VerificationMeta(
    'questions',
  );
  @override
  late final GeneratedColumn<String> questions = GeneratedColumn<String>(
    'questions',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _answersMeta = const VerificationMeta(
    'answers',
  );
  @override
  late final GeneratedColumn<String> answers = GeneratedColumn<String>(
    'answers',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    articleType,
    questions,
    answers,
    tags,
    updatedAt,
    status,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'drafts';
  @override
  VerificationContext validateIntegrity(
    Insertable<DraftRow> instance, {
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
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('article_type')) {
      context.handle(
        _articleTypeMeta,
        articleType.isAcceptableOrUnknown(
          data['article_type']!,
          _articleTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_articleTypeMeta);
    }
    if (data.containsKey('questions')) {
      context.handle(
        _questionsMeta,
        questions.isAcceptableOrUnknown(data['questions']!, _questionsMeta),
      );
    } else if (isInserting) {
      context.missing(_questionsMeta);
    }
    if (data.containsKey('answers')) {
      context.handle(
        _answersMeta,
        answers.isAcceptableOrUnknown(data['answers']!, _answersMeta),
      );
    } else if (isInserting) {
      context.missing(_answersMeta);
    }
    if (data.containsKey('tags')) {
      context.handle(
        _tagsMeta,
        tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta),
      );
    } else if (isInserting) {
      context.missing(_tagsMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DraftRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DraftRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      articleType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}article_type'],
      )!,
      questions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}questions'],
      )!,
      answers: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}answers'],
      )!,
      tags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $DraftsTable createAlias(String alias) {
    return $DraftsTable(attachedDatabase, alias);
  }
}

class DraftRow extends DataClass implements Insertable<DraftRow> {
  final String id;
  final String title;
  final String articleType;
  final String questions;
  final String answers;
  final String tags;
  final int updatedAt;
  final String status;
  final int? deletedAt;
  const DraftRow({
    required this.id,
    required this.title,
    required this.articleType,
    required this.questions,
    required this.answers,
    required this.tags,
    required this.updatedAt,
    required this.status,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['article_type'] = Variable<String>(articleType);
    map['questions'] = Variable<String>(questions);
    map['answers'] = Variable<String>(answers);
    map['tags'] = Variable<String>(tags);
    map['updated_at'] = Variable<int>(updatedAt);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    return map;
  }

  DraftsCompanion toCompanion(bool nullToAbsent) {
    return DraftsCompanion(
      id: Value(id),
      title: Value(title),
      articleType: Value(articleType),
      questions: Value(questions),
      answers: Value(answers),
      tags: Value(tags),
      updatedAt: Value(updatedAt),
      status: Value(status),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory DraftRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DraftRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      articleType: serializer.fromJson<String>(json['articleType']),
      questions: serializer.fromJson<String>(json['questions']),
      answers: serializer.fromJson<String>(json['answers']),
      tags: serializer.fromJson<String>(json['tags']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      status: serializer.fromJson<String>(json['status']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'articleType': serializer.toJson<String>(articleType),
      'questions': serializer.toJson<String>(questions),
      'answers': serializer.toJson<String>(answers),
      'tags': serializer.toJson<String>(tags),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'status': serializer.toJson<String>(status),
      'deletedAt': serializer.toJson<int?>(deletedAt),
    };
  }

  DraftRow copyWith({
    String? id,
    String? title,
    String? articleType,
    String? questions,
    String? answers,
    String? tags,
    int? updatedAt,
    String? status,
    Value<int?> deletedAt = const Value.absent(),
  }) => DraftRow(
    id: id ?? this.id,
    title: title ?? this.title,
    articleType: articleType ?? this.articleType,
    questions: questions ?? this.questions,
    answers: answers ?? this.answers,
    tags: tags ?? this.tags,
    updatedAt: updatedAt ?? this.updatedAt,
    status: status ?? this.status,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  DraftRow copyWithCompanion(DraftsCompanion data) {
    return DraftRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      articleType: data.articleType.present
          ? data.articleType.value
          : this.articleType,
      questions: data.questions.present ? data.questions.value : this.questions,
      answers: data.answers.present ? data.answers.value : this.answers,
      tags: data.tags.present ? data.tags.value : this.tags,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      status: data.status.present ? data.status.value : this.status,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DraftRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('articleType: $articleType, ')
          ..write('questions: $questions, ')
          ..write('answers: $answers, ')
          ..write('tags: $tags, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('status: $status, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    articleType,
    questions,
    answers,
    tags,
    updatedAt,
    status,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DraftRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.articleType == this.articleType &&
          other.questions == this.questions &&
          other.answers == this.answers &&
          other.tags == this.tags &&
          other.updatedAt == this.updatedAt &&
          other.status == this.status &&
          other.deletedAt == this.deletedAt);
}

class DraftsCompanion extends UpdateCompanion<DraftRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> articleType;
  final Value<String> questions;
  final Value<String> answers;
  final Value<String> tags;
  final Value<int> updatedAt;
  final Value<String> status;
  final Value<int?> deletedAt;
  final Value<int> rowid;
  const DraftsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.articleType = const Value.absent(),
    this.questions = const Value.absent(),
    this.answers = const Value.absent(),
    this.tags = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.status = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DraftsCompanion.insert({
    required String id,
    required String title,
    required String articleType,
    required String questions,
    required String answers,
    required String tags,
    required int updatedAt,
    required String status,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       articleType = Value(articleType),
       questions = Value(questions),
       answers = Value(answers),
       tags = Value(tags),
       updatedAt = Value(updatedAt),
       status = Value(status);
  static Insertable<DraftRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? articleType,
    Expression<String>? questions,
    Expression<String>? answers,
    Expression<String>? tags,
    Expression<int>? updatedAt,
    Expression<String>? status,
    Expression<int>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (articleType != null) 'article_type': articleType,
      if (questions != null) 'questions': questions,
      if (answers != null) 'answers': answers,
      if (tags != null) 'tags': tags,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (status != null) 'status': status,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DraftsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? articleType,
    Value<String>? questions,
    Value<String>? answers,
    Value<String>? tags,
    Value<int>? updatedAt,
    Value<String>? status,
    Value<int?>? deletedAt,
    Value<int>? rowid,
  }) {
    return DraftsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      articleType: articleType ?? this.articleType,
      questions: questions ?? this.questions,
      answers: answers ?? this.answers,
      tags: tags ?? this.tags,
      updatedAt: updatedAt ?? this.updatedAt,
      status: status ?? this.status,
      deletedAt: deletedAt ?? this.deletedAt,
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
    if (articleType.present) {
      map['article_type'] = Variable<String>(articleType.value);
    }
    if (questions.present) {
      map['questions'] = Variable<String>(questions.value);
    }
    if (answers.present) {
      map['answers'] = Variable<String>(answers.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DraftsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('articleType: $articleType, ')
          ..write('questions: $questions, ')
          ..write('answers: $answers, ')
          ..write('tags: $tags, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('status: $status, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CustomTemplatesTable extends CustomTemplates
    with TableInfo<$CustomTemplatesTable, TemplateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CustomTemplatesTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _questionsMeta = const VerificationMeta(
    'questions',
  );
  @override
  late final GeneratedColumn<String> questions = GeneratedColumn<String>(
    'questions',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconNameMeta = const VerificationMeta(
    'iconName',
  );
  @override
  late final GeneratedColumn<String> iconName = GeneratedColumn<String>(
    'icon_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    questions,
    iconName,
    position,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'custom_templates';
  @override
  VerificationContext validateIntegrity(
    Insertable<TemplateRow> instance, {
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
    if (data.containsKey('questions')) {
      context.handle(
        _questionsMeta,
        questions.isAcceptableOrUnknown(data['questions']!, _questionsMeta),
      );
    } else if (isInserting) {
      context.missing(_questionsMeta);
    }
    if (data.containsKey('icon_name')) {
      context.handle(
        _iconNameMeta,
        iconName.isAcceptableOrUnknown(data['icon_name']!, _iconNameMeta),
      );
    } else if (isInserting) {
      context.missing(_iconNameMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    } else if (isInserting) {
      context.missing(_positionMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TemplateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TemplateRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      questions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}questions'],
      )!,
      iconName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_name'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
    );
  }

  @override
  $CustomTemplatesTable createAlias(String alias) {
    return $CustomTemplatesTable(attachedDatabase, alias);
  }
}

class TemplateRow extends DataClass implements Insertable<TemplateRow> {
  final String id;
  final String name;
  final String questions;
  final String iconName;
  final int position;
  const TemplateRow({
    required this.id,
    required this.name,
    required this.questions,
    required this.iconName,
    required this.position,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['questions'] = Variable<String>(questions);
    map['icon_name'] = Variable<String>(iconName);
    map['position'] = Variable<int>(position);
    return map;
  }

  CustomTemplatesCompanion toCompanion(bool nullToAbsent) {
    return CustomTemplatesCompanion(
      id: Value(id),
      name: Value(name),
      questions: Value(questions),
      iconName: Value(iconName),
      position: Value(position),
    );
  }

  factory TemplateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TemplateRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      questions: serializer.fromJson<String>(json['questions']),
      iconName: serializer.fromJson<String>(json['iconName']),
      position: serializer.fromJson<int>(json['position']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'questions': serializer.toJson<String>(questions),
      'iconName': serializer.toJson<String>(iconName),
      'position': serializer.toJson<int>(position),
    };
  }

  TemplateRow copyWith({
    String? id,
    String? name,
    String? questions,
    String? iconName,
    int? position,
  }) => TemplateRow(
    id: id ?? this.id,
    name: name ?? this.name,
    questions: questions ?? this.questions,
    iconName: iconName ?? this.iconName,
    position: position ?? this.position,
  );
  TemplateRow copyWithCompanion(CustomTemplatesCompanion data) {
    return TemplateRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      questions: data.questions.present ? data.questions.value : this.questions,
      iconName: data.iconName.present ? data.iconName.value : this.iconName,
      position: data.position.present ? data.position.value : this.position,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TemplateRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('questions: $questions, ')
          ..write('iconName: $iconName, ')
          ..write('position: $position')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, questions, iconName, position);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TemplateRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.questions == this.questions &&
          other.iconName == this.iconName &&
          other.position == this.position);
}

class CustomTemplatesCompanion extends UpdateCompanion<TemplateRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> questions;
  final Value<String> iconName;
  final Value<int> position;
  final Value<int> rowid;
  const CustomTemplatesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.questions = const Value.absent(),
    this.iconName = const Value.absent(),
    this.position = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CustomTemplatesCompanion.insert({
    required String id,
    required String name,
    required String questions,
    required String iconName,
    required int position,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       questions = Value(questions),
       iconName = Value(iconName),
       position = Value(position);
  static Insertable<TemplateRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? questions,
    Expression<String>? iconName,
    Expression<int>? position,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (questions != null) 'questions': questions,
      if (iconName != null) 'icon_name': iconName,
      if (position != null) 'position': position,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CustomTemplatesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? questions,
    Value<String>? iconName,
    Value<int>? position,
    Value<int>? rowid,
  }) {
    return CustomTemplatesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      questions: questions ?? this.questions,
      iconName: iconName ?? this.iconName,
      position: position ?? this.position,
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
    if (questions.present) {
      map['questions'] = Variable<String>(questions.value);
    }
    if (iconName.present) {
      map['icon_name'] = Variable<String>(iconName.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CustomTemplatesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('questions: $questions, ')
          ..write('iconName: $iconName, ')
          ..write('position: $position, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MigrationReceiptsTable extends MigrationReceipts
    with TableInfo<$MigrationReceiptsTable, MigrationReceipt> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MigrationReceiptsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'migration_receipts';
  @override
  VerificationContext validateIntegrity(
    Insertable<MigrationReceipt> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MigrationReceipt map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MigrationReceipt(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
    );
  }

  @override
  $MigrationReceiptsTable createAlias(String alias) {
    return $MigrationReceiptsTable(attachedDatabase, alias);
  }
}

class MigrationReceipt extends DataClass
    implements Insertable<MigrationReceipt> {
  final String id;
  const MigrationReceipt({required this.id});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    return map;
  }

  MigrationReceiptsCompanion toCompanion(bool nullToAbsent) {
    return MigrationReceiptsCompanion(id: Value(id));
  }

  factory MigrationReceipt.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MigrationReceipt(id: serializer.fromJson<String>(json['id']));
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'id': serializer.toJson<String>(id)};
  }

  MigrationReceipt copyWith({String? id}) =>
      MigrationReceipt(id: id ?? this.id);
  MigrationReceipt copyWithCompanion(MigrationReceiptsCompanion data) {
    return MigrationReceipt(id: data.id.present ? data.id.value : this.id);
  }

  @override
  String toString() {
    return (StringBuffer('MigrationReceipt(')
          ..write('id: $id')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => id.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MigrationReceipt && other.id == this.id);
}

class MigrationReceiptsCompanion extends UpdateCompanion<MigrationReceipt> {
  final Value<String> id;
  final Value<int> rowid;
  const MigrationReceiptsCompanion({
    this.id = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MigrationReceiptsCompanion.insert({
    required String id,
    this.rowid = const Value.absent(),
  }) : id = Value(id);
  static Insertable<MigrationReceipt> custom({
    Expression<String>? id,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MigrationReceiptsCompanion copyWith({Value<String>? id, Value<int>? rowid}) {
    return MigrationReceiptsCompanion(
      id: id ?? this.id,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MigrationReceiptsCompanion(')
          ..write('id: $id, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RescueRunsTable extends RescueRuns
    with TableInfo<$RescueRunsTable, RescueRunRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RescueRunsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<RescueRunKind, String> kind =
      GeneratedColumn<String>(
        'kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<RescueRunKind>($RescueRunsTable.$converterkind);
  @override
  late final GeneratedColumnWithTypeConverter<RescueCompletion, String>
  completion = GeneratedColumn<String>(
    'completion',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  ).withConverter<RescueCompletion>($RescueRunsTable.$convertercompletion);
  static const VerificationMeta _hadCorruptionMeta = const VerificationMeta(
    'hadCorruption',
  );
  @override
  late final GeneratedColumn<bool> hadCorruption = GeneratedColumn<bool>(
    'had_corruption',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("had_corruption" IN (0, 1))',
    ),
  );
  static const VerificationMeta _recordedAtMicrosMeta = const VerificationMeta(
    'recordedAtMicros',
  );
  @override
  late final GeneratedColumn<int> recordedAtMicros = GeneratedColumn<int>(
    'recorded_at_micros',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    completion,
    hadCorruption,
    recordedAtMicros,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rescue_runs';
  @override
  VerificationContext validateIntegrity(
    Insertable<RescueRunRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('had_corruption')) {
      context.handle(
        _hadCorruptionMeta,
        hadCorruption.isAcceptableOrUnknown(
          data['had_corruption']!,
          _hadCorruptionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_hadCorruptionMeta);
    }
    if (data.containsKey('recorded_at_micros')) {
      context.handle(
        _recordedAtMicrosMeta,
        recordedAtMicros.isAcceptableOrUnknown(
          data['recorded_at_micros']!,
          _recordedAtMicrosMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_recordedAtMicrosMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RescueRunRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RescueRunRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      kind: $RescueRunsTable.$converterkind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}kind'],
        )!,
      ),
      completion: $RescueRunsTable.$convertercompletion.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}completion'],
        )!,
      ),
      hadCorruption: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}had_corruption'],
      )!,
      recordedAtMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}recorded_at_micros'],
      )!,
    );
  }

  @override
  $RescueRunsTable createAlias(String alias) {
    return $RescueRunsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<RescueRunKind, String, String> $converterkind =
      const EnumNameConverter<RescueRunKind>(RescueRunKind.values);
  static JsonTypeConverter2<RescueCompletion, String, String>
  $convertercompletion = const EnumNameConverter<RescueCompletion>(
    RescueCompletion.values,
  );
}

class RescueRunRow extends DataClass implements Insertable<RescueRunRow> {
  final String id;
  final RescueRunKind kind;
  final RescueCompletion completion;
  final bool hadCorruption;
  final int recordedAtMicros;
  const RescueRunRow({
    required this.id,
    required this.kind,
    required this.completion,
    required this.hadCorruption,
    required this.recordedAtMicros,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    {
      map['kind'] = Variable<String>(
        $RescueRunsTable.$converterkind.toSql(kind),
      );
    }
    {
      map['completion'] = Variable<String>(
        $RescueRunsTable.$convertercompletion.toSql(completion),
      );
    }
    map['had_corruption'] = Variable<bool>(hadCorruption);
    map['recorded_at_micros'] = Variable<int>(recordedAtMicros);
    return map;
  }

  RescueRunsCompanion toCompanion(bool nullToAbsent) {
    return RescueRunsCompanion(
      id: Value(id),
      kind: Value(kind),
      completion: Value(completion),
      hadCorruption: Value(hadCorruption),
      recordedAtMicros: Value(recordedAtMicros),
    );
  }

  factory RescueRunRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RescueRunRow(
      id: serializer.fromJson<String>(json['id']),
      kind: $RescueRunsTable.$converterkind.fromJson(
        serializer.fromJson<String>(json['kind']),
      ),
      completion: $RescueRunsTable.$convertercompletion.fromJson(
        serializer.fromJson<String>(json['completion']),
      ),
      hadCorruption: serializer.fromJson<bool>(json['hadCorruption']),
      recordedAtMicros: serializer.fromJson<int>(json['recordedAtMicros']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'kind': serializer.toJson<String>(
        $RescueRunsTable.$converterkind.toJson(kind),
      ),
      'completion': serializer.toJson<String>(
        $RescueRunsTable.$convertercompletion.toJson(completion),
      ),
      'hadCorruption': serializer.toJson<bool>(hadCorruption),
      'recordedAtMicros': serializer.toJson<int>(recordedAtMicros),
    };
  }

  RescueRunRow copyWith({
    String? id,
    RescueRunKind? kind,
    RescueCompletion? completion,
    bool? hadCorruption,
    int? recordedAtMicros,
  }) => RescueRunRow(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    completion: completion ?? this.completion,
    hadCorruption: hadCorruption ?? this.hadCorruption,
    recordedAtMicros: recordedAtMicros ?? this.recordedAtMicros,
  );
  RescueRunRow copyWithCompanion(RescueRunsCompanion data) {
    return RescueRunRow(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      completion: data.completion.present
          ? data.completion.value
          : this.completion,
      hadCorruption: data.hadCorruption.present
          ? data.hadCorruption.value
          : this.hadCorruption,
      recordedAtMicros: data.recordedAtMicros.present
          ? data.recordedAtMicros.value
          : this.recordedAtMicros,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RescueRunRow(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('completion: $completion, ')
          ..write('hadCorruption: $hadCorruption, ')
          ..write('recordedAtMicros: $recordedAtMicros')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, kind, completion, hadCorruption, recordedAtMicros);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RescueRunRow &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.completion == this.completion &&
          other.hadCorruption == this.hadCorruption &&
          other.recordedAtMicros == this.recordedAtMicros);
}

class RescueRunsCompanion extends UpdateCompanion<RescueRunRow> {
  final Value<String> id;
  final Value<RescueRunKind> kind;
  final Value<RescueCompletion> completion;
  final Value<bool> hadCorruption;
  final Value<int> recordedAtMicros;
  final Value<int> rowid;
  const RescueRunsCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.completion = const Value.absent(),
    this.hadCorruption = const Value.absent(),
    this.recordedAtMicros = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RescueRunsCompanion.insert({
    required String id,
    required RescueRunKind kind,
    required RescueCompletion completion,
    required bool hadCorruption,
    required int recordedAtMicros,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       kind = Value(kind),
       completion = Value(completion),
       hadCorruption = Value(hadCorruption),
       recordedAtMicros = Value(recordedAtMicros);
  static Insertable<RescueRunRow> custom({
    Expression<String>? id,
    Expression<String>? kind,
    Expression<String>? completion,
    Expression<bool>? hadCorruption,
    Expression<int>? recordedAtMicros,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (completion != null) 'completion': completion,
      if (hadCorruption != null) 'had_corruption': hadCorruption,
      if (recordedAtMicros != null) 'recorded_at_micros': recordedAtMicros,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RescueRunsCompanion copyWith({
    Value<String>? id,
    Value<RescueRunKind>? kind,
    Value<RescueCompletion>? completion,
    Value<bool>? hadCorruption,
    Value<int>? recordedAtMicros,
    Value<int>? rowid,
  }) {
    return RescueRunsCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      completion: completion ?? this.completion,
      hadCorruption: hadCorruption ?? this.hadCorruption,
      recordedAtMicros: recordedAtMicros ?? this.recordedAtMicros,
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
      map['kind'] = Variable<String>(
        $RescueRunsTable.$converterkind.toSql(kind.value),
      );
    }
    if (completion.present) {
      map['completion'] = Variable<String>(
        $RescueRunsTable.$convertercompletion.toSql(completion.value),
      );
    }
    if (hadCorruption.present) {
      map['had_corruption'] = Variable<bool>(hadCorruption.value);
    }
    if (recordedAtMicros.present) {
      map['recorded_at_micros'] = Variable<int>(recordedAtMicros.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RescueRunsCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('completion: $completion, ')
          ..write('hadCorruption: $hadCorruption, ')
          ..write('recordedAtMicros: $recordedAtMicros, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RescueEntriesTable extends RescueEntries
    with TableInfo<$RescueEntriesTable, RescueEntryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RescueEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _runIdMeta = const VerificationMeta('runId');
  @override
  late final GeneratedColumn<String> runId = GeneratedColumn<String>(
    'run_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES rescue_runs (id)',
    ),
  );
  @override
  late final GeneratedColumnWithTypeConverter<RescueDataKind, String> dataKind =
      GeneratedColumn<String>(
        'data_kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<RescueDataKind>($RescueEntriesTable.$converterdataKind);
  @override
  late final GeneratedColumnWithTypeConverter<RescueSource, String> source =
      GeneratedColumn<String>(
        'source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<RescueSource>($RescueEntriesTable.$convertersource);
  static const VerificationMeta _originalIdMeta = const VerificationMeta(
    'originalId',
  );
  @override
  late final GeneratedColumn<String> originalId = GeneratedColumn<String>(
    'original_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fingerprintVersionMeta =
      const VerificationMeta('fingerprintVersion');
  @override
  late final GeneratedColumn<int> fingerprintVersion = GeneratedColumn<int>(
    'fingerprint_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _digestMeta = const VerificationMeta('digest');
  @override
  late final GeneratedColumn<String> digest = GeneratedColumn<String>(
    'digest',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<RescueDisposition, String>
  disposition = GeneratedColumn<String>(
    'disposition',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  ).withConverter<RescueDisposition>($RescueEntriesTable.$converterdisposition);
  static const VerificationMeta _targetIdMeta = const VerificationMeta(
    'targetId',
  );
  @override
  late final GeneratedColumn<String> targetId = GeneratedColumn<String>(
    'target_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    runId,
    dataKind,
    source,
    originalId,
    fingerprintVersion,
    digest,
    disposition,
    targetId,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rescue_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<RescueEntryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('run_id')) {
      context.handle(
        _runIdMeta,
        runId.isAcceptableOrUnknown(data['run_id']!, _runIdMeta),
      );
    } else if (isInserting) {
      context.missing(_runIdMeta);
    }
    if (data.containsKey('original_id')) {
      context.handle(
        _originalIdMeta,
        originalId.isAcceptableOrUnknown(data['original_id']!, _originalIdMeta),
      );
    } else if (isInserting) {
      context.missing(_originalIdMeta);
    }
    if (data.containsKey('fingerprint_version')) {
      context.handle(
        _fingerprintVersionMeta,
        fingerprintVersion.isAcceptableOrUnknown(
          data['fingerprint_version']!,
          _fingerprintVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_fingerprintVersionMeta);
    }
    if (data.containsKey('digest')) {
      context.handle(
        _digestMeta,
        digest.isAcceptableOrUnknown(data['digest']!, _digestMeta),
      );
    } else if (isInserting) {
      context.missing(_digestMeta);
    }
    if (data.containsKey('target_id')) {
      context.handle(
        _targetIdMeta,
        targetId.isAcceptableOrUnknown(data['target_id']!, _targetIdMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {runId, dataKind, source, originalId};
  @override
  RescueEntryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RescueEntryRow(
      runId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}run_id'],
      )!,
      dataKind: $RescueEntriesTable.$converterdataKind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}data_kind'],
        )!,
      ),
      source: $RescueEntriesTable.$convertersource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}source'],
        )!,
      ),
      originalId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_id'],
      )!,
      fingerprintVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fingerprint_version'],
      )!,
      digest: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}digest'],
      )!,
      disposition: $RescueEntriesTable.$converterdisposition.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}disposition'],
        )!,
      ),
      targetId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_id'],
      ),
    );
  }

  @override
  $RescueEntriesTable createAlias(String alias) {
    return $RescueEntriesTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<RescueDataKind, String, String> $converterdataKind =
      const EnumNameConverter<RescueDataKind>(RescueDataKind.values);
  static JsonTypeConverter2<RescueSource, String, String> $convertersource =
      const EnumNameConverter<RescueSource>(RescueSource.values);
  static JsonTypeConverter2<RescueDisposition, String, String>
  $converterdisposition = const EnumNameConverter<RescueDisposition>(
    RescueDisposition.values,
  );
}

class RescueEntryRow extends DataClass implements Insertable<RescueEntryRow> {
  final String runId;
  final RescueDataKind dataKind;
  final RescueSource source;
  final String originalId;
  final int fingerprintVersion;
  final String digest;
  final RescueDisposition disposition;
  final String? targetId;
  const RescueEntryRow({
    required this.runId,
    required this.dataKind,
    required this.source,
    required this.originalId,
    required this.fingerprintVersion,
    required this.digest,
    required this.disposition,
    this.targetId,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['run_id'] = Variable<String>(runId);
    {
      map['data_kind'] = Variable<String>(
        $RescueEntriesTable.$converterdataKind.toSql(dataKind),
      );
    }
    {
      map['source'] = Variable<String>(
        $RescueEntriesTable.$convertersource.toSql(source),
      );
    }
    map['original_id'] = Variable<String>(originalId);
    map['fingerprint_version'] = Variable<int>(fingerprintVersion);
    map['digest'] = Variable<String>(digest);
    {
      map['disposition'] = Variable<String>(
        $RescueEntriesTable.$converterdisposition.toSql(disposition),
      );
    }
    if (!nullToAbsent || targetId != null) {
      map['target_id'] = Variable<String>(targetId);
    }
    return map;
  }

  RescueEntriesCompanion toCompanion(bool nullToAbsent) {
    return RescueEntriesCompanion(
      runId: Value(runId),
      dataKind: Value(dataKind),
      source: Value(source),
      originalId: Value(originalId),
      fingerprintVersion: Value(fingerprintVersion),
      digest: Value(digest),
      disposition: Value(disposition),
      targetId: targetId == null && nullToAbsent
          ? const Value.absent()
          : Value(targetId),
    );
  }

  factory RescueEntryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RescueEntryRow(
      runId: serializer.fromJson<String>(json['runId']),
      dataKind: $RescueEntriesTable.$converterdataKind.fromJson(
        serializer.fromJson<String>(json['dataKind']),
      ),
      source: $RescueEntriesTable.$convertersource.fromJson(
        serializer.fromJson<String>(json['source']),
      ),
      originalId: serializer.fromJson<String>(json['originalId']),
      fingerprintVersion: serializer.fromJson<int>(json['fingerprintVersion']),
      digest: serializer.fromJson<String>(json['digest']),
      disposition: $RescueEntriesTable.$converterdisposition.fromJson(
        serializer.fromJson<String>(json['disposition']),
      ),
      targetId: serializer.fromJson<String?>(json['targetId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'runId': serializer.toJson<String>(runId),
      'dataKind': serializer.toJson<String>(
        $RescueEntriesTable.$converterdataKind.toJson(dataKind),
      ),
      'source': serializer.toJson<String>(
        $RescueEntriesTable.$convertersource.toJson(source),
      ),
      'originalId': serializer.toJson<String>(originalId),
      'fingerprintVersion': serializer.toJson<int>(fingerprintVersion),
      'digest': serializer.toJson<String>(digest),
      'disposition': serializer.toJson<String>(
        $RescueEntriesTable.$converterdisposition.toJson(disposition),
      ),
      'targetId': serializer.toJson<String?>(targetId),
    };
  }

  RescueEntryRow copyWith({
    String? runId,
    RescueDataKind? dataKind,
    RescueSource? source,
    String? originalId,
    int? fingerprintVersion,
    String? digest,
    RescueDisposition? disposition,
    Value<String?> targetId = const Value.absent(),
  }) => RescueEntryRow(
    runId: runId ?? this.runId,
    dataKind: dataKind ?? this.dataKind,
    source: source ?? this.source,
    originalId: originalId ?? this.originalId,
    fingerprintVersion: fingerprintVersion ?? this.fingerprintVersion,
    digest: digest ?? this.digest,
    disposition: disposition ?? this.disposition,
    targetId: targetId.present ? targetId.value : this.targetId,
  );
  RescueEntryRow copyWithCompanion(RescueEntriesCompanion data) {
    return RescueEntryRow(
      runId: data.runId.present ? data.runId.value : this.runId,
      dataKind: data.dataKind.present ? data.dataKind.value : this.dataKind,
      source: data.source.present ? data.source.value : this.source,
      originalId: data.originalId.present
          ? data.originalId.value
          : this.originalId,
      fingerprintVersion: data.fingerprintVersion.present
          ? data.fingerprintVersion.value
          : this.fingerprintVersion,
      digest: data.digest.present ? data.digest.value : this.digest,
      disposition: data.disposition.present
          ? data.disposition.value
          : this.disposition,
      targetId: data.targetId.present ? data.targetId.value : this.targetId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RescueEntryRow(')
          ..write('runId: $runId, ')
          ..write('dataKind: $dataKind, ')
          ..write('source: $source, ')
          ..write('originalId: $originalId, ')
          ..write('fingerprintVersion: $fingerprintVersion, ')
          ..write('digest: $digest, ')
          ..write('disposition: $disposition, ')
          ..write('targetId: $targetId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    runId,
    dataKind,
    source,
    originalId,
    fingerprintVersion,
    digest,
    disposition,
    targetId,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RescueEntryRow &&
          other.runId == this.runId &&
          other.dataKind == this.dataKind &&
          other.source == this.source &&
          other.originalId == this.originalId &&
          other.fingerprintVersion == this.fingerprintVersion &&
          other.digest == this.digest &&
          other.disposition == this.disposition &&
          other.targetId == this.targetId);
}

class RescueEntriesCompanion extends UpdateCompanion<RescueEntryRow> {
  final Value<String> runId;
  final Value<RescueDataKind> dataKind;
  final Value<RescueSource> source;
  final Value<String> originalId;
  final Value<int> fingerprintVersion;
  final Value<String> digest;
  final Value<RescueDisposition> disposition;
  final Value<String?> targetId;
  final Value<int> rowid;
  const RescueEntriesCompanion({
    this.runId = const Value.absent(),
    this.dataKind = const Value.absent(),
    this.source = const Value.absent(),
    this.originalId = const Value.absent(),
    this.fingerprintVersion = const Value.absent(),
    this.digest = const Value.absent(),
    this.disposition = const Value.absent(),
    this.targetId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RescueEntriesCompanion.insert({
    required String runId,
    required RescueDataKind dataKind,
    required RescueSource source,
    required String originalId,
    required int fingerprintVersion,
    required String digest,
    required RescueDisposition disposition,
    this.targetId = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : runId = Value(runId),
       dataKind = Value(dataKind),
       source = Value(source),
       originalId = Value(originalId),
       fingerprintVersion = Value(fingerprintVersion),
       digest = Value(digest),
       disposition = Value(disposition);
  static Insertable<RescueEntryRow> custom({
    Expression<String>? runId,
    Expression<String>? dataKind,
    Expression<String>? source,
    Expression<String>? originalId,
    Expression<int>? fingerprintVersion,
    Expression<String>? digest,
    Expression<String>? disposition,
    Expression<String>? targetId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (runId != null) 'run_id': runId,
      if (dataKind != null) 'data_kind': dataKind,
      if (source != null) 'source': source,
      if (originalId != null) 'original_id': originalId,
      if (fingerprintVersion != null) 'fingerprint_version': fingerprintVersion,
      if (digest != null) 'digest': digest,
      if (disposition != null) 'disposition': disposition,
      if (targetId != null) 'target_id': targetId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RescueEntriesCompanion copyWith({
    Value<String>? runId,
    Value<RescueDataKind>? dataKind,
    Value<RescueSource>? source,
    Value<String>? originalId,
    Value<int>? fingerprintVersion,
    Value<String>? digest,
    Value<RescueDisposition>? disposition,
    Value<String?>? targetId,
    Value<int>? rowid,
  }) {
    return RescueEntriesCompanion(
      runId: runId ?? this.runId,
      dataKind: dataKind ?? this.dataKind,
      source: source ?? this.source,
      originalId: originalId ?? this.originalId,
      fingerprintVersion: fingerprintVersion ?? this.fingerprintVersion,
      digest: digest ?? this.digest,
      disposition: disposition ?? this.disposition,
      targetId: targetId ?? this.targetId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (runId.present) {
      map['run_id'] = Variable<String>(runId.value);
    }
    if (dataKind.present) {
      map['data_kind'] = Variable<String>(
        $RescueEntriesTable.$converterdataKind.toSql(dataKind.value),
      );
    }
    if (source.present) {
      map['source'] = Variable<String>(
        $RescueEntriesTable.$convertersource.toSql(source.value),
      );
    }
    if (originalId.present) {
      map['original_id'] = Variable<String>(originalId.value);
    }
    if (fingerprintVersion.present) {
      map['fingerprint_version'] = Variable<int>(fingerprintVersion.value);
    }
    if (digest.present) {
      map['digest'] = Variable<String>(digest.value);
    }
    if (disposition.present) {
      map['disposition'] = Variable<String>(
        $RescueEntriesTable.$converterdisposition.toSql(disposition.value),
      );
    }
    if (targetId.present) {
      map['target_id'] = Variable<String>(targetId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RescueEntriesCompanion(')
          ..write('runId: $runId, ')
          ..write('dataKind: $dataKind, ')
          ..write('source: $source, ')
          ..write('originalId: $originalId, ')
          ..write('fingerprintVersion: $fingerprintVersion, ')
          ..write('digest: $digest, ')
          ..write('disposition: $disposition, ')
          ..write('targetId: $targetId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RescueAttemptsTable extends RescueAttempts
    with TableInfo<$RescueAttemptsTable, RescueAttemptRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RescueAttemptsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<RescueAttemptState, String>
  state = GeneratedColumn<String>(
    'state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  ).withConverter<RescueAttemptState>($RescueAttemptsTable.$converterstate);
  static const VerificationMeta _committedRunIdMeta = const VerificationMeta(
    'committedRunId',
  );
  @override
  late final GeneratedColumn<String> committedRunId = GeneratedColumn<String>(
    'committed_run_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _registeredAtMicrosMeta =
      const VerificationMeta('registeredAtMicros');
  @override
  late final GeneratedColumn<int> registeredAtMicros = GeneratedColumn<int>(
    'registered_at_micros',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stateChangedAtMicrosMeta =
      const VerificationMeta('stateChangedAtMicros');
  @override
  late final GeneratedColumn<int> stateChangedAtMicros = GeneratedColumn<int>(
    'state_changed_at_micros',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _acknowledgedAtMicrosMeta =
      const VerificationMeta('acknowledgedAtMicros');
  @override
  late final GeneratedColumn<int> acknowledgedAtMicros = GeneratedColumn<int>(
    'acknowledged_at_micros',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    state,
    committedRunId,
    registeredAtMicros,
    stateChangedAtMicros,
    acknowledgedAtMicros,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'rescue_attempts';
  @override
  VerificationContext validateIntegrity(
    Insertable<RescueAttemptRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('committed_run_id')) {
      context.handle(
        _committedRunIdMeta,
        committedRunId.isAcceptableOrUnknown(
          data['committed_run_id']!,
          _committedRunIdMeta,
        ),
      );
    }
    if (data.containsKey('registered_at_micros')) {
      context.handle(
        _registeredAtMicrosMeta,
        registeredAtMicros.isAcceptableOrUnknown(
          data['registered_at_micros']!,
          _registeredAtMicrosMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_registeredAtMicrosMeta);
    }
    if (data.containsKey('state_changed_at_micros')) {
      context.handle(
        _stateChangedAtMicrosMeta,
        stateChangedAtMicros.isAcceptableOrUnknown(
          data['state_changed_at_micros']!,
          _stateChangedAtMicrosMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_stateChangedAtMicrosMeta);
    }
    if (data.containsKey('acknowledged_at_micros')) {
      context.handle(
        _acknowledgedAtMicrosMeta,
        acknowledgedAtMicros.isAcceptableOrUnknown(
          data['acknowledged_at_micros']!,
          _acknowledgedAtMicrosMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  RescueAttemptRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RescueAttemptRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      state: $RescueAttemptsTable.$converterstate.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}state'],
        )!,
      ),
      committedRunId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}committed_run_id'],
      ),
      registeredAtMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}registered_at_micros'],
      )!,
      stateChangedAtMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}state_changed_at_micros'],
      )!,
      acknowledgedAtMicros: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}acknowledged_at_micros'],
      ),
    );
  }

  @override
  $RescueAttemptsTable createAlias(String alias) {
    return $RescueAttemptsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<RescueAttemptState, String, String>
  $converterstate = const EnumNameConverter<RescueAttemptState>(
    RescueAttemptState.values,
  );
}

class RescueAttemptRow extends DataClass
    implements Insertable<RescueAttemptRow> {
  final String id;
  final RescueAttemptState state;
  final String? committedRunId;
  final int registeredAtMicros;
  final int stateChangedAtMicros;
  final int? acknowledgedAtMicros;
  const RescueAttemptRow({
    required this.id,
    required this.state,
    this.committedRunId,
    required this.registeredAtMicros,
    required this.stateChangedAtMicros,
    this.acknowledgedAtMicros,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    {
      map['state'] = Variable<String>(
        $RescueAttemptsTable.$converterstate.toSql(state),
      );
    }
    if (!nullToAbsent || committedRunId != null) {
      map['committed_run_id'] = Variable<String>(committedRunId);
    }
    map['registered_at_micros'] = Variable<int>(registeredAtMicros);
    map['state_changed_at_micros'] = Variable<int>(stateChangedAtMicros);
    if (!nullToAbsent || acknowledgedAtMicros != null) {
      map['acknowledged_at_micros'] = Variable<int>(acknowledgedAtMicros);
    }
    return map;
  }

  RescueAttemptsCompanion toCompanion(bool nullToAbsent) {
    return RescueAttemptsCompanion(
      id: Value(id),
      state: Value(state),
      committedRunId: committedRunId == null && nullToAbsent
          ? const Value.absent()
          : Value(committedRunId),
      registeredAtMicros: Value(registeredAtMicros),
      stateChangedAtMicros: Value(stateChangedAtMicros),
      acknowledgedAtMicros: acknowledgedAtMicros == null && nullToAbsent
          ? const Value.absent()
          : Value(acknowledgedAtMicros),
    );
  }

  factory RescueAttemptRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RescueAttemptRow(
      id: serializer.fromJson<String>(json['id']),
      state: $RescueAttemptsTable.$converterstate.fromJson(
        serializer.fromJson<String>(json['state']),
      ),
      committedRunId: serializer.fromJson<String?>(json['committedRunId']),
      registeredAtMicros: serializer.fromJson<int>(json['registeredAtMicros']),
      stateChangedAtMicros: serializer.fromJson<int>(
        json['stateChangedAtMicros'],
      ),
      acknowledgedAtMicros: serializer.fromJson<int?>(
        json['acknowledgedAtMicros'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'state': serializer.toJson<String>(
        $RescueAttemptsTable.$converterstate.toJson(state),
      ),
      'committedRunId': serializer.toJson<String?>(committedRunId),
      'registeredAtMicros': serializer.toJson<int>(registeredAtMicros),
      'stateChangedAtMicros': serializer.toJson<int>(stateChangedAtMicros),
      'acknowledgedAtMicros': serializer.toJson<int?>(acknowledgedAtMicros),
    };
  }

  RescueAttemptRow copyWith({
    String? id,
    RescueAttemptState? state,
    Value<String?> committedRunId = const Value.absent(),
    int? registeredAtMicros,
    int? stateChangedAtMicros,
    Value<int?> acknowledgedAtMicros = const Value.absent(),
  }) => RescueAttemptRow(
    id: id ?? this.id,
    state: state ?? this.state,
    committedRunId: committedRunId.present
        ? committedRunId.value
        : this.committedRunId,
    registeredAtMicros: registeredAtMicros ?? this.registeredAtMicros,
    stateChangedAtMicros: stateChangedAtMicros ?? this.stateChangedAtMicros,
    acknowledgedAtMicros: acknowledgedAtMicros.present
        ? acknowledgedAtMicros.value
        : this.acknowledgedAtMicros,
  );
  RescueAttemptRow copyWithCompanion(RescueAttemptsCompanion data) {
    return RescueAttemptRow(
      id: data.id.present ? data.id.value : this.id,
      state: data.state.present ? data.state.value : this.state,
      committedRunId: data.committedRunId.present
          ? data.committedRunId.value
          : this.committedRunId,
      registeredAtMicros: data.registeredAtMicros.present
          ? data.registeredAtMicros.value
          : this.registeredAtMicros,
      stateChangedAtMicros: data.stateChangedAtMicros.present
          ? data.stateChangedAtMicros.value
          : this.stateChangedAtMicros,
      acknowledgedAtMicros: data.acknowledgedAtMicros.present
          ? data.acknowledgedAtMicros.value
          : this.acknowledgedAtMicros,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RescueAttemptRow(')
          ..write('id: $id, ')
          ..write('state: $state, ')
          ..write('committedRunId: $committedRunId, ')
          ..write('registeredAtMicros: $registeredAtMicros, ')
          ..write('stateChangedAtMicros: $stateChangedAtMicros, ')
          ..write('acknowledgedAtMicros: $acknowledgedAtMicros')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    state,
    committedRunId,
    registeredAtMicros,
    stateChangedAtMicros,
    acknowledgedAtMicros,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RescueAttemptRow &&
          other.id == this.id &&
          other.state == this.state &&
          other.committedRunId == this.committedRunId &&
          other.registeredAtMicros == this.registeredAtMicros &&
          other.stateChangedAtMicros == this.stateChangedAtMicros &&
          other.acknowledgedAtMicros == this.acknowledgedAtMicros);
}

class RescueAttemptsCompanion extends UpdateCompanion<RescueAttemptRow> {
  final Value<String> id;
  final Value<RescueAttemptState> state;
  final Value<String?> committedRunId;
  final Value<int> registeredAtMicros;
  final Value<int> stateChangedAtMicros;
  final Value<int?> acknowledgedAtMicros;
  final Value<int> rowid;
  const RescueAttemptsCompanion({
    this.id = const Value.absent(),
    this.state = const Value.absent(),
    this.committedRunId = const Value.absent(),
    this.registeredAtMicros = const Value.absent(),
    this.stateChangedAtMicros = const Value.absent(),
    this.acknowledgedAtMicros = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RescueAttemptsCompanion.insert({
    required String id,
    required RescueAttemptState state,
    this.committedRunId = const Value.absent(),
    required int registeredAtMicros,
    required int stateChangedAtMicros,
    this.acknowledgedAtMicros = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       state = Value(state),
       registeredAtMicros = Value(registeredAtMicros),
       stateChangedAtMicros = Value(stateChangedAtMicros);
  static Insertable<RescueAttemptRow> custom({
    Expression<String>? id,
    Expression<String>? state,
    Expression<String>? committedRunId,
    Expression<int>? registeredAtMicros,
    Expression<int>? stateChangedAtMicros,
    Expression<int>? acknowledgedAtMicros,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (state != null) 'state': state,
      if (committedRunId != null) 'committed_run_id': committedRunId,
      if (registeredAtMicros != null)
        'registered_at_micros': registeredAtMicros,
      if (stateChangedAtMicros != null)
        'state_changed_at_micros': stateChangedAtMicros,
      if (acknowledgedAtMicros != null)
        'acknowledged_at_micros': acknowledgedAtMicros,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RescueAttemptsCompanion copyWith({
    Value<String>? id,
    Value<RescueAttemptState>? state,
    Value<String?>? committedRunId,
    Value<int>? registeredAtMicros,
    Value<int>? stateChangedAtMicros,
    Value<int?>? acknowledgedAtMicros,
    Value<int>? rowid,
  }) {
    return RescueAttemptsCompanion(
      id: id ?? this.id,
      state: state ?? this.state,
      committedRunId: committedRunId ?? this.committedRunId,
      registeredAtMicros: registeredAtMicros ?? this.registeredAtMicros,
      stateChangedAtMicros: stateChangedAtMicros ?? this.stateChangedAtMicros,
      acknowledgedAtMicros: acknowledgedAtMicros ?? this.acknowledgedAtMicros,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (state.present) {
      map['state'] = Variable<String>(
        $RescueAttemptsTable.$converterstate.toSql(state.value),
      );
    }
    if (committedRunId.present) {
      map['committed_run_id'] = Variable<String>(committedRunId.value);
    }
    if (registeredAtMicros.present) {
      map['registered_at_micros'] = Variable<int>(registeredAtMicros.value);
    }
    if (stateChangedAtMicros.present) {
      map['state_changed_at_micros'] = Variable<int>(
        stateChangedAtMicros.value,
      );
    }
    if (acknowledgedAtMicros.present) {
      map['acknowledged_at_micros'] = Variable<int>(acknowledgedAtMicros.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RescueAttemptsCompanion(')
          ..write('id: $id, ')
          ..write('state: $state, ')
          ..write('committedRunId: $committedRunId, ')
          ..write('registeredAtMicros: $registeredAtMicros, ')
          ..write('stateChangedAtMicros: $stateChangedAtMicros, ')
          ..write('acknowledgedAtMicros: $acknowledgedAtMicros, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$ArticleDatabase extends GeneratedDatabase {
  _$ArticleDatabase(QueryExecutor e) : super(e);
  $ArticleDatabaseManager get managers => $ArticleDatabaseManager(this);
  late final $DraftsTable drafts = $DraftsTable(this);
  late final $CustomTemplatesTable customTemplates = $CustomTemplatesTable(
    this,
  );
  late final $MigrationReceiptsTable migrationReceipts =
      $MigrationReceiptsTable(this);
  late final $RescueRunsTable rescueRuns = $RescueRunsTable(this);
  late final $RescueEntriesTable rescueEntries = $RescueEntriesTable(this);
  late final $RescueAttemptsTable rescueAttempts = $RescueAttemptsTable(this);
  late final Index rescueInitialRun = Index(
    'rescue_initial_run',
    'CREATE UNIQUE INDEX rescue_initial_run ON rescue_runs (kind) WHERE kind = \'initial\'',
  );
  late final Index rescueAdoptedSource = Index(
    'rescue_adopted_source',
    'CREATE UNIQUE INDEX rescue_adopted_source ON rescue_entries (data_kind, source, original_id, fingerprint_version, digest) WHERE disposition <> \'excluded\'',
  );
  late final Index rescueOrigin = Index(
    'rescue_origin',
    'CREATE INDEX rescue_origin ON rescue_entries (data_kind, original_id, fingerprint_version, digest)',
  );
  late final Index rescueTarget = Index(
    'rescue_target',
    'CREATE INDEX rescue_target ON rescue_entries (data_kind, target_id)',
  );
  late final Index rescueAttemptOutstanding = Index(
    'rescue_attempt_outstanding',
    'CREATE UNIQUE INDEX rescue_attempt_outstanding ON rescue_attempts ((1)) WHERE state = \'pending\' OR(state = \'committed\' AND acknowledged_at_micros IS NULL)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    drafts,
    customTemplates,
    migrationReceipts,
    rescueRuns,
    rescueEntries,
    rescueAttempts,
    rescueInitialRun,
    rescueAdoptedSource,
    rescueOrigin,
    rescueTarget,
    rescueAttemptOutstanding,
  ];
}

typedef $$DraftsTableCreateCompanionBuilder = DraftsCompanion Function({
  required String id,
  required String title,
  required String articleType,
  required String questions,
  required String answers,
  required String tags,
  required int updatedAt,
  required String status,
  Value<int?> deletedAt,
  Value<int> rowid,
});
typedef $$DraftsTableUpdateCompanionBuilder = DraftsCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<String> articleType,
  Value<String> questions,
  Value<String> answers,
  Value<String> tags,
  Value<int> updatedAt,
  Value<String> status,
  Value<int?> deletedAt,
  Value<int> rowid,
});

class $$DraftsTableFilterComposer
    extends Composer<_$ArticleDatabase, $DraftsTable> {
  $$DraftsTableFilterComposer({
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

  ColumnFilters<String> get articleType => $composableBuilder(
    column: $table.articleType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get questions => $composableBuilder(
    column: $table.questions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get answers => $composableBuilder(
    column: $table.answers,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DraftsTableOrderingComposer
    extends Composer<_$ArticleDatabase, $DraftsTable> {
  $$DraftsTableOrderingComposer({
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

  ColumnOrderings<String> get articleType => $composableBuilder(
    column: $table.articleType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get questions => $composableBuilder(
    column: $table.questions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get answers => $composableBuilder(
    column: $table.answers,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DraftsTableAnnotationComposer
    extends Composer<_$ArticleDatabase, $DraftsTable> {
  $$DraftsTableAnnotationComposer({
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

  GeneratedColumn<String> get articleType => $composableBuilder(
    column: $table.articleType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get questions =>
      $composableBuilder(column: $table.questions, builder: (column) => column);

  GeneratedColumn<String> get answers =>
      $composableBuilder(column: $table.answers, builder: (column) => column);

  GeneratedColumn<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$DraftsTableTableManager
    extends
        RootTableManager<
          _$ArticleDatabase,
          $DraftsTable,
          DraftRow,
          $$DraftsTableFilterComposer,
          $$DraftsTableOrderingComposer,
          $$DraftsTableAnnotationComposer,
          $$DraftsTableCreateCompanionBuilder,
          $$DraftsTableUpdateCompanionBuilder,
          (DraftRow, BaseReferences<_$ArticleDatabase, $DraftsTable, DraftRow>),
          DraftRow,
          PrefetchHooks Function()
        > {
  $$DraftsTableTableManager(_$ArticleDatabase db, $DraftsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DraftsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DraftsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DraftsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> articleType = const Value.absent(),
                Value<String> questions = const Value.absent(),
                Value<String> answers = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DraftsCompanion(
                id: id,
                title: title,
                articleType: articleType,
                questions: questions,
                answers: answers,
                tags: tags,
                updatedAt: updatedAt,
                status: status,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required String articleType,
                required String questions,
                required String answers,
                required String tags,
                required int updatedAt,
                required String status,
                Value<int?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DraftsCompanion.insert(
                id: id,
                title: title,
                articleType: articleType,
                questions: questions,
                answers: answers,
                tags: tags,
                updatedAt: updatedAt,
                status: status,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DraftsTable, DraftRow>(table),
                  BaseReferences<_$ArticleDatabase, $DraftsTable, DraftRow>(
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

typedef $$DraftsTableProcessedTableManager =
    ProcessedTableManager<
      _$ArticleDatabase,
      $DraftsTable,
      DraftRow,
      $$DraftsTableFilterComposer,
      $$DraftsTableOrderingComposer,
      $$DraftsTableAnnotationComposer,
      $$DraftsTableCreateCompanionBuilder,
      $$DraftsTableUpdateCompanionBuilder,
      (DraftRow, BaseReferences<_$ArticleDatabase, $DraftsTable, DraftRow>),
      DraftRow,
      PrefetchHooks Function()
    >;
typedef $$CustomTemplatesTableCreateCompanionBuilder =
    CustomTemplatesCompanion Function({
      required String id,
      required String name,
      required String questions,
      required String iconName,
      required int position,
      Value<int> rowid,
    });
typedef $$CustomTemplatesTableUpdateCompanionBuilder =
    CustomTemplatesCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> questions,
      Value<String> iconName,
      Value<int> position,
      Value<int> rowid,
    });

class $$CustomTemplatesTableFilterComposer
    extends Composer<_$ArticleDatabase, $CustomTemplatesTable> {
  $$CustomTemplatesTableFilterComposer({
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

  ColumnFilters<String> get questions => $composableBuilder(
    column: $table.questions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconName => $composableBuilder(
    column: $table.iconName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CustomTemplatesTableOrderingComposer
    extends Composer<_$ArticleDatabase, $CustomTemplatesTable> {
  $$CustomTemplatesTableOrderingComposer({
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

  ColumnOrderings<String> get questions => $composableBuilder(
    column: $table.questions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconName => $composableBuilder(
    column: $table.iconName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CustomTemplatesTableAnnotationComposer
    extends Composer<_$ArticleDatabase, $CustomTemplatesTable> {
  $$CustomTemplatesTableAnnotationComposer({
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

  GeneratedColumn<String> get questions =>
      $composableBuilder(column: $table.questions, builder: (column) => column);

  GeneratedColumn<String> get iconName =>
      $composableBuilder(column: $table.iconName, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);
}

class $$CustomTemplatesTableTableManager
    extends
        RootTableManager<
          _$ArticleDatabase,
          $CustomTemplatesTable,
          TemplateRow,
          $$CustomTemplatesTableFilterComposer,
          $$CustomTemplatesTableOrderingComposer,
          $$CustomTemplatesTableAnnotationComposer,
          $$CustomTemplatesTableCreateCompanionBuilder,
          $$CustomTemplatesTableUpdateCompanionBuilder,
          (
            TemplateRow,
            BaseReferences<
              _$ArticleDatabase,
              $CustomTemplatesTable,
              TemplateRow
            >,
          ),
          TemplateRow,
          PrefetchHooks Function()
        > {
  $$CustomTemplatesTableTableManager(
    _$ArticleDatabase db,
    $CustomTemplatesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CustomTemplatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CustomTemplatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CustomTemplatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> questions = const Value.absent(),
                Value<String> iconName = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CustomTemplatesCompanion(
                id: id,
                name: name,
                questions: questions,
                iconName: iconName,
                position: position,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String questions,
                required String iconName,
                required int position,
                Value<int> rowid = const Value.absent(),
              }) => CustomTemplatesCompanion.insert(
                id: id,
                name: name,
                questions: questions,
                iconName: iconName,
                position: position,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CustomTemplatesTable, TemplateRow>(table),
                  BaseReferences<
                    _$ArticleDatabase,
                    $CustomTemplatesTable,
                    TemplateRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CustomTemplatesTableProcessedTableManager =
    ProcessedTableManager<
      _$ArticleDatabase,
      $CustomTemplatesTable,
      TemplateRow,
      $$CustomTemplatesTableFilterComposer,
      $$CustomTemplatesTableOrderingComposer,
      $$CustomTemplatesTableAnnotationComposer,
      $$CustomTemplatesTableCreateCompanionBuilder,
      $$CustomTemplatesTableUpdateCompanionBuilder,
      (
        TemplateRow,
        BaseReferences<_$ArticleDatabase, $CustomTemplatesTable, TemplateRow>,
      ),
      TemplateRow,
      PrefetchHooks Function()
    >;
typedef $$MigrationReceiptsTableCreateCompanionBuilder =
    MigrationReceiptsCompanion Function({required String id, Value<int> rowid});
typedef $$MigrationReceiptsTableUpdateCompanionBuilder =
    MigrationReceiptsCompanion Function({Value<String> id, Value<int> rowid});

class $$MigrationReceiptsTableFilterComposer
    extends Composer<_$ArticleDatabase, $MigrationReceiptsTable> {
  $$MigrationReceiptsTableFilterComposer({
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
}

class $$MigrationReceiptsTableOrderingComposer
    extends Composer<_$ArticleDatabase, $MigrationReceiptsTable> {
  $$MigrationReceiptsTableOrderingComposer({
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
}

class $$MigrationReceiptsTableAnnotationComposer
    extends Composer<_$ArticleDatabase, $MigrationReceiptsTable> {
  $$MigrationReceiptsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);
}

class $$MigrationReceiptsTableTableManager
    extends
        RootTableManager<
          _$ArticleDatabase,
          $MigrationReceiptsTable,
          MigrationReceipt,
          $$MigrationReceiptsTableFilterComposer,
          $$MigrationReceiptsTableOrderingComposer,
          $$MigrationReceiptsTableAnnotationComposer,
          $$MigrationReceiptsTableCreateCompanionBuilder,
          $$MigrationReceiptsTableUpdateCompanionBuilder,
          (
            MigrationReceipt,
            BaseReferences<
              _$ArticleDatabase,
              $MigrationReceiptsTable,
              MigrationReceipt
            >,
          ),
          MigrationReceipt,
          PrefetchHooks Function()
        > {
  $$MigrationReceiptsTableTableManager(
    _$ArticleDatabase db,
    $MigrationReceiptsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MigrationReceiptsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MigrationReceiptsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MigrationReceiptsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => MigrationReceiptsCompanion(id: id, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            Value<int> rowid = const Value.absent(),
          }) => MigrationReceiptsCompanion.insert(id: id, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MigrationReceiptsTable, MigrationReceipt>(table),
                  BaseReferences<
                    _$ArticleDatabase,
                    $MigrationReceiptsTable,
                    MigrationReceipt
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MigrationReceiptsTableProcessedTableManager =
    ProcessedTableManager<
      _$ArticleDatabase,
      $MigrationReceiptsTable,
      MigrationReceipt,
      $$MigrationReceiptsTableFilterComposer,
      $$MigrationReceiptsTableOrderingComposer,
      $$MigrationReceiptsTableAnnotationComposer,
      $$MigrationReceiptsTableCreateCompanionBuilder,
      $$MigrationReceiptsTableUpdateCompanionBuilder,
      (
        MigrationReceipt,
        BaseReferences<
          _$ArticleDatabase,
          $MigrationReceiptsTable,
          MigrationReceipt
        >,
      ),
      MigrationReceipt,
      PrefetchHooks Function()
    >;
typedef $$RescueRunsTableCreateCompanionBuilder = RescueRunsCompanion Function({
  required String id,
  required RescueRunKind kind,
  required RescueCompletion completion,
  required bool hadCorruption,
  required int recordedAtMicros,
  Value<int> rowid,
});
typedef $$RescueRunsTableUpdateCompanionBuilder = RescueRunsCompanion Function({
  Value<String> id,
  Value<RescueRunKind> kind,
  Value<RescueCompletion> completion,
  Value<bool> hadCorruption,
  Value<int> recordedAtMicros,
  Value<int> rowid,
});

final class $$RescueRunsTableReferences
    extends BaseReferences<_$ArticleDatabase, $RescueRunsTable, RescueRunRow> {
  $$RescueRunsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$RescueEntriesTable, List<RescueEntryRow>>
  _rescueEntriesRefsTable(_$ArticleDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.rescueEntries,
        aliasName: 'rescue_runs__id__rescue_entries__run_id',
      );

  $$RescueEntriesTableProcessedTableManager get rescueEntriesRefs {
    final manager = $$RescueEntriesTableTableManager(
      $_db,
      $_db.rescueEntries,
    ).filter((f) => f.runId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_rescueEntriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$RescueRunsTableFilterComposer
    extends Composer<_$ArticleDatabase, $RescueRunsTable> {
  $$RescueRunsTableFilterComposer({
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

  ColumnWithTypeConverterFilters<RescueRunKind, RescueRunKind, String>
  get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<RescueCompletion, RescueCompletion, String>
  get completion => $composableBuilder(
    column: $table.completion,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<bool> get hadCorruption => $composableBuilder(
    column: $table.hadCorruption,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get recordedAtMicros => $composableBuilder(
    column: $table.recordedAtMicros,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> rescueEntriesRefs(
    Expression<bool> Function($$RescueEntriesTableFilterComposer f) f,
  ) {
    final $$RescueEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.rescueEntries,
      getReferencedColumn: (t) => t.runId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RescueEntriesTableFilterComposer(
            $db: $db,
            $table: $db.rescueEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RescueRunsTableOrderingComposer
    extends Composer<_$ArticleDatabase, $RescueRunsTable> {
  $$RescueRunsTableOrderingComposer({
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

  ColumnOrderings<String> get completion => $composableBuilder(
    column: $table.completion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hadCorruption => $composableBuilder(
    column: $table.hadCorruption,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get recordedAtMicros => $composableBuilder(
    column: $table.recordedAtMicros,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RescueRunsTableAnnotationComposer
    extends Composer<_$ArticleDatabase, $RescueRunsTable> {
  $$RescueRunsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumnWithTypeConverter<RescueRunKind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumnWithTypeConverter<RescueCompletion, String> get completion =>
      $composableBuilder(
        column: $table.completion,
        builder: (column) => column,
      );

  GeneratedColumn<bool> get hadCorruption => $composableBuilder(
    column: $table.hadCorruption,
    builder: (column) => column,
  );

  GeneratedColumn<int> get recordedAtMicros => $composableBuilder(
    column: $table.recordedAtMicros,
    builder: (column) => column,
  );

  Expression<T> rescueEntriesRefs<T extends Object>(
    Expression<T> Function($$RescueEntriesTableAnnotationComposer a) f,
  ) {
    final $$RescueEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.rescueEntries,
      getReferencedColumn: (t) => t.runId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RescueEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.rescueEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RescueRunsTableTableManager
    extends
        RootTableManager<
          _$ArticleDatabase,
          $RescueRunsTable,
          RescueRunRow,
          $$RescueRunsTableFilterComposer,
          $$RescueRunsTableOrderingComposer,
          $$RescueRunsTableAnnotationComposer,
          $$RescueRunsTableCreateCompanionBuilder,
          $$RescueRunsTableUpdateCompanionBuilder,
          (RescueRunRow, $$RescueRunsTableReferences),
          RescueRunRow,
          PrefetchHooks Function({bool rescueEntriesRefs})
        > {
  $$RescueRunsTableTableManager(_$ArticleDatabase db, $RescueRunsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RescueRunsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RescueRunsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RescueRunsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<RescueRunKind> kind = const Value.absent(),
                Value<RescueCompletion> completion = const Value.absent(),
                Value<bool> hadCorruption = const Value.absent(),
                Value<int> recordedAtMicros = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RescueRunsCompanion(
                id: id,
                kind: kind,
                completion: completion,
                hadCorruption: hadCorruption,
                recordedAtMicros: recordedAtMicros,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required RescueRunKind kind,
                required RescueCompletion completion,
                required bool hadCorruption,
                required int recordedAtMicros,
                Value<int> rowid = const Value.absent(),
              }) => RescueRunsCompanion.insert(
                id: id,
                kind: kind,
                completion: completion,
                hadCorruption: hadCorruption,
                recordedAtMicros: recordedAtMicros,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RescueRunsTable, RescueRunRow>(table),
                  $$RescueRunsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({rescueEntriesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (rescueEntriesRefs) db.rescueEntries,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (rescueEntriesRefs)
                    await $_getPrefetchedDataByColumns<
                      RescueRunRow,
                      $RescueRunsTable,
                      RescueEntryRow,
                      $RescueEntriesTable
                    >(
                      currentTable: table,
                      referencedTable: $$RescueRunsTableReferences
                          ._rescueEntriesRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$RescueRunsTableReferences(
                            db,
                            table,
                            p0,
                          ).rescueEntriesRefs,
                      currentColumn: 'id',
                      referencedColumn: 'run_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$RescueRunsTableProcessedTableManager =
    ProcessedTableManager<
      _$ArticleDatabase,
      $RescueRunsTable,
      RescueRunRow,
      $$RescueRunsTableFilterComposer,
      $$RescueRunsTableOrderingComposer,
      $$RescueRunsTableAnnotationComposer,
      $$RescueRunsTableCreateCompanionBuilder,
      $$RescueRunsTableUpdateCompanionBuilder,
      (RescueRunRow, $$RescueRunsTableReferences),
      RescueRunRow,
      PrefetchHooks Function({bool rescueEntriesRefs})
    >;
typedef $$RescueEntriesTableCreateCompanionBuilder =
    RescueEntriesCompanion Function({
      required String runId,
      required RescueDataKind dataKind,
      required RescueSource source,
      required String originalId,
      required int fingerprintVersion,
      required String digest,
      required RescueDisposition disposition,
      Value<String?> targetId,
      Value<int> rowid,
    });
typedef $$RescueEntriesTableUpdateCompanionBuilder =
    RescueEntriesCompanion Function({
      Value<String> runId,
      Value<RescueDataKind> dataKind,
      Value<RescueSource> source,
      Value<String> originalId,
      Value<int> fingerprintVersion,
      Value<String> digest,
      Value<RescueDisposition> disposition,
      Value<String?> targetId,
      Value<int> rowid,
    });

final class $$RescueEntriesTableReferences
    extends
        BaseReferences<_$ArticleDatabase, $RescueEntriesTable, RescueEntryRow> {
  $$RescueEntriesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $RescueRunsTable _runIdTable(_$ArticleDatabase db) =>
      db.rescueRuns.createAlias('rescue_entries__run_id__rescue_runs__id');

  $$RescueRunsTableProcessedTableManager get runId {
    final $_column = $_itemColumn<String>('run_id')!;

    final manager = $$RescueRunsTableTableManager(
      $_db,
      $_db.rescueRuns,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_runIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$RescueEntriesTableFilterComposer
    extends Composer<_$ArticleDatabase, $RescueEntriesTable> {
  $$RescueEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnWithTypeConverterFilters<RescueDataKind, RescueDataKind, String>
  get dataKind => $composableBuilder(
    column: $table.dataKind,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<RescueSource, RescueSource, String>
  get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fingerprintVersion => $composableBuilder(
    column: $table.fingerprintVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get digest => $composableBuilder(
    column: $table.digest,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<RescueDisposition, RescueDisposition, String>
  get disposition => $composableBuilder(
    column: $table.disposition,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get targetId => $composableBuilder(
    column: $table.targetId,
    builder: (column) => ColumnFilters(column),
  );

  $$RescueRunsTableFilterComposer get runId {
    final $$RescueRunsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.runId,
      referencedTable: $db.rescueRuns,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RescueRunsTableFilterComposer(
            $db: $db,
            $table: $db.rescueRuns,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RescueEntriesTableOrderingComposer
    extends Composer<_$ArticleDatabase, $RescueEntriesTable> {
  $$RescueEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get dataKind => $composableBuilder(
    column: $table.dataKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fingerprintVersion => $composableBuilder(
    column: $table.fingerprintVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get digest => $composableBuilder(
    column: $table.digest,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get disposition => $composableBuilder(
    column: $table.disposition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetId => $composableBuilder(
    column: $table.targetId,
    builder: (column) => ColumnOrderings(column),
  );

  $$RescueRunsTableOrderingComposer get runId {
    final $$RescueRunsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.runId,
      referencedTable: $db.rescueRuns,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RescueRunsTableOrderingComposer(
            $db: $db,
            $table: $db.rescueRuns,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RescueEntriesTableAnnotationComposer
    extends Composer<_$ArticleDatabase, $RescueEntriesTable> {
  $$RescueEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumnWithTypeConverter<RescueDataKind, String> get dataKind =>
      $composableBuilder(column: $table.dataKind, builder: (column) => column);

  GeneratedColumnWithTypeConverter<RescueSource, String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get originalId => $composableBuilder(
    column: $table.originalId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get fingerprintVersion => $composableBuilder(
    column: $table.fingerprintVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get digest =>
      $composableBuilder(column: $table.digest, builder: (column) => column);

  GeneratedColumnWithTypeConverter<RescueDisposition, String> get disposition =>
      $composableBuilder(
        column: $table.disposition,
        builder: (column) => column,
      );

  GeneratedColumn<String> get targetId =>
      $composableBuilder(column: $table.targetId, builder: (column) => column);

  $$RescueRunsTableAnnotationComposer get runId {
    final $$RescueRunsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.runId,
      referencedTable: $db.rescueRuns,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$RescueRunsTableAnnotationComposer(
            $db: $db,
            $table: $db.rescueRuns,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RescueEntriesTableTableManager
    extends
        RootTableManager<
          _$ArticleDatabase,
          $RescueEntriesTable,
          RescueEntryRow,
          $$RescueEntriesTableFilterComposer,
          $$RescueEntriesTableOrderingComposer,
          $$RescueEntriesTableAnnotationComposer,
          $$RescueEntriesTableCreateCompanionBuilder,
          $$RescueEntriesTableUpdateCompanionBuilder,
          (RescueEntryRow, $$RescueEntriesTableReferences),
          RescueEntryRow,
          PrefetchHooks Function({bool runId})
        > {
  $$RescueEntriesTableTableManager(
    _$ArticleDatabase db,
    $RescueEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RescueEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RescueEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RescueEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> runId = const Value.absent(),
                Value<RescueDataKind> dataKind = const Value.absent(),
                Value<RescueSource> source = const Value.absent(),
                Value<String> originalId = const Value.absent(),
                Value<int> fingerprintVersion = const Value.absent(),
                Value<String> digest = const Value.absent(),
                Value<RescueDisposition> disposition = const Value.absent(),
                Value<String?> targetId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RescueEntriesCompanion(
                runId: runId,
                dataKind: dataKind,
                source: source,
                originalId: originalId,
                fingerprintVersion: fingerprintVersion,
                digest: digest,
                disposition: disposition,
                targetId: targetId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String runId,
                required RescueDataKind dataKind,
                required RescueSource source,
                required String originalId,
                required int fingerprintVersion,
                required String digest,
                required RescueDisposition disposition,
                Value<String?> targetId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RescueEntriesCompanion.insert(
                runId: runId,
                dataKind: dataKind,
                source: source,
                originalId: originalId,
                fingerprintVersion: fingerprintVersion,
                digest: digest,
                disposition: disposition,
                targetId: targetId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RescueEntriesTable, RescueEntryRow>(table),
                  $$RescueEntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({runId = false}) {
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
                    if (runId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.runId,
                        referencedTable: $$RescueEntriesTableReferences
                            ._runIdTable(db),
                        referencedColumn: $$RescueEntriesTableReferences
                            ._runIdTable(db)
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

typedef $$RescueEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$ArticleDatabase,
      $RescueEntriesTable,
      RescueEntryRow,
      $$RescueEntriesTableFilterComposer,
      $$RescueEntriesTableOrderingComposer,
      $$RescueEntriesTableAnnotationComposer,
      $$RescueEntriesTableCreateCompanionBuilder,
      $$RescueEntriesTableUpdateCompanionBuilder,
      (RescueEntryRow, $$RescueEntriesTableReferences),
      RescueEntryRow,
      PrefetchHooks Function({bool runId})
    >;
typedef $$RescueAttemptsTableCreateCompanionBuilder =
    RescueAttemptsCompanion Function({
      required String id,
      required RescueAttemptState state,
      Value<String?> committedRunId,
      required int registeredAtMicros,
      required int stateChangedAtMicros,
      Value<int?> acknowledgedAtMicros,
      Value<int> rowid,
    });
typedef $$RescueAttemptsTableUpdateCompanionBuilder =
    RescueAttemptsCompanion Function({
      Value<String> id,
      Value<RescueAttemptState> state,
      Value<String?> committedRunId,
      Value<int> registeredAtMicros,
      Value<int> stateChangedAtMicros,
      Value<int?> acknowledgedAtMicros,
      Value<int> rowid,
    });

class $$RescueAttemptsTableFilterComposer
    extends Composer<_$ArticleDatabase, $RescueAttemptsTable> {
  $$RescueAttemptsTableFilterComposer({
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

  ColumnWithTypeConverterFilters<RescueAttemptState, RescueAttemptState, String>
  get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<String> get committedRunId => $composableBuilder(
    column: $table.committedRunId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get registeredAtMicros => $composableBuilder(
    column: $table.registeredAtMicros,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stateChangedAtMicros => $composableBuilder(
    column: $table.stateChangedAtMicros,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get acknowledgedAtMicros => $composableBuilder(
    column: $table.acknowledgedAtMicros,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RescueAttemptsTableOrderingComposer
    extends Composer<_$ArticleDatabase, $RescueAttemptsTable> {
  $$RescueAttemptsTableOrderingComposer({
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

  ColumnOrderings<String> get state => $composableBuilder(
    column: $table.state,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get committedRunId => $composableBuilder(
    column: $table.committedRunId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get registeredAtMicros => $composableBuilder(
    column: $table.registeredAtMicros,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stateChangedAtMicros => $composableBuilder(
    column: $table.stateChangedAtMicros,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get acknowledgedAtMicros => $composableBuilder(
    column: $table.acknowledgedAtMicros,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RescueAttemptsTableAnnotationComposer
    extends Composer<_$ArticleDatabase, $RescueAttemptsTable> {
  $$RescueAttemptsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumnWithTypeConverter<RescueAttemptState, String> get state =>
      $composableBuilder(column: $table.state, builder: (column) => column);

  GeneratedColumn<String> get committedRunId => $composableBuilder(
    column: $table.committedRunId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get registeredAtMicros => $composableBuilder(
    column: $table.registeredAtMicros,
    builder: (column) => column,
  );

  GeneratedColumn<int> get stateChangedAtMicros => $composableBuilder(
    column: $table.stateChangedAtMicros,
    builder: (column) => column,
  );

  GeneratedColumn<int> get acknowledgedAtMicros => $composableBuilder(
    column: $table.acknowledgedAtMicros,
    builder: (column) => column,
  );
}

class $$RescueAttemptsTableTableManager
    extends
        RootTableManager<
          _$ArticleDatabase,
          $RescueAttemptsTable,
          RescueAttemptRow,
          $$RescueAttemptsTableFilterComposer,
          $$RescueAttemptsTableOrderingComposer,
          $$RescueAttemptsTableAnnotationComposer,
          $$RescueAttemptsTableCreateCompanionBuilder,
          $$RescueAttemptsTableUpdateCompanionBuilder,
          (
            RescueAttemptRow,
            BaseReferences<
              _$ArticleDatabase,
              $RescueAttemptsTable,
              RescueAttemptRow
            >,
          ),
          RescueAttemptRow,
          PrefetchHooks Function()
        > {
  $$RescueAttemptsTableTableManager(
    _$ArticleDatabase db,
    $RescueAttemptsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RescueAttemptsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RescueAttemptsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RescueAttemptsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<RescueAttemptState> state = const Value.absent(),
                Value<String?> committedRunId = const Value.absent(),
                Value<int> registeredAtMicros = const Value.absent(),
                Value<int> stateChangedAtMicros = const Value.absent(),
                Value<int?> acknowledgedAtMicros = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RescueAttemptsCompanion(
                id: id,
                state: state,
                committedRunId: committedRunId,
                registeredAtMicros: registeredAtMicros,
                stateChangedAtMicros: stateChangedAtMicros,
                acknowledgedAtMicros: acknowledgedAtMicros,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required RescueAttemptState state,
                Value<String?> committedRunId = const Value.absent(),
                required int registeredAtMicros,
                required int stateChangedAtMicros,
                Value<int?> acknowledgedAtMicros = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RescueAttemptsCompanion.insert(
                id: id,
                state: state,
                committedRunId: committedRunId,
                registeredAtMicros: registeredAtMicros,
                stateChangedAtMicros: stateChangedAtMicros,
                acknowledgedAtMicros: acknowledgedAtMicros,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RescueAttemptsTable, RescueAttemptRow>(table),
                  BaseReferences<
                    _$ArticleDatabase,
                    $RescueAttemptsTable,
                    RescueAttemptRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RescueAttemptsTableProcessedTableManager =
    ProcessedTableManager<
      _$ArticleDatabase,
      $RescueAttemptsTable,
      RescueAttemptRow,
      $$RescueAttemptsTableFilterComposer,
      $$RescueAttemptsTableOrderingComposer,
      $$RescueAttemptsTableAnnotationComposer,
      $$RescueAttemptsTableCreateCompanionBuilder,
      $$RescueAttemptsTableUpdateCompanionBuilder,
      (
        RescueAttemptRow,
        BaseReferences<
          _$ArticleDatabase,
          $RescueAttemptsTable,
          RescueAttemptRow
        >,
      ),
      RescueAttemptRow,
      PrefetchHooks Function()
    >;

class $ArticleDatabaseManager {
  final _$ArticleDatabase _db;
  $ArticleDatabaseManager(this._db);
  $$DraftsTableTableManager get drafts =>
      $$DraftsTableTableManager(_db, _db.drafts);
  $$CustomTemplatesTableTableManager get customTemplates =>
      $$CustomTemplatesTableTableManager(_db, _db.customTemplates);
  $$MigrationReceiptsTableTableManager get migrationReceipts =>
      $$MigrationReceiptsTableTableManager(_db, _db.migrationReceipts);
  $$RescueRunsTableTableManager get rescueRuns =>
      $$RescueRunsTableTableManager(_db, _db.rescueRuns);
  $$RescueEntriesTableTableManager get rescueEntries =>
      $$RescueEntriesTableTableManager(_db, _db.rescueEntries);
  $$RescueAttemptsTableTableManager get rescueAttempts =>
      $$RescueAttemptsTableTableManager(_db, _db.rescueAttempts);
}
