import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/backup/backup_service.dart';
import 'package:knowhub/src/data/database.dart';
import 'package:knowhub/src/data/library_repository.dart';
import 'package:knowhub/src/data/models.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory rootA;
  late Directory rootB;
  late AppDatabase dbA;
  late AppDatabase dbB;
  late LibraryRepository repoA;
  late LibraryRepository repoB;

  setUp(() async {
    rootA = await Directory.systemTemp.createTemp('knowhub-a-');
    rootB = await Directory.systemTemp.createTemp('knowhub-b-');
    dbA = AppDatabase(NativeDatabase.memory());
    dbB = AppDatabase(NativeDatabase.memory());
    repoA = LibraryRepository(dbA, supportDirectoryOverride: rootA);
    repoB = LibraryRepository(dbB, supportDirectoryOverride: rootB);
    await repoA.seedIfNeeded();
    await repoB.seedIfNeeded();
  });

  tearDown(() async {
    await dbA.close();
    await dbB.close();
    await rootA.delete(recursive: true);
    await rootB.delete(recursive: true);
  });

  test('a package round-trips entries, links, tags and attachments', () async {
    final domainId = (await repoA.liveDomains()).first.id;
    final target = await repoA.createEntry(
      EntryDraft(title: '目标条目', domainId: domainId, tags: ['usd']),
    );
    final source = await repoA.createEntry(
      EntryDraft(
        title: '来源条目',
        domainId: domainId,
        notes: '参见 [[目标条目]]。',
        tags: ['笔记'],
        sourceLinks: const [
          SourceLink(url: 'https://openusd.org', label: 'OpenUSD'),
        ],
      ),
    );

    final image = File(p.join(rootA.path, 'picture.png'));
    await image.writeAsBytes([1, 2, 3, 4, 5]);
    await repoA.addAttachment(source, image.path);

    final bytes = await BackupService(repoA).exportBytes();
    final stats = await BackupService(repoB)
        .importBytes(bytes, mode: ImportMode.overwrite);

    expect(stats.entriesAdded, 2);

    final detail = (await repoB.loadEntry(source))!;
    expect(detail.notes, '参见 [[目标条目]]。');
    expect(detail.tags.toSet(), {'笔记'});
    expect(detail.sourceLinks.single.url, 'https://openusd.org');
    expect(detail.outgoingLinks.single.id, target);
    expect(detail.attachments, hasLength(1));

    final restored = File(
      p.join(rootB.path, detail.attachments.single.relativePath),
    );
    expect(await restored.exists(), isTrue);
    expect(await restored.readAsBytes(), [1, 2, 3, 4, 5]);

    final targetDetail = (await repoB.loadEntry(target))!;
    expect(targetDetail.incomingLinks.single.id, source);
  });

  test(
    'merge import adds new entries without touching local newer ones',
    () async {
      final domainId = (await repoA.liveDomains()).first.id;
      final sharedId = await repoA.createEntry(
        EntryDraft(title: '共享条目', domainId: domainId, notes: '版本一'),
      );

      // First transfer: B receives the shared entry with the same id.
      final firstBytes = await BackupService(repoA).exportBytes();
      await BackupService(repoB)
          .importBytes(firstBytes, mode: ImportMode.overwrite);

      // B edits it afterwards, so B's copy is the newest.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await repoB.updateEntry(
        sharedId,
        EntryDraft(title: '共享条目', domainId: domainId, notes: '本地最新'),
      );

      // A moves on and gains another entry, without touching the shared one.
      await repoA.createEntry(
        EntryDraft(title: '另一台设备的新条目', domainId: domainId),
      );
      final secondBytes = await BackupService(repoA).exportBytes();

      final stats = await BackupService(repoB)
          .importBytes(secondBytes, mode: ImportMode.merge);

      expect(stats.entriesAdded, 1);
      expect(stats.entriesUpdated, 0);
      expect(stats.entriesSkipped, 1);

      final local = (await repoB.loadEntry(sharedId))!;
      expect(local.notes, '本地最新');
      final titles = (await repoB.watchEntries().first)
          .map((entry) => entry.title)
          .toSet();
      expect(titles, contains('另一台设备的新条目'));
    },
  );
}
