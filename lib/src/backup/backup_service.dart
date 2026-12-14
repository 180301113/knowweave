import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../data/library_repository.dart';
import '../data/models.dart';
import 'backup_models.dart';
import 'merge_planner.dart';

enum ImportMode { merge, overwrite }

/// Reads and writes `.khub` packages (a zip with `data.json` + attachments).
class BackupService {
  BackupService(this.repo) : _uuid = const Uuid();

  final LibraryRepository repo;
  final Uuid _uuid;

  AppDatabase get _db => repo.db;

  // ---------------------------------------------------------------------------
  // Export
  // ---------------------------------------------------------------------------

  Future<BackupData> snapshot() async {
    final domainRows = await _db.select(_db.domains).get();
    final topicRows = await _db.select(_db.topics).get();
    final entryRows = await _db.select(_db.entries).get();
    final tagRows = await _db.select(_db.tags).get();
    final entryTagRows = await _db.select(_db.entryTags).get();
    final attachmentRows = await _db.select(_db.attachments).get();
    final linkRows = await _db.select(_db.entryLinks).get();
    final settingRows = await _db.select(_db.settings).get();

    final tagNames = {for (final tag in tagRows) tag.id: tag.name};
    final tagsByEntry = <String, List<String>>{};
    for (final relation in entryTagRows) {
      final name = tagNames[relation.tagId];
      if (name != null) {
        tagsByEntry.putIfAbsent(relation.entryId, () => []).add(name);
      }
    }
    final attachmentsByEntry = <String, List<BackupAttachment>>{};
    for (final attachment in attachmentRows) {
      attachmentsByEntry
          .putIfAbsent(attachment.entryId, () => [])
          .add(
            BackupAttachment(
              id: attachment.id,
              entryId: attachment.entryId,
              fileName: attachment.fileName,
              mimeType: attachment.mimeType,
              relativePath: attachment.relativePath,
              createdAt: attachment.createdAt,
            ),
          );
    }

    return BackupData(
      exportedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
      domains: domainRows
          .map(
            (row) => BackupDomain(
              id: row.id,
              name: row.name,
              sortOrder: row.sortOrder,
              createdAt: row.createdAt,
              updatedAt: row.updatedAt,
              deletedAt: row.deletedAt,
            ),
          )
          .toList(),
      topics: topicRows
          .map(
            (row) => BackupTopic(
              id: row.id,
              domainId: row.domainId,
              name: row.name,
              sortOrder: row.sortOrder,
              createdAt: row.createdAt,
              updatedAt: row.updatedAt,
              deletedAt: row.deletedAt,
            ),
          )
          .toList(),
      entries: entryRows
          .map(
            (row) => BackupEntry(
              id: row.id,
              domainId: row.domainId,
              topicId: row.topicId,
              title: row.title,
              notes: row.notes,
              sourceLinks: SourceLink.decodeList(row.sourceUrls),
              createdAt: row.createdAt,
              updatedAt: row.updatedAt,
              deletedAt: row.deletedAt,
              tags: List<String>.of(tagsByEntry[row.id] ?? const [])..sort(),
              attachments: attachmentsByEntry[row.id] ?? const [],
            ),
          )
          .toList(),
      links: linkRows
          .map((row) => BackupLink(fromId: row.fromId, toId: row.toId))
          .toList(),
      settings: {for (final row in settingRows) row.key: row.value},
    );
  }

  /// Builds the `.khub` package and returns its bytes.
  Future<Uint8List> exportBytes() async {
    final data = await snapshot();
    final archive = Archive();
    final manifest = {
      'format': 'knowhub',
      'formatVersion': BackupData.currentFormatVersion,
      'appVersion': data.appVersion,
      'exportedAt': data.exportedAt,
      'counts': {
        'domains': data.domains.length,
        'topics': data.topics.length,
        'entries': data.entries.length,
        'links': data.links.length,
        'attachments': data.entries.fold<int>(
          0,
          (sum, e) => sum + e.attachments.length,
        ),
      },
    };
    archive.addFile(ArchiveFile.string('manifest.json', jsonEncode(manifest)));
    archive.addFile(ArchiveFile.string('data.json', jsonEncode(data.toJson())));

    final support = await repo.supportDirectory();
    for (final entry in data.entries) {
      for (final attachment in entry.attachments) {
        final file = File(p.join(support.path, attachment.relativePath));
        if (await file.exists()) {
          archive.addFile(
            ArchiveFile.bytes(
              p.posix.normalize(attachment.relativePath.replaceAll('\\', '/')),
              await file.readAsBytes(),
            ),
          );
        }
      }
    }

    return ZipEncoder().encodeBytes(archive);
  }

  Future<File> exportTo(String destinationPath) async {
    final bytes = await exportBytes();
    final destination = File(destinationPath);
    await destination.parent.create(recursive: true);
    await destination.writeAsBytes(bytes, flush: true);
    return destination;
  }

  // ---------------------------------------------------------------------------
  // Import
  // ---------------------------------------------------------------------------

  Future<ImportStats> importFrom(
    String packagePath, {
    required ImportMode mode,
  }) async => importBytes(await File(packagePath).readAsBytes(), mode: mode);

  Future<ImportStats> importBytes(
    Uint8List bytes, {
    required ImportMode mode,
  }) async {
    final package = _readPackage(bytes);
    if (mode == ImportMode.overwrite) {
      await _autoBackup();
      return _restore(package);
    }
    return _merge(package);
  }

  _ImportPackage _readPackage(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    ArchiveFile? dataFile;
    final files = <String, List<int>>{};
    for (final file in archive) {
      if (!file.isFile) continue;
      final name = p.posix.normalize(file.name.replaceAll('\\', '/'));
      if (name == 'data.json') {
        dataFile = file;
      } else if (name.startsWith('attachments/')) {
        files[name] = file.content;
      }
    }
    if (dataFile == null) {
      throw const FormatException('知识库文件缺少 data.json');
    }
    final json = jsonDecode(utf8.decode(dataFile.content));
    if (json is! Map) {
      throw const FormatException('知识库文件格式不正确');
    }
    return _ImportPackage(
      data: BackupData.fromJson(json.cast<String, dynamic>()),
      files: files,
    );
  }

  Future<ImportStats> _merge(_ImportPackage package) async {
    final data = package.data;
    final local = await snapshot();
    final localAttachmentIds = <String>{};
    for (final entry in local.entries) {
      for (final attachment in entry.attachments) {
        localAttachmentIds.add(attachment.id);
      }
    }

    final plan = buildMergePlan(
      localDomains: local.domains,
      localTopics: local.topics,
      localEntries: local.entries,
      localLinks: local.links,
      localAttachmentIds: localAttachmentIds,
      incoming: data,
      newId: () => _uuid.v4(),
    );

    await _db.transaction(() async {
      for (final domain in plan.domainsToUpsert) {
        await _db
            .into(_db.domains)
            .insertOnConflictUpdate(
              DomainsCompanion.insert(
                id: domain.id,
                name: domain.name,
                sortOrder: Value(domain.sortOrder),
                createdAt: domain.createdAt,
                updatedAt: domain.updatedAt,
                deletedAt: Value(domain.deletedAt),
              ),
            );
      }
      for (final topic in plan.topicsToUpsert) {
        await _db
            .into(_db.topics)
            .insertOnConflictUpdate(
              TopicsCompanion.insert(
                id: topic.id,
                domainId: topic.domainId,
                name: topic.name,
                sortOrder: Value(topic.sortOrder),
                createdAt: topic.createdAt,
                updatedAt: topic.updatedAt,
                deletedAt: Value(topic.deletedAt),
              ),
            );
      }

      final neededTags = <String>{
        ...plan.tagNames,
        for (final entry in plan.entriesToUpsert)
          ...entry.tags.map((tag) => tag.trim()),
      }..removeWhere((tag) => tag.isEmpty);
      final tagIds = await _ensureTags(neededTags);

      for (final entry in plan.entriesToUpsert) {
        await _db
            .into(_db.entries)
            .insertOnConflictUpdate(
              EntriesCompanion.insert(
                id: entry.id,
                domainId: entry.domainId,
                topicId: Value(entry.topicId),
                title: entry.title,
                notes: Value(entry.notes),
                sourceUrls: Value(SourceLink.encodeList(entry.sourceLinks)),
                createdAt: entry.createdAt,
                updatedAt: entry.updatedAt,
                deletedAt: Value(entry.deletedAt),
              ),
            );
        await (_db.delete(
          _db.entryTags,
        )..where((relation) => relation.entryId.equals(entry.id))).go();
        for (final tag in entry.tags) {
          final tagId = tagIds[tag.trim()];
          if (tagId == null) continue;
          await _db
              .into(_db.entryTags)
              .insert(
                EntryTagsCompanion.insert(entryId: entry.id, tagId: tagId),
                mode: InsertMode.insertOrIgnore,
              );
        }
      }

      for (final link in plan.linksToInsert) {
        await _db
            .into(_db.entryLinks)
            .insert(
              EntryLinksCompanion.insert(fromId: link.fromId, toId: link.toId),
              mode: InsertMode.insertOrIgnore,
            );
      }
      for (final attachment in plan.attachmentsToAdd) {
        if (!_isSafeAttachmentPath(attachment.relativePath)) continue;
        await _db
            .into(_db.attachments)
            .insert(
              AttachmentsCompanion.insert(
                id: attachment.id,
                entryId: attachment.entryId,
                fileName: attachment.fileName,
                mimeType: Value(attachment.mimeType),
                relativePath: _normalizeAttachmentPath(attachment.relativePath),
                createdAt: attachment.createdAt,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
    });

    await _writeAttachments(package, plan.attachmentsToAdd);
    return plan.stats;
  }

  Future<ImportStats> _restore(_ImportPackage package) async {
    final data = package.data;
    await _db.transaction(() async {
      await _db.delete(_db.entryTags).go();
      await _db.delete(_db.entryLinks).go();
      await _db.delete(_db.attachments).go();
      await _db.delete(_db.entries).go();
      await _db.delete(_db.tags).go();
      await _db.delete(_db.topics).go();
      await _db.delete(_db.domains).go();
      await _db.delete(_db.settings).go();

      for (final domain in data.domains) {
        await _db
            .into(_db.domains)
            .insert(
              DomainsCompanion.insert(
                id: domain.id,
                name: domain.name,
                sortOrder: Value(domain.sortOrder),
                createdAt: domain.createdAt,
                updatedAt: domain.updatedAt,
                deletedAt: Value(domain.deletedAt),
              ),
            );
      }
      for (final topic in data.topics) {
        await _db
            .into(_db.topics)
            .insert(
              TopicsCompanion.insert(
                id: topic.id,
                domainId: topic.domainId,
                name: topic.name,
                sortOrder: Value(topic.sortOrder),
                createdAt: topic.createdAt,
                updatedAt: topic.updatedAt,
                deletedAt: Value(topic.deletedAt),
              ),
            );
      }

      final allTags = <String>{};
      for (final entry in data.entries) {
        allTags.addAll(entry.tags.map((tag) => tag.trim()));
      }
      allTags.removeWhere((tag) => tag.isEmpty);
      final tagIds = await _ensureTags(allTags);

      for (final entry in data.entries) {
        await _db
            .into(_db.entries)
            .insert(
              EntriesCompanion.insert(
                id: entry.id,
                domainId: entry.domainId,
                topicId: Value(entry.topicId),
                title: entry.title,
                notes: Value(entry.notes),
                sourceUrls: Value(SourceLink.encodeList(entry.sourceLinks)),
                createdAt: entry.createdAt,
                updatedAt: entry.updatedAt,
                deletedAt: Value(entry.deletedAt),
              ),
            );
        for (final tag in entry.tags) {
          final tagId = tagIds[tag.trim()];
          if (tagId == null) continue;
          await _db
              .into(_db.entryTags)
              .insert(
                EntryTagsCompanion.insert(entryId: entry.id, tagId: tagId),
                mode: InsertMode.insertOrIgnore,
              );
        }
        for (final attachment in entry.attachments) {
          if (!_isSafeAttachmentPath(attachment.relativePath)) continue;
          await _db
              .into(_db.attachments)
              .insert(
                AttachmentsCompanion.insert(
                  id: attachment.id,
                  entryId: entry.id,
                  fileName: attachment.fileName,
                  mimeType: Value(attachment.mimeType),
                  relativePath: _normalizeAttachmentPath(
                    attachment.relativePath,
                  ),
                  createdAt: attachment.createdAt,
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }
      }

      for (final link in data.links) {
        await _db
            .into(_db.entryLinks)
            .insert(
              EntryLinksCompanion.insert(fromId: link.fromId, toId: link.toId),
              mode: InsertMode.insertOrIgnore,
            );
      }

      for (final setting in data.settings.entries) {
        await _db
            .into(_db.settings)
            .insertOnConflictUpdate(
              SettingsCompanion.insert(key: setting.key, value: setting.value),
            );
      }
      await _db
          .into(_db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(key: 'seeded', value: '1'),
          );
    });

    final attachmentsDir = await repo.attachmentsDirectory();
    await for (final entity in attachmentsDir.list()) {
      if (entity is File) {
        await entity.delete();
      }
    }
    await _writeAttachments(package, [
      for (final entry in data.entries) ...entry.attachments,
    ]);

    return ImportStats(
      domainsAdded: data.domains.length,
      topicsAdded: data.topics.length,
      entriesAdded: data.entries.length,
      linksAdded: data.links.length,
      attachmentsAdded: data.entries.fold(
        0,
        (sum, entry) => sum + entry.attachments.length,
      ),
    );
  }

  Future<Map<String, String>> _ensureTags(Set<String> names) async {
    final result = <String, String>{};
    for (final raw in names) {
      final name = raw.trim();
      if (name.isEmpty) continue;
      var tag = await (_db.select(
        _db.tags,
      )..where((t) => t.name.equals(name))).getSingleOrNull();
      if (tag == null) {
        final id = _uuid.v4();
        await _db
            .into(_db.tags)
            .insert(
              TagsCompanion.insert(
                id: id,
                name: name,
                createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        tag = await (_db.select(
          _db.tags,
        )..where((t) => t.name.equals(name))).getSingleOrNull();
      }
      if (tag != null) result[name] = tag.id;
    }
    return result;
  }

  Future<void> _writeAttachments(
    _ImportPackage package,
    List<BackupAttachment> attachments,
  ) async {
    final support = await repo.supportDirectory();
    final attachmentsDir = await repo.attachmentsDirectory();
    for (final attachment in attachments) {
      if (!_isSafeAttachmentPath(attachment.relativePath)) continue;
      final archiveName = _normalizeAttachmentPath(attachment.relativePath);
      final bytes = package.files[archiveName];
      if (bytes == null) continue;
      final destination = File(p.join(support.path, archiveName));
      if (!p.isWithin(attachmentsDir.path, destination.path)) continue;
      if (await destination.exists()) continue;
      await destination.parent.create(recursive: true);
      await destination.writeAsBytes(bytes, flush: true);
    }
  }

  static String _normalizeAttachmentPath(String path) =>
      p.posix.normalize(path.replaceAll('\\', '/'));

  static bool _isSafeAttachmentPath(String path) {
    final normalized = _normalizeAttachmentPath(path);
    return normalized.startsWith('attachments/') &&
        !normalized.contains('..') &&
        !p.posix.isAbsolute(normalized);
  }

  Future<File> _autoBackup() async {
    final support = await repo.supportDirectory();
    final dir = Directory(p.join(support.path, 'backups'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp(r'[:.]'),
      '-',
    );
    final file = File(p.join(dir.path, 'knowhub-backup-$stamp.khub'));
    return exportTo(file.path);
  }
}

class _ImportPackage {
  _ImportPackage({required this.data, required this.files});

  final BackupData data;
  final Map<String, List<int>> files;
}
