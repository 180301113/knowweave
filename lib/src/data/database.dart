import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

@DataClassName('DomainRow')
class Domains extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TopicRow')
class Topics extends Table {
  TextColumn get id => text()();
  TextColumn get domainId => text().references(Domains, #id)();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('EntryRow')
class Entries extends Table {
  TextColumn get id => text()();
  TextColumn get domainId => text().references(Domains, #id)();
  TextColumn get topicId => text().nullable().references(Topics, #id)();
  TextColumn get title => text()();
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// JSON encoded list of `{"url": "...", "label": "..."}` objects.
  TextColumn get sourceUrls => text().withDefault(const Constant('[]'))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TagRow')
class Tags extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().unique()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('EntryTagRow')
class EntryTags extends Table {
  TextColumn get entryId => text().references(Entries, #id)();
  TextColumn get tagId => text().references(Tags, #id)();

  @override
  Set<Column> get primaryKey => {entryId, tagId};
}

@DataClassName('EntryLinkRow')
class EntryLinks extends Table {
  TextColumn get fromId => text().references(Entries, #id)();
  TextColumn get toId => text().references(Entries, #id)();

  @override
  Set<Column> get primaryKey => {fromId, toId};
}

@DataClassName('AttachmentRow')
class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get entryId => text().references(Entries, #id)();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text().withDefault(const Constant('image/png'))();
  TextColumn get relativePath => text()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DriftDatabase(
  tables: [
    Domains,
    Topics,
    Entries,
    Tags,
    EntryTags,
    EntryLinks,
    Attachments,
    Settings,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 1;
}

/// Opens the on-device SQLite database next to the attachments directory.
/// No network access involved.
AppDatabase openAppDatabase() => AppDatabase(
  driftDatabase(
    name: 'knowhub',
    native: DriftNativeOptions(
      databaseDirectory: getApplicationSupportDirectory,
    ),
  ),
);
