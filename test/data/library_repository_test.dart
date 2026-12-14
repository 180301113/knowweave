import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/data/database.dart';
import 'package:knowhub/src/data/library_repository.dart';
import 'package:knowhub/src/data/models.dart';

void main() {
  late AppDatabase db;
  late LibraryRepository repository;
  late String domainId;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repository = LibraryRepository(db);
    await repository.seedIfNeeded();
    domainId = (await repository.liveDomains()).first.id;
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> newEntry(
    String title, {
    String notes = '',
    String? topicId,
    String? entryDomainId,
    List<String> tags = const [],
    List<SourceLink> sourceLinks = const [],
  }) => repository.createEntry(
    EntryDraft(
      title: title,
      domainId: entryDomainId ?? domainId,
      topicId: topicId,
      notes: notes,
      tags: tags,
      sourceLinks: sourceLinks,
    ),
  );

  group('references', () {
    test('creates outgoing and incoming links on save', () async {
      final target = await newEntry('目标条目');
      final source = await newEntry('来源条目', notes: '参见 [[目标条目]]。');

      final sourceDetail = (await repository.loadEntry(source))!;
      final targetDetail = (await repository.loadEntry(target))!;

      expect(sourceDetail.outgoingLinks.map((e) => e.id), [target]);
      expect(targetDetail.incomingLinks.map((e) => e.id), [source]);
    });

    test('ignores ambiguous and missing titles', () async {
      await newEntry('同名');
      await newEntry('同名');
      final source = await newEntry('来源', notes: '[[同名]] 与 [[不存在]]');

      final detail = (await repository.loadEntry(source))!;
      expect(detail.outgoingLinks, isEmpty);
    });

    test('renaming a target rewrites references to it', () async {
      final target = await newEntry('旧标题');
      final source = await newEntry('来源', notes: '继续看 [[旧标题]]。');

      await repository.updateEntry(
        target,
        EntryDraft(title: '新标题', domainId: domainId),
      );

      final sourceDetail = (await repository.loadEntry(source))!;
      expect(sourceDetail.notes, '继续看 [[新标题]]。');
      expect(sourceDetail.outgoingLinks.map((e) => e.id), [target]);
    });

    test(
      'removing the token removes the link when the entry is saved',
      () async {
        final target = await newEntry('目标');
        final source = await newEntry('来源', notes: '[[目标]]');

        final before = (await repository.loadEntry(source))!;
        expect(before.outgoingLinks.map((entry) => entry.id), [target]);

        await repository.updateEntry(
          source,
          EntryDraft(title: '来源', domainId: domainId, notes: '不再引用'),
        );

        final detail = (await repository.loadEntry(source))!;
        expect(detail.outgoingLinks, isEmpty);
      },
    );
  });

  group('topics and domains', () {
    test('deleting a topic moves its entries to unclassified', () async {
      final topic = await repository.createTopic(domainId, '主题');
      final entry = await newEntry('条目', topicId: topic.id);

      await repository.deleteTopic(topic.id);

      final detail = (await repository.loadEntry(entry))!;
      expect(detail.topicId, isNull);
    });

    test('deleting a domain migrates entries and clears their topic', () async {
      final targetDomain = await repository.createDomain('迁移目标');
      final topic = await repository.createTopic(domainId, '主题');
      final entry = await newEntry('条目', topicId: topic.id);

      await repository.deleteDomain(
        domainId,
        migrateToDomainId: targetDomain.id,
      );

      final detail = (await repository.loadEntry(entry))!;
      expect(detail.domainId, targetDomain.id);
      expect(detail.topicId, isNull);
      final domains = await repository.liveDomains();
      expect(domains.map((d) => d.id), isNot(contains(domainId)));
    });

    test('moving an entry to a topic also moves its domain', () async {
      final otherDomain = await repository.createDomain('另一个领域');
      final topic = await repository.createTopic(otherDomain.id, '主题');
      final entry = await newEntry('条目');

      await repository.moveEntryToTopic(entry, topic.id);

      final detail = (await repository.loadEntry(entry))!;
      expect(detail.domainId, otherDomain.id);
      expect(detail.topicId, topic.id);
    });
  });

  group('tags and search', () {
    test('tag names are shared across entries', () async {
      await newEntry('一', tags: ['usd', '基础']);
      await newEntry('二', tags: ['usd']);

      final tags = await db.select(db.tags).get();
      expect(tags.map((tag) => tag.name).toSet(), {'usd', '基础'});
    });

    test('search matches title, notes and links', () async {
      await newEntry(
        'OpenUSD 合成',
        notes: '合成层与引用的区别',
        sourceLinks: const [
          SourceLink(url: 'https://openusd.org/release/glossary.html'),
        ],
      );

      final byTitle = await repository.watchEntries(query: 'OpenUSD').first;
      final byNotes = await repository.watchEntries(query: '合成层').first;
      final byUrl = await repository.watchEntries(query: 'openusd.org').first;

      expect(byTitle, hasLength(1));
      expect(byNotes, hasLength(1));
      expect(byUrl, hasLength(1));
    });
  });
}
