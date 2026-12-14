import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../core/references.dart';
import 'database.dart';
import 'models.dart';

/// All reads and writes of the knowledge library.
///
/// The repository owns the rules that keep references, tags and grouping
/// consistent. UI code should go through these methods instead of touching
/// the drift tables directly.
class LibraryRepository {
  LibraryRepository(this.db, {Uuid? uuid, this.supportDirectoryOverride})
    : _uuid = uuid ?? const Uuid();

  final AppDatabase db;
  final Uuid _uuid;

  /// Test-only override; production code uses the platform support directory.
  final Directory? supportDirectoryOverride;

  static const List<String> defaultDomains = [
    '深度学习',
    'OpenUSD',
    'AI',
    'Isaac Sim',
    '计算机基础',
  ];

  static const String _seedSettingKey = 'seeded';

  int _now() => DateTime.now().toUtc().millisecondsSinceEpoch;

  // ---------------------------------------------------------------------------
  // Bootstrap
  // ---------------------------------------------------------------------------

  Future<void> seedIfNeeded() async {
    final flag = await getSetting(_seedSettingKey);
    if (flag != null) return;
    await db.transaction(() async {
      final existing = await db.select(db.domains).get();
      if (existing.isEmpty) {
        var order = 0;
        for (final name in defaultDomains) {
          final now = _now();
          await db
              .into(db.domains)
              .insert(
                DomainsCompanion.insert(
                  id: _uuid.v4(),
                  name: name,
                  sortOrder: Value(order++),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
      }
      await db
          .into(db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(key: _seedSettingKey, value: '1'),
          );
    });
  }

  Future<String?> getSetting(String key) async {
    final row = await (db.select(
      db.settings,
    )..where((setting) => setting.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setSetting(String key, String value) async {
    await db
        .into(db.settings)
        .insertOnConflictUpdate(
          SettingsCompanion.insert(key: key, value: value),
        );
  }

  // ---------------------------------------------------------------------------
  // Reads
  // ---------------------------------------------------------------------------

  Stream<SidebarData> watchSidebar() {
    const sql = '''
SELECT 'domain' AS kind,
       d.id AS id,
       d.name AS name,
       '' AS domain_id,
       d.sort_order AS sort_order,
       (SELECT COUNT(*) FROM entries e
         WHERE e.domain_id = d.id AND e.deleted_at IS NULL) AS total_count,
       (SELECT COUNT(*) FROM entries e
         WHERE e.domain_id = d.id AND e.topic_id IS NULL
           AND e.deleted_at IS NULL) AS unfiled_count
FROM domains d
WHERE d.deleted_at IS NULL
UNION ALL
SELECT 'topic' AS kind,
       t.id AS id,
       t.name AS name,
       t.domain_id AS domain_id,
       t.sort_order AS sort_order,
       (SELECT COUNT(*) FROM entries e
         WHERE e.topic_id = t.id AND e.deleted_at IS NULL) AS total_count,
       0 AS unfiled_count
FROM topics t
JOIN domains d ON d.id = t.domain_id
WHERE t.deleted_at IS NULL AND d.deleted_at IS NULL
''';
    return db
        .customSelect(sql, readsFrom: {db.domains, db.topics, db.entries})
        .watch()
        .map((rows) {
          final domains = <DomainNode>[];
          final topics = <TopicNode>[];
          for (final row in rows) {
            final kind = row.read<String>('kind');
            if (kind == 'domain') {
              domains.add(
                DomainNode(
                  id: row.read<String>('id'),
                  name: row.read<String>('name'),
                  sortOrder: row.read<int>('sort_order'),
                  entryCount: row.read<int>('total_count'),
                  unfiledCount: row.read<int>('unfiled_count'),
                ),
              );
            } else {
              topics.add(
                TopicNode(
                  id: row.read<String>('id'),
                  domainId: row.read<String>('domain_id'),
                  name: row.read<String>('name'),
                  sortOrder: row.read<int>('sort_order'),
                  entryCount: row.read<int>('total_count'),
                ),
              );
            }
          }
          domains.sort((a, b) {
            final byOrder = a.sortOrder.compareTo(b.sortOrder);
            return byOrder != 0 ? byOrder : a.name.compareTo(b.name);
          });
          topics.sort((a, b) {
            final byDomain = a.domainId.compareTo(b.domainId);
            if (byDomain != 0) return byDomain;
            final byOrder = a.sortOrder.compareTo(b.sortOrder);
            return byOrder != 0 ? byOrder : a.name.compareTo(b.name);
          });
          return SidebarData(domains: domains, topics: topics);
        });
  }

  Stream<List<EntryListItem>> watchEntries({
    String? domainId,
    String? topicId,
    bool unfiledOnly = false,
    String query = '',
    int? limit,
  }) {
    final conditions = <String>['e.deleted_at IS NULL'];
    final variables = <Variable<Object>>[];

    if (domainId != null) {
      conditions.add('e.domain_id = ?');
      variables.add(Variable.withString(domainId));
    }
    if (topicId != null) {
      conditions.add('e.topic_id = ?');
      variables.add(Variable.withString(topicId));
    }
    if (unfiledOnly) {
      conditions.add('e.topic_id IS NULL');
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      conditions.add(
        r"(e.title LIKE ? ESCAPE '\' OR e.notes LIKE ? ESCAPE '\' OR e.source_urls LIKE ? ESCAPE '\')",
      );
      final like = '%${_escapeLike(term)}%';
      variables
        ..add(Variable.withString(like))
        ..add(Variable.withString(like))
        ..add(Variable.withString(like));
    }

    final sql =
        '''
SELECT e.id, e.title, e.notes, e.domain_id, e.topic_id,
       e.updated_at,
       d.name AS domain_name,
       t.name AS topic_name,
       (SELECT GROUP_CONCAT(g.name, char(31))
          FROM entry_tags et JOIN tags g ON g.id = et.tag_id
         WHERE et.entry_id = e.id) AS tag_names,
       (SELECT COUNT(*) FROM attachments a
         WHERE a.entry_id = e.id) AS attachment_count
FROM entries e
JOIN domains d ON d.id = e.domain_id
LEFT JOIN topics t ON t.id = e.topic_id
WHERE ${conditions.join(' AND ')}
ORDER BY e.updated_at DESC
${limit != null ? 'LIMIT $limit' : ''}
''';

    return db
        .customSelect(
          sql,
          variables: variables,
          readsFrom: {
            db.entries,
            db.domains,
            db.topics,
            db.tags,
            db.entryTags,
            db.attachments,
          },
        )
        .watch()
        .map((rows) {
          return rows.map((row) {
            final tags = row.readNullable<String>('tag_names');
            return EntryListItem(
              id: row.read<String>('id'),
              title: row.read<String>('title'),
              notes: row.read<String>('notes'),
              domainId: row.read<String>('domain_id'),
              domainName: row.read<String>('domain_name'),
              topicId: row.readNullable<String>('topic_id'),
              topicName: row.readNullable<String>('topic_name'),
              updatedAt: _date(row.read<int>('updated_at')),
              tags: tags == null || tags.isEmpty
                  ? const []
                  : tags.split('\u001f'),
              attachmentCount: row.read<int>('attachment_count'),
            );
          }).toList();
        });
  }

  Future<EntryDetailData?> loadEntry(String id) async {
    final row = await db
        .customSelect(
          '''
SELECT e.id, e.title, e.notes, e.domain_id, e.topic_id, e.source_urls,
       e.created_at, e.updated_at,
       d.name AS domain_name,
       t.name AS topic_name
FROM entries e
JOIN domains d ON d.id = e.domain_id
LEFT JOIN topics t ON t.id = e.topic_id
WHERE e.id = ? AND e.deleted_at IS NULL
''',
          variables: [Variable.withString(id)],
          readsFrom: {db.entries, db.domains, db.topics},
        )
        .getSingleOrNull();
    if (row == null) return null;

    final tagRows = await (db.select(db.tags).join([
      innerJoin(db.entryTags, db.entryTags.tagId.equalsExp(db.tags.id)),
    ])..where(db.entryTags.entryId.equals(id))).get();
    final tags = tagRows.map((r) => r.readTable(db.tags).name).toList()..sort();

    final attachmentRows =
        await (db.select(db.attachments)
              ..where((a) => a.entryId.equals(id))
              ..orderBy([(a) => OrderingTerm.asc(a.createdAt)]))
            .get();

    final outgoing = await _relatedEntries(fromId: id);
    final incoming = await _relatedEntries(toId: id);

    return EntryDetailData(
      id: row.read<String>('id'),
      title: row.read<String>('title'),
      notes: row.read<String>('notes'),
      domainId: row.read<String>('domain_id'),
      domainName: row.read<String>('domain_name'),
      topicId: row.readNullable<String>('topic_id'),
      topicName: row.readNullable<String>('topic_name'),
      sourceLinks: SourceLink.decodeList(row.read<String>('source_urls')),
      tags: tags,
      attachments: attachmentRows
          .map(
            (a) => AttachmentItem(
              id: a.id,
              entryId: a.entryId,
              fileName: a.fileName,
              mimeType: a.mimeType,
              relativePath: a.relativePath,
              createdAt: _date(a.createdAt),
            ),
          )
          .toList(),
      outgoingLinks: outgoing,
      incomingLinks: incoming,
      createdAt: _date(row.read<int>('created_at')),
      updatedAt: _date(row.read<int>('updated_at')),
    );
  }

  Future<List<RelatedEntry>> _relatedEntries({
    String? fromId,
    String? toId,
  }) async {
    final query = db.select(db.entries).join([
      innerJoin(
        db.entryLinks,
        fromId != null
            ? db.entryLinks.toId.equalsExp(db.entries.id)
            : db.entryLinks.fromId.equalsExp(db.entries.id),
      ),
    ]);
    final filter = fromId != null
        ? db.entryLinks.fromId.equals(fromId)
        : db.entryLinks.toId.equals(toId!);
    query.where(filter & db.entries.deletedAt.isNull());
    query.orderBy([OrderingTerm.asc(db.entries.title)]);
    final rows = await query.get();
    return rows
        .map(
          (r) => RelatedEntry(
            id: r.readTable(db.entries).id,
            title: r.readTable(db.entries).title,
          ),
        )
        .toList();
  }

  Future<List<RelatedEntry>> searchEntryTitles(
    String query, {
    String? excludeId,
    int limit = 50,
  }) async {
    final statement = db.select(db.entries)..where((e) => e.deletedAt.isNull());
    if (excludeId != null) {
      statement.where((e) => e.id.equals(excludeId).not());
    }
    final term = query.trim();
    if (term.isNotEmpty) {
      statement.where((e) => e.title.contains(term));
    }
    statement
      ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)])
      ..limit(limit);
    final rows = await statement.get();
    return rows.map((e) => RelatedEntry(id: e.id, title: e.title)).toList();
  }

  Future<List<DomainRow>> liveDomains() =>
      (db.select(db.domains)
            ..where((d) => d.deletedAt.isNull())
            ..orderBy([
              (d) => OrderingTerm.asc(d.sortOrder),
              (d) => OrderingTerm.asc(d.name),
            ]))
          .get();

  Future<List<TopicRow>> topicsOf(String domainId) =>
      (db.select(db.topics)
            ..where((t) => t.domainId.equals(domainId) & t.deletedAt.isNull())
            ..orderBy([
              (t) => OrderingTerm.asc(t.sortOrder),
              (t) => OrderingTerm.asc(t.name),
            ]))
          .get();

  // ---------------------------------------------------------------------------
  // Entries
  // ---------------------------------------------------------------------------

  Future<String> createEntry(EntryDraft draft) async {
    final title = draft.title.trim();
    if (title.isEmpty) {
      throw ArgumentError('标题不能为空');
    }
    final id = _uuid.v4();
    final now = _now();
    final topicId = await _validTopic(draft.domainId, draft.topicId);
    await db.transaction(() async {
      await db
          .into(db.entries)
          .insert(
            EntriesCompanion.insert(
              id: id,
              domainId: draft.domainId,
              topicId: Value(topicId),
              title: title,
              notes: Value(draft.notes),
              sourceUrls: Value(SourceLink.encodeList(draft.sourceLinks)),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await _replaceTags(id, draft.tags);
      await _syncOutgoingLinks(id, draft.notes);
    });
    return id;
  }

  Future<void> updateEntry(String id, EntryDraft draft) async {
    final title = draft.title.trim();
    if (title.isEmpty) {
      throw ArgumentError('标题不能为空');
    }
    final old = await (db.select(
      db.entries,
    )..where((e) => e.id.equals(id))).getSingleOrNull();
    if (old == null) return;

    final now = _now();
    final topicId = await _validTopic(draft.domainId, draft.topicId);

    await db.transaction(() async {
      if (old.title != title) {
        final incoming = await (db.select(
          db.entryLinks,
        )..where((link) => link.toId.equals(id))).get();
        for (final link in incoming) {
          final source = await (db.select(
            db.entries,
          )..where((e) => e.id.equals(link.fromId))).getSingleOrNull();
          if (source == null) continue;
          final rewritten = replaceReferenceTitle(
            source.notes,
            old.title,
            title,
          );
          if (rewritten != source.notes) {
            await (db.update(
              db.entries,
            )..where((e) => e.id.equals(source.id))).write(
              EntriesCompanion(notes: Value(rewritten), updatedAt: Value(now)),
            );
          }
        }
      }

      await (db.update(db.entries)..where((e) => e.id.equals(id))).write(
        EntriesCompanion(
          domainId: Value(draft.domainId),
          topicId: Value(topicId),
          title: Value(title),
          notes: Value(draft.notes),
          sourceUrls: Value(SourceLink.encodeList(draft.sourceLinks)),
          updatedAt: Value(now),
        ),
      );
      await _replaceTags(id, draft.tags);
      await _syncOutgoingLinks(id, draft.notes);
    });
  }

  Future<void> deleteEntry(String id) async {
    final now = _now();
    await (db.update(db.entries)..where((e) => e.id.equals(id))).write(
      EntriesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> moveEntryToTopic(String entryId, String? topicId) async {
    final now = _now();
    if (topicId == null) {
      await (db.update(db.entries)..where((e) => e.id.equals(entryId))).write(
        EntriesCompanion(topicId: const Value(null), updatedAt: Value(now)),
      );
      return;
    }
    final topic =
        await (db.select(db.topics)
              ..where((t) => t.id.equals(topicId) & t.deletedAt.isNull()))
            .getSingleOrNull();
    if (topic == null) return;
    await (db.update(db.entries)..where((e) => e.id.equals(entryId))).write(
      EntriesCompanion(
        domainId: Value(topic.domainId),
        topicId: Value(topic.id),
        updatedAt: Value(now),
      ),
    );
  }

  Future<String?> _validTopic(String domainId, String? topicId) async {
    // The UI only offers topics of the selected domain; this guard keeps
    // drafts from writing cross-domain or deleted topic references.
    if (topicId == null) return null;
    final topic =
        await (db.select(db.topics)..where(
              (t) =>
                  t.id.equals(topicId) &
                  t.domainId.equals(domainId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    return topic?.id;
  }

  Future<void> _replaceTags(String entryId, List<String> tags) async {
    final names = <String>{};
    for (final tag in tags) {
      final trimmed = tag.trim();
      if (trimmed.isNotEmpty) names.add(trimmed);
    }

    await (db.delete(
      db.entryTags,
    )..where((relation) => relation.entryId.equals(entryId))).go();

    for (final name in names) {
      var tag = await (db.select(
        db.tags,
      )..where((t) => t.name.equals(name))).getSingleOrNull();
      if (tag == null) {
        final id = _uuid.v4();
        await db
            .into(db.tags)
            .insert(
              TagsCompanion.insert(id: id, name: name, createdAt: _now()),
            );
        tag = TagRow(id: id, name: name, createdAt: _now());
      }
      await db
          .into(db.entryTags)
          .insert(
            EntryTagsCompanion.insert(entryId: entryId, tagId: tag.id),
            mode: InsertMode.insertOrIgnore,
          );
    }
  }

  Future<void> _syncOutgoingLinks(String entryId, String notes) async {
    await (db.delete(
      db.entryLinks,
    )..where((link) => link.fromId.equals(entryId))).go();

    for (final title in extractReferenceTitles(notes)) {
      final matches =
          await (db.select(db.entries)..where(
                (e) =>
                    e.title.equals(title) &
                    e.deletedAt.isNull() &
                    e.id.equals(entryId).not(),
              ))
              .get();
      if (matches.length == 1) {
        await db
            .into(db.entryLinks)
            .insert(
              EntryLinksCompanion.insert(
                fromId: entryId,
                toId: matches.single.id,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Domains and topics
  // ---------------------------------------------------------------------------

  Future<DomainRow> createDomain(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('领域名称不能为空');
    final duplicate =
        await (db.select(db.domains)
              ..where((d) => d.name.equals(trimmed) & d.deletedAt.isNull()))
            .getSingleOrNull();
    if (duplicate != null) throw StateError('同名领域已存在');

    final last =
        await (db.select(db.domains)
              ..orderBy([(d) => OrderingTerm.desc(d.sortOrder)])
              ..limit(1))
            .getSingleOrNull();
    final now = _now();
    final row = DomainRow(
      id: _uuid.v4(),
      name: trimmed,
      sortOrder: (last?.sortOrder ?? -1) + 1,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
    );
    await db.into(db.domains).insert(row);
    return row;
  }

  Future<void> renameDomain(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('领域名称不能为空');
    final duplicate =
        await (db.select(db.domains)..where(
              (d) =>
                  d.name.equals(trimmed) &
                  d.deletedAt.isNull() &
                  d.id.equals(id).not(),
            ))
            .getSingleOrNull();
    if (duplicate != null) throw StateError('同名领域已存在');
    await (db.update(db.domains)..where((d) => d.id.equals(id))).write(
      DomainsCompanion(name: Value(trimmed), updatedAt: Value(_now())),
    );
  }

  Future<void> reorderDomains(List<String> orderedIds) async {
    final now = _now();
    await db.transaction(() async {
      for (var index = 0; index < orderedIds.length; index++) {
        await (db.update(
          db.domains,
        )..where((d) => d.id.equals(orderedIds[index]))).write(
          DomainsCompanion(sortOrder: Value(index), updatedAt: Value(now)),
        );
      }
    });
  }

  /// Deletes [id], moving every entry to [migrateToDomainId] first.
  Future<void> deleteDomain(
    String id, {
    required String migrateToDomainId,
  }) async {
    if (id == migrateToDomainId) return;
    final target =
        await (db.select(db.domains)..where(
              (d) => d.id.equals(migrateToDomainId) & d.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (target == null) throw StateError('迁移目标领域不存在');
    final now = _now();

    await db.transaction(() async {
      await (db.update(db.entries)..where((e) => e.domainId.equals(id))).write(
        EntriesCompanion(
          domainId: Value(migrateToDomainId),
          topicId: const Value(null),
          updatedAt: Value(now),
        ),
      );
      await (db.update(db.topics)..where((t) => t.domainId.equals(id))).write(
        TopicsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      await (db.update(db.domains)..where((d) => d.id.equals(id))).write(
        DomainsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    });
  }

  Future<TopicRow> createTopic(String domainId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('主题名称不能为空');
    final duplicate =
        await (db.select(db.topics)..where(
              (t) =>
                  t.domainId.equals(domainId) &
                  t.name.equals(trimmed) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (duplicate != null) throw StateError('该领域下已有同名主题');

    final last =
        await (db.select(db.topics)
              ..where((t) => t.domainId.equals(domainId))
              ..orderBy([(t) => OrderingTerm.desc(t.sortOrder)])
              ..limit(1))
            .getSingleOrNull();
    final now = _now();
    final row = TopicRow(
      id: _uuid.v4(),
      domainId: domainId,
      name: trimmed,
      sortOrder: (last?.sortOrder ?? -1) + 1,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
    );
    await db.into(db.topics).insert(row);
    return row;
  }

  Future<void> renameTopic(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw ArgumentError('主题名称不能为空');
    final topic = await (db.select(
      db.topics,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (topic == null) return;
    final duplicate =
        await (db.select(db.topics)..where(
              (t) =>
                  t.domainId.equals(topic.domainId) &
                  t.name.equals(trimmed) &
                  t.deletedAt.isNull() &
                  t.id.equals(id).not(),
            ))
            .getSingleOrNull();
    if (duplicate != null) throw StateError('该领域下已有同名主题');
    await (db.update(db.topics)..where((t) => t.id.equals(id))).write(
      TopicsCompanion(name: Value(trimmed), updatedAt: Value(_now())),
    );
  }

  Future<void> deleteTopic(String id) async {
    final now = _now();
    await db.transaction(() async {
      await (db.update(db.entries)..where((e) => e.topicId.equals(id))).write(
        EntriesCompanion(topicId: const Value(null), updatedAt: Value(now)),
      );
      await (db.update(db.topics)..where((t) => t.id.equals(id))).write(
        TopicsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Attachments
  // ---------------------------------------------------------------------------

  Future<Directory> supportDirectory() async {
    final override = supportDirectoryOverride;
    if (override != null) {
      if (!await override.exists()) await override.create(recursive: true);
      return override;
    }
    final dir = await getApplicationSupportDirectory();
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> attachmentsDirectory() async {
    final dir = Directory(
      p.join((await supportDirectory()).path, 'attachments'),
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<AttachmentRow> addAttachment(String entryId, String sourcePath) async {
    final dir = await attachmentsDirectory();
    final extension = p.extension(sourcePath).toLowerCase();
    final storedName = '${_uuid.v4()}${extension.isEmpty ? '.png' : extension}';
    final destination = File(p.join(dir.path, storedName));
    await File(sourcePath).copy(destination.path);
    final relativePath = p.posix.join('attachments', storedName);
    final now = _now();
    final row = AttachmentRow(
      id: _uuid.v4(),
      entryId: entryId,
      fileName: p.basename(sourcePath),
      mimeType: _mimeFor(extension),
      relativePath: relativePath,
      createdAt: now,
    );
    await db.into(db.attachments).insert(row);
    return row;
  }

  Future<void> removeAttachment(String id) async {
    final row = await (db.select(
      db.attachments,
    )..where((a) => a.id.equals(id))).getSingleOrNull();
    if (row == null) return;
    await (db.delete(db.attachments)..where((a) => a.id.equals(id))).go();
    final file = File(
      p.join((await supportDirectory()).path, row.relativePath),
    );
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<String?> absoluteAttachmentPath(String relativePath) async {
    final file = File(p.join((await supportDirectory()).path, relativePath));
    return await file.exists() ? file.path : null;
  }

  Future<File?> attachmentFile(String relativePath) async {
    final file = File(p.join((await supportDirectory()).path, relativePath));
    return await file.exists() ? file : null;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static DateTime _date(int millis) =>
      DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);

  static String _escapeLike(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  static String _mimeFor(String extension) {
    switch (extension) {
      case '.jpg':
      case '.jpeg':
        return 'image/jpeg';
      case '.gif':
        return 'image/gif';
      case '.webp':
        return 'image/webp';
      case '.bmp':
        return 'image/bmp';
      default:
        return 'image/png';
    }
  }
}
