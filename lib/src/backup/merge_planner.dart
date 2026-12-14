import 'dart:math' as math;

import '../data/models.dart';
import 'backup_models.dart';

/// What a merge import will change, computed before any database write.
class MergePlan {
  const MergePlan({
    required this.domainIdMap,
    required this.topicIdMap,
    required this.domainsToUpsert,
    required this.topicsToUpsert,
    required this.entriesToUpsert,
    required this.tagNames,
    required this.linksToInsert,
    required this.attachmentsToAdd,
    required this.stats,
  });

  /// Incoming domain id -> id that will be used locally.
  final Map<String, String> domainIdMap;

  /// Incoming topic id -> id that will be used locally.
  final Map<String, String> topicIdMap;

  final List<BackupDomain> domainsToUpsert;
  final List<BackupTopic> topicsToUpsert;

  /// Entries to insert or overwrite, with domain/topic ids already remapped.
  final List<BackupEntry> entriesToUpsert;

  final Set<String> tagNames;
  final List<BackupLink> linksToInsert;
  final List<BackupAttachment> attachmentsToAdd;
  final ImportStats stats;
}

/// Computes a merge plan following the rules in the design document:
///
/// * Match domains/topics/tags by id first, then by name (topics only within
///   the same domain). Same id with a newer timestamp wins; a same-named local
///   entity that was soft deleted is revived.
/// * Entries are matched by id only, last-write-wins by `updatedAt`.
/// * Foreign keys are remapped through a two-phase id map.
/// * Dangling references are repaired: a tombstoned domain referenced by a
///   live entry is revived, a dead or cross-domain topic is cleared.
MergePlan buildMergePlan({
  required List<BackupDomain> localDomains,
  required List<BackupTopic> localTopics,
  required List<BackupEntry> localEntries,
  required List<BackupLink> localLinks,
  required Set<String> localAttachmentIds,
  required BackupData incoming,
  required String Function() newId,
}) {
  final localDomainIds = localDomains.map((domain) => domain.id).toSet();
  final localTopicIds = localTopics.map((topic) => topic.id).toSet();
  final localEntryIds = localEntries.map((entry) => entry.id).toSet();

  final domains = {for (final domain in localDomains) domain.id: domain};
  final topics = {for (final topic in localTopics) topic.id: topic};
  final entries = {for (final entry in localEntries) entry.id: entry};

  final domainUpserts = <String, BackupDomain>{};
  final topicUpserts = <String, BackupTopic>{};
  final entryUpserts = <String, BackupEntry>{};
  final domainIdMap = <String, String>{};
  final topicIdMap = <String, String>{};
  final tagNames = <String>{};
  final contentEntryIds = <String>{};
  var entriesSkipped = 0;

  final stamp = incoming.exportedAt > 0
      ? incoming.exportedAt
      : _maxTimestamp(incoming);

  String? fallbackDomainId;

  String ensureFallbackDomain() {
    final cached = fallbackDomainId;
    if (cached != null) return cached;
    final existing = _findDomainByName(domains, '导入');
    if (existing != null) {
      fallbackDomainId = existing;
      return existing;
    }
    final id = newId();
    final sortOrder = domains.values.isEmpty
        ? 0
        : domains.values.map((d) => d.sortOrder).reduce(math.max) + 1;
    final domain = BackupDomain(
      id: id,
      name: '导入',
      sortOrder: sortOrder,
      createdAt: stamp,
      updatedAt: stamp,
    );
    domains[id] = domain;
    domainUpserts[id] = domain;
    fallbackDomainId = id;
    return id;
  }

  // -------------------------------------------------------------------------
  // Domains
  // -------------------------------------------------------------------------
  for (final incomingDomain in incoming.domains) {
    final local = domains[incomingDomain.id];
    String finalId;
    if (local != null) {
      finalId = local.id;
      if (incomingDomain.updatedAt > local.updatedAt) {
        final merged = incomingDomain.copyWith(id: finalId);
        domains[finalId] = merged;
        domainUpserts[finalId] = merged;
      }
    } else {
      final byName = _findDomainByName(domains, incomingDomain.name);
      if (byName != null) {
        finalId = byName;
        final named = domains[byName]!;
        final incomingNewer = incomingDomain.updatedAt > named.updatedAt;
        final revive =
            named.deletedAt != null && incomingDomain.deletedAt == null;
        if (incomingNewer || revive) {
          final merged = BackupDomain(
            id: finalId,
            name: named.name,
            sortOrder: incomingNewer
                ? incomingDomain.sortOrder
                : named.sortOrder,
            createdAt: named.createdAt,
            updatedAt: math.max(incomingDomain.updatedAt, named.updatedAt),
            deletedAt: incomingDomain.deletedAt,
          );
          domains[finalId] = merged;
          domainUpserts[finalId] = merged;
        }
      } else {
        finalId = incomingDomain.id;
        domains[finalId] = incomingDomain;
        domainUpserts[finalId] = incomingDomain;
      }
    }
    domainIdMap[incomingDomain.id] = finalId;
  }

  // -------------------------------------------------------------------------
  // Topics
  // -------------------------------------------------------------------------
  for (final incomingTopic in incoming.topics) {
    final mappedDomain = domainIdMap[incomingTopic.domainId];
    if (mappedDomain == null) continue;

    final local = topics[incomingTopic.id];
    String finalId;
    if (local != null) {
      finalId = local.id;
      if (incomingTopic.updatedAt > local.updatedAt) {
        final merged = incomingTopic.copyWith(
          id: finalId,
          domainId: mappedDomain,
        );
        topics[finalId] = merged;
        topicUpserts[finalId] = merged;
      }
    } else {
      final byName = _findTopicByName(
        topics,
        domainId: mappedDomain,
        name: incomingTopic.name,
      );
      if (byName != null) {
        finalId = byName;
        final named = topics[byName]!;
        final incomingNewer = incomingTopic.updatedAt > named.updatedAt;
        final revive =
            named.deletedAt != null && incomingTopic.deletedAt == null;
        if (incomingNewer || revive) {
          final merged = BackupTopic(
            id: finalId,
            domainId: mappedDomain,
            name: named.name,
            sortOrder: incomingNewer
                ? incomingTopic.sortOrder
                : named.sortOrder,
            createdAt: named.createdAt,
            updatedAt: math.max(incomingTopic.updatedAt, named.updatedAt),
            deletedAt: incomingTopic.deletedAt,
          );
          topics[finalId] = merged;
          topicUpserts[finalId] = merged;
        }
      } else {
        finalId = incomingTopic.id;
        final created = incomingTopic.copyWith(domainId: mappedDomain);
        topics[finalId] = created;
        topicUpserts[finalId] = created;
      }
    }
    topicIdMap[incomingTopic.id] = finalId;
  }

  // -------------------------------------------------------------------------
  // Entries
  // -------------------------------------------------------------------------
  for (final incomingEntry in incoming.entries) {
    var mappedDomain = domainIdMap[incomingEntry.domainId];
    mappedDomain ??= ensureFallbackDomain();

    String? mappedTopic;
    if (incomingEntry.topicId != null) {
      mappedTopic = topicIdMap[incomingEntry.topicId];
      if (mappedTopic != null) {
        final topic = topics[mappedTopic];
        if (topic == null ||
            topic.deletedAt != null ||
            topic.domainId != mappedDomain) {
          mappedTopic = null;
        }
      }
    }

    final remapped = incomingEntry.copyWith(
      domainId: mappedDomain,
      topicId: mappedTopic,
    );
    final local = entries[incomingEntry.id];
    if (local == null) {
      entries[incomingEntry.id] = remapped;
      entryUpserts[incomingEntry.id] = remapped;
      contentEntryIds.add(incomingEntry.id);
      tagNames.addAll(_cleanTags(remapped.tags));
    } else if (incomingEntry.updatedAt > local.updatedAt) {
      entries[incomingEntry.id] = remapped;
      entryUpserts[incomingEntry.id] = remapped;
      contentEntryIds.add(incomingEntry.id);
      tagNames.addAll(_cleanTags(remapped.tags));
    } else {
      entriesSkipped++;
    }
  }

  // -------------------------------------------------------------------------
  // Repair dangling references after the merge
  // -------------------------------------------------------------------------
  for (final entry in entries.values.toList()) {
    if (entry.deletedAt != null) continue;
    var current = entry;
    var changed = false;

    final domain = domains[current.domainId];
    if (domain == null || domain.deletedAt != null) {
      String targetDomainId;
      if (domain == null) {
        targetDomainId = ensureFallbackDomain();
      } else {
        targetDomainId = domain.id;
        final revived = domain.copyWith(
          clearDeletedAt: true,
          updatedAt: math.max(domain.updatedAt, current.updatedAt),
        );
        domains[targetDomainId] = revived;
        domainUpserts[targetDomainId] = revived;
      }
      if (current.domainId != targetDomainId) {
        current = current.copyWith(domainId: targetDomainId);
        changed = true;
      }
    }

    final topicId = current.topicId;
    if (topicId != null) {
      final topic = topics[topicId];
      if (topic == null ||
          topic.deletedAt != null ||
          topic.domainId != current.domainId) {
        current = current.copyWith(topicId: null);
        changed = true;
      }
    }

    if (changed) {
      entries[current.id] = current;
      entryUpserts[current.id] = current;
    }
  }

  // -------------------------------------------------------------------------
  // Attachments and links
  // -------------------------------------------------------------------------
  final attachmentsToAdd = <BackupAttachment>[];
  final seenAttachmentIds = {...localAttachmentIds};
  for (final id in contentEntryIds) {
    final entry = entryUpserts[id];
    if (entry == null) continue;
    for (final attachment in entry.attachments) {
      if (attachment.relativePath.isEmpty) continue;
      if (seenAttachmentIds.add(attachment.id)) {
        attachmentsToAdd.add(attachment);
      }
    }
  }

  final existingLinks = {
    for (final link in localLinks) _linkKey(link.fromId, link.toId),
  };
  final linksToInsert = <BackupLink>[];
  for (final link in incoming.links) {
    if (!entries.containsKey(link.fromId) || !entries.containsKey(link.toId)) {
      continue;
    }
    if (existingLinks.add(_linkKey(link.fromId, link.toId))) {
      linksToInsert.add(link);
    }
  }

  final stats = ImportStats(
    domainsAdded: domainUpserts.keys
        .where((id) => !localDomainIds.contains(id))
        .length,
    domainsUpdated: domainUpserts.keys.where(localDomainIds.contains).length,
    topicsAdded: topicUpserts.keys
        .where((id) => !localTopicIds.contains(id))
        .length,
    topicsUpdated: topicUpserts.keys.where(localTopicIds.contains).length,
    entriesAdded: entryUpserts.keys
        .where((id) => !localEntryIds.contains(id))
        .length,
    entriesUpdated: entryUpserts.keys.where(localEntryIds.contains).length,
    entriesSkipped: entriesSkipped,
    linksAdded: linksToInsert.length,
    attachmentsAdded: attachmentsToAdd.length,
  );

  return MergePlan(
    domainIdMap: domainIdMap,
    topicIdMap: topicIdMap,
    domainsToUpsert: domainUpserts.values.toList(),
    topicsToUpsert: topicUpserts.values.toList(),
    entriesToUpsert: entryUpserts.values.toList(),
    tagNames: tagNames,
    linksToInsert: linksToInsert,
    attachmentsToAdd: attachmentsToAdd,
    stats: stats,
  );
}

Iterable<String> _cleanTags(Iterable<String> tags) {
  final cleaned = <String>{};
  for (final tag in tags) {
    final trimmed = tag.trim();
    if (trimmed.isNotEmpty) cleaned.add(trimmed);
  }
  return cleaned;
}

String _linkKey(String fromId, String toId) => '$fromId\u001f$toId';

int _maxTimestamp(BackupData data) {
  var value = 0;
  for (final entry in data.entries) {
    value = math.max(value, entry.updatedAt);
  }
  for (final domain in data.domains) {
    value = math.max(value, domain.updatedAt);
  }
  for (final topic in data.topics) {
    value = math.max(value, topic.updatedAt);
  }
  return value;
}

String? _findDomainByName(Map<String, BackupDomain> domains, String name) {
  final matches = domains.values
      .where((domain) => domain.name == name)
      .toList();
  if (matches.isEmpty) return null;
  matches.sort((a, b) {
    final live = (a.deletedAt == null ? 0 : 1) - (b.deletedAt == null ? 0 : 1);
    if (live != 0) return live;
    return a.createdAt.compareTo(b.createdAt);
  });
  return matches.first.id;
}

String? _findTopicByName(
  Map<String, BackupTopic> topics, {
  required String domainId,
  required String name,
}) {
  final matches = topics.values
      .where((topic) => topic.domainId == domainId && topic.name == name)
      .toList();
  if (matches.isEmpty) return null;
  matches.sort((a, b) {
    final live = (a.deletedAt == null ? 0 : 1) - (b.deletedAt == null ? 0 : 1);
    if (live != 0) return live;
    return a.createdAt.compareTo(b.createdAt);
  });
  return matches.first.id;
}
