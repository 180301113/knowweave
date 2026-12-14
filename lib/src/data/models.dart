import 'dart:convert';

import 'package:flutter/foundation.dart';

/// A link shown on a knowledge point, usually pointing at official docs.
@immutable
class SourceLink {
  const SourceLink({required this.url, this.label = ''});

  final String url;
  final String label;

  factory SourceLink.fromJson(Map<String, dynamic> json) => SourceLink(
    url: json['url'] as String? ?? '',
    label: json['label'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {'url': url, 'label': label};

  static List<SourceLink> decodeList(String raw) {
    if (raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(SourceLink.fromJson)
            .toList();
      }
    } on FormatException {
      // Fall through to an empty list for corrupted values.
    }
    return const [];
  }

  static String encodeList(List<SourceLink> links) =>
      jsonEncode(links.map((link) => link.toJson()).toList());
}

@immutable
class EntryDraft {
  const EntryDraft({
    required this.title,
    required this.domainId,
    this.topicId,
    this.notes = '',
    this.sourceLinks = const [],
    this.tags = const [],
    this.attachmentIds = const [],
  });

  final String title;
  final String domainId;
  final String? topicId;
  final String notes;
  final List<SourceLink> sourceLinks;
  final List<String> tags;
  final List<String> attachmentIds;
}

@immutable
class DomainNode {
  const DomainNode({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.entryCount,
    required this.unfiledCount,
  });

  final String id;
  final String name;
  final int sortOrder;
  final int entryCount;
  final int unfiledCount;
}

@immutable
class TopicNode {
  const TopicNode({
    required this.id,
    required this.domainId,
    required this.name,
    required this.sortOrder,
    required this.entryCount,
  });

  final String id;
  final String domainId;
  final String name;
  final int sortOrder;
  final int entryCount;
}

@immutable
class SidebarData {
  const SidebarData({this.domains = const [], this.topics = const []});

  final List<DomainNode> domains;
  final List<TopicNode> topics;

  List<TopicNode> topicsOf(String domainId) =>
      topics.where((topic) => topic.domainId == domainId).toList();
}

@immutable
class EntryListItem {
  const EntryListItem({
    required this.id,
    required this.title,
    required this.notes,
    required this.domainId,
    required this.domainName,
    this.topicId,
    this.topicName,
    required this.updatedAt,
    this.tags = const [],
    this.attachmentCount = 0,
  });

  final String id;
  final String title;
  final String notes;
  final String domainId;
  final String domainName;
  final String? topicId;
  final String? topicName;
  final DateTime updatedAt;
  final List<String> tags;
  final int attachmentCount;

  String get snippet {
    final flat = notes
        .replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), ' ')
        .replaceAll(RegExp(r'\[\[([^\]]+)\]\]'), r'$1')
        .replaceAll(RegExp(r'[#>*_`~\-]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return flat;
  }
}

@immutable
class RelatedEntry {
  const RelatedEntry({required this.id, required this.title});

  final String id;
  final String title;
}

@immutable
class AttachmentItem {
  const AttachmentItem({
    required this.id,
    required this.entryId,
    required this.fileName,
    required this.mimeType,
    required this.relativePath,
    required this.createdAt,
  });

  final String id;
  final String entryId;
  final String fileName;
  final String mimeType;
  final String relativePath;
  final DateTime createdAt;
}

@immutable
class EntryDetailData {
  const EntryDetailData({
    required this.id,
    required this.title,
    required this.notes,
    required this.domainId,
    required this.domainName,
    this.topicId,
    this.topicName,
    required this.sourceLinks,
    required this.tags,
    required this.attachments,
    required this.outgoingLinks,
    required this.incomingLinks,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String notes;
  final String domainId;
  final String domainName;
  final String? topicId;
  final String? topicName;
  final List<SourceLink> sourceLinks;
  final List<String> tags;
  final List<AttachmentItem> attachments;
  final List<RelatedEntry> outgoingLinks;
  final List<RelatedEntry> incomingLinks;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// What an import actually changed, shown to the user afterwards.
@immutable
class ImportStats {
  const ImportStats({
    this.domainsAdded = 0,
    this.domainsUpdated = 0,
    this.topicsAdded = 0,
    this.topicsUpdated = 0,
    this.entriesAdded = 0,
    this.entriesUpdated = 0,
    this.entriesSkipped = 0,
    this.linksAdded = 0,
    this.attachmentsAdded = 0,
  });

  final int domainsAdded;
  final int domainsUpdated;
  final int topicsAdded;
  final int topicsUpdated;
  final int entriesAdded;
  final int entriesUpdated;
  final int entriesSkipped;
  final int linksAdded;
  final int attachmentsAdded;

  int get touched =>
      domainsAdded +
      domainsUpdated +
      topicsAdded +
      topicsUpdated +
      entriesAdded +
      entriesUpdated +
      linksAdded +
      attachmentsAdded;
}
