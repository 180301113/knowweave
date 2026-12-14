import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/backup/backup_models.dart';
import 'package:knowhub/src/backup/merge_planner.dart';

BackupDomain domain(
  String id, {
  String name = '领域',
  int updatedAt = 100,
  int? deletedAt,
  int sortOrder = 0,
  int createdAt = 50,
}) => BackupDomain(
  id: id,
  name: name,
  sortOrder: sortOrder,
  createdAt: createdAt,
  updatedAt: updatedAt,
  deletedAt: deletedAt,
);

BackupTopic topic(
  String id, {
  required String domainId,
  String name = '主题',
  int updatedAt = 100,
  int? deletedAt,
}) => BackupTopic(
  id: id,
  domainId: domainId,
  name: name,
  sortOrder: 0,
  createdAt: 50,
  updatedAt: updatedAt,
  deletedAt: deletedAt,
);

BackupEntry entry(
  String id, {
  required String domainId,
  String? topicId,
  String title = '条目',
  int updatedAt = 100,
  int? deletedAt,
  List<String> tags = const [],
  List<BackupAttachment> attachments = const [],
}) => BackupEntry(
  id: id,
  domainId: domainId,
  topicId: topicId,
  title: title,
  notes: '正文',
  createdAt: 50,
  updatedAt: updatedAt,
  deletedAt: deletedAt,
  tags: tags,
  attachments: attachments,
);

BackupAttachment attachment(String id, String entryId) => BackupAttachment(
  id: id,
  entryId: entryId,
  fileName: 'a.png',
  mimeType: 'image/png',
  relativePath: 'attachments/$id.png',
  createdAt: 60,
);

MergePlan plan({
  List<BackupDomain> localDomains = const [],
  List<BackupTopic> localTopics = const [],
  List<BackupEntry> localEntries = const [],
  List<BackupLink> localLinks = const [],
  Set<String> localAttachmentIds = const {},
  required BackupData incoming,
}) => buildMergePlan(
  localDomains: localDomains,
  localTopics: localTopics,
  localEntries: localEntries,
  localLinks: localLinks,
  localAttachmentIds: localAttachmentIds,
  incoming: incoming,
  newId: () => 'generated',
);

void main() {
  group('fresh import', () {
    test('inserts everything and keeps ids', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('d1', name: 'OpenUSD')],
        topics: [topic('t1', domainId: 'd1')],
        entries: [
          entry(
            'e1',
            domainId: 'd1',
            topicId: 't1',
            tags: ['usd'],
            attachments: [attachment('a1', 'e1')],
          ),
          entry('e2', domainId: 'd1'),
        ],
        links: [const BackupLink(fromId: 'e1', toId: 'e2')],
      );

      final result = plan(incoming: data);

      expect(result.stats.domainsAdded, 1);
      expect(result.stats.topicsAdded, 1);
      expect(result.stats.entriesAdded, 2);
      expect(result.stats.linksAdded, 1);
      expect(result.stats.attachmentsAdded, 1);
      expect(result.tagNames, {'usd'});
      expect(result.domainIdMap['d1'], 'd1');
      expect(result.topicIdMap['t1'], 't1');
      expect(result.entriesToUpsert.first.topicId, 't1');
    });
  });

  group('last write wins', () {
    test('skips an older version of the same entry', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('d1', updatedAt: 400)],
        entries: [entry('e1', domainId: 'd1', updatedAt: 400)],
      );

      final result = plan(
        localDomains: [domain('d1', updatedAt: 500)],
        localEntries: [entry('e1', domainId: 'd1', updatedAt: 500)],
        incoming: data,
      );

      expect(result.entriesToUpsert, isEmpty);
      expect(result.stats.entriesSkipped, 1);
      expect(result.domainsToUpsert, isEmpty);
    });

    test('overwrites with a newer version', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('d1', updatedAt: 600)],
        entries: [entry('e1', domainId: 'd1', updatedAt: 600)],
      );

      final result = plan(
        localDomains: [domain('d1', updatedAt: 500)],
        localEntries: [entry('e1', domainId: 'd1', updatedAt: 500)],
        incoming: data,
      );

      expect(result.stats.entriesUpdated, 1);
      expect(result.stats.domainsUpdated, 1);
      expect(result.entriesToUpsert.single.id, 'e1');
    });
  });

  group('name matching', () {
    test('maps a same-named domain to the local id and remaps entries', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('incoming', name: 'OpenUSD', updatedAt: 300)],
        entries: [entry('e1', domainId: 'incoming')],
      );

      final result = plan(
        localDomains: [domain('local', name: 'OpenUSD', updatedAt: 100)],
        incoming: data,
      );

      expect(result.domainIdMap['incoming'], 'local');
      expect(result.stats.domainsAdded, 0);
      expect(result.stats.domainsUpdated, 1);
      expect(result.entriesToUpsert.single.domainId, 'local');
    });

    test('revives a soft-deleted domain that now has live data', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('incoming', name: 'OpenUSD', updatedAt: 100)],
        entries: [entry('e1', domainId: 'incoming')],
      );

      final result = plan(
        localDomains: [
          domain('local', name: 'OpenUSD', updatedAt: 200, deletedAt: 200),
        ],
        incoming: data,
      );

      final revived = result.domainsToUpsert.single;
      expect(revived.id, 'local');
      expect(revived.deletedAt, isNull);
      expect(result.domainIdMap['incoming'], 'local');
    });

    test('deduplicates topics only inside the same domain', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [
          domain('d1', name: 'A'),
          domain('d2', name: 'B'),
        ],
        topics: [topic('incoming', domainId: 'd2', name: '基础')],
        entries: [entry('e1', domainId: 'd2', topicId: 'incoming')],
      );

      final result = plan(
        localDomains: [
          domain('d1', name: 'A'),
          domain('d2', name: 'B'),
        ],
        localTopics: [
          topic('t1', domainId: 'd1', name: '基础'),
          topic('t2', domainId: 'd2', name: '基础'),
        ],
        incoming: data,
      );

      expect(result.topicIdMap['incoming'], 't2');
      expect(result.entriesToUpsert.single.topicId, 't2');
    });
  });

  group('dangling references', () {
    test('clears a topic that belongs to another domain', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('d1'), domain('d2')],
        topics: [topic('t2', domainId: 'd2', updatedAt: 50)],
        entries: [entry('e1', domainId: 'd1', topicId: 't2')],
      );

      final result = plan(
        localDomains: [domain('d1'), domain('d2')],
        localTopics: [topic('t2', domainId: 'd2')],
        incoming: data,
      );

      expect(result.entriesToUpsert.single.topicId, isNull);
    });

    test('revives a domain tombstoned while a live entry references it', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('d1', updatedAt: 600, deletedAt: 600)],
        entries: [entry('e1', domainId: 'd1', updatedAt: 300)],
      );

      final result = plan(
        localDomains: [domain('d1', updatedAt: 500)],
        localEntries: [entry('e1', domainId: 'd1', updatedAt: 400)],
        incoming: data,
      );

      // The entry was skipped (local is newer) but repairing the dangling
      // domain still runs on the final state.
      expect(result.entriesToUpsert.where((e) => e.id == 'e1'), isEmpty);
      final revived = result.domainsToUpsert.single;
      expect(revived.id, 'd1');
      expect(revived.deletedAt, isNull);
      expect(result.stats.entriesSkipped, 1);
    });
  });

  group('links and attachments', () {
    test('only adds links that do not exist locally', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('d1')],
        entries: [
          entry('e1', domainId: 'd1'),
          entry('e2', domainId: 'd1'),
        ],
        links: [
          const BackupLink(fromId: 'e1', toId: 'e2'),
          const BackupLink(fromId: 'e2', toId: 'e1'),
        ],
      );

      final result = plan(
        localDomains: [domain('d1')],
        localEntries: [
          entry('e1', domainId: 'd1'),
          entry('e2', domainId: 'd1'),
        ],
        localLinks: [const BackupLink(fromId: 'e1', toId: 'e2')],
        incoming: data,
      );

      expect(result.linksToInsert, hasLength(1));
      expect(result.linksToInsert.single.fromId, 'e2');
    });

    test('does not re-add an attachment that already exists locally', () {
      final data = BackupData(
        exportedAt: 1000,
        domains: [domain('d1', updatedAt: 800)],
        entries: [
          entry(
            'e1',
            domainId: 'd1',
            updatedAt: 800,
            attachments: [attachment('a1', 'e1'), attachment('a2', 'e1')],
          ),
        ],
      );

      final result = plan(
        localDomains: [domain('d1', updatedAt: 100)],
        localEntries: [entry('e1', domainId: 'd1', updatedAt: 100)],
        localAttachmentIds: {'a1'},
        incoming: data,
      );

      expect(result.attachmentsToAdd.map((a) => a.id), ['a2']);
    });
  });
}
