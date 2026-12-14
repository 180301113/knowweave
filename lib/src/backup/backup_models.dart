import '../data/models.dart';

/// In-memory representation of a `.khub` package.
///
/// The JSON shape is deliberately simple and stable so libraries exported by
/// any future version can still be read (and vice versa where the schema
/// allows).
class BackupData {
  const BackupData({
    this.format = 'knowhub',
    this.formatVersion = 1,
    this.appVersion = '1.0.0',
    required this.exportedAt,
    this.domains = const [],
    this.topics = const [],
    this.entries = const [],
    this.links = const [],
    this.settings = const {},
  });

  static const int currentFormatVersion = 1;

  final String format;
  final int formatVersion;
  final String appVersion;
  final int exportedAt;
  final List<BackupDomain> domains;
  final List<BackupTopic> topics;
  final List<BackupEntry> entries;
  final List<BackupLink> links;
  final Map<String, String> settings;

  Map<String, dynamic> toJson() => {
    'format': format,
    'formatVersion': formatVersion,
    'appVersion': appVersion,
    'exportedAt': exportedAt,
    'domains': domains.map((domain) => domain.toJson()).toList(),
    'topics': topics.map((topic) => topic.toJson()).toList(),
    'entries': entries.map((entry) => entry.toJson()).toList(),
    'links': links.map((link) => link.toJson()).toList(),
    'settings': settings,
  };

  factory BackupData.fromJson(Map<String, dynamic> json) {
    if (json['format'] != 'knowhub') {
      throw const FormatException('不是 KnowHub 知识库文件');
    }
    final version = (json['formatVersion'] as num?)?.toInt() ?? 0;
    if (version > currentFormatVersion) {
      throw const FormatException('这个文件来自更新版本的 KnowHub，请先升级应用');
    }
    return BackupData(
      format: 'knowhub',
      formatVersion: version,
      appVersion: json['appVersion'] as String? ?? 'unknown',
      exportedAt: (json['exportedAt'] as num?)?.toInt() ?? 0,
      domains: _list(json['domains'])
          .map((item) => BackupDomain.fromJson(item))
          .toList(),
      topics: _list(json['topics'])
          .map((item) => BackupTopic.fromJson(item))
          .toList(),
      entries: _list(json['entries'])
          .map((item) => BackupEntry.fromJson(item))
          .toList(),
      links: _list(json['links'])
          .map((item) => BackupLink.fromJson(item))
          .toList(),
      settings:
          (json['settings'] as Map?)?.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ) ??
          const {},
    );
  }

  static Iterable<Map<String, dynamic>> _list(Object? raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((item) => item.cast<String, dynamic>());
  }
}

class BackupDomain {
  const BackupDomain({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String name;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;

  BackupDomain copyWith({
    String? id,
    String? name,
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) => BackupDomain(
    id: id ?? this.id,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sortOrder': sortOrder,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'deletedAt': deletedAt,
  };

  factory BackupDomain.fromJson(Map<String, dynamic> json) => BackupDomain(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    deletedAt: (json['deletedAt'] as num?)?.toInt(),
  );
}

class BackupTopic {
  const BackupTopic({
    required this.id,
    required this.domainId,
    required this.name,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String domainId;
  final String name;
  final int sortOrder;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;

  BackupTopic copyWith({
    String? id,
    String? domainId,
    String? name,
    int? sortOrder,
    int? createdAt,
    int? updatedAt,
    int? deletedAt,
    bool clearDeletedAt = false,
  }) => BackupTopic(
    id: id ?? this.id,
    domainId: domainId ?? this.domainId,
    name: name ?? this.name,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'domainId': domainId,
    'name': name,
    'sortOrder': sortOrder,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'deletedAt': deletedAt,
  };

  factory BackupTopic.fromJson(Map<String, dynamic> json) => BackupTopic(
    id: json['id'] as String,
    domainId: json['domainId'] as String? ?? '',
    name: json['name'] as String? ?? '',
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    deletedAt: (json['deletedAt'] as num?)?.toInt(),
  );
}

class BackupEntry {
  const BackupEntry({
    required this.id,
    required this.domainId,
    this.topicId,
    required this.title,
    this.notes = '',
    this.sourceLinks = const [],
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.tags = const [],
    this.attachments = const [],
  });

  final String id;
  final String domainId;
  final String? topicId;
  final String title;
  final String notes;
  final List<SourceLink> sourceLinks;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final List<String> tags;
  final List<BackupAttachment> attachments;

  BackupEntry copyWith({
    String? domainId,
    Object? topicId = _unset,
    String? title,
    String? notes,
    List<SourceLink>? sourceLinks,
    int? updatedAt,
    int? deletedAt,
    List<String>? tags,
    List<BackupAttachment>? attachments,
  }) => BackupEntry(
    id: id,
    domainId: domainId ?? this.domainId,
    topicId: identical(topicId, _unset) ? this.topicId : topicId as String?,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    sourceLinks: sourceLinks ?? this.sourceLinks,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
    tags: tags ?? this.tags,
    attachments: attachments ?? this.attachments,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'domainId': domainId,
    'topicId': topicId,
    'title': title,
    'notes': notes,
    'sourceLinks': sourceLinks.map((link) => link.toJson()).toList(),
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'deletedAt': deletedAt,
    'tags': tags,
    'attachments': attachments.map((item) => item.toJson()).toList(),
  };

  factory BackupEntry.fromJson(Map<String, dynamic> json) => BackupEntry(
    id: json['id'] as String,
    domainId: json['domainId'] as String? ?? '',
    topicId: json['topicId'] as String?,
    title: json['title'] as String? ?? '',
    notes: json['notes'] as String? ?? '',
    sourceLinks:
        (json['sourceLinks'] as List?)
            ?.whereType<Map>()
            .map((item) => SourceLink.fromJson(item.cast<String, dynamic>()))
            .toList() ??
        const [],
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    deletedAt: (json['deletedAt'] as num?)?.toInt(),
    tags:
        (json['tags'] as List?)?.map((tag) => tag.toString()).toList() ??
        const [],
    attachments:
        (json['attachments'] as List?)
            ?.whereType<Map>()
            .map(
              (item) => BackupAttachment.fromJson(item.cast<String, dynamic>()),
            )
            .toList() ??
        const [],
  );

  static const Object _unset = Object();
}

class BackupAttachment {
  const BackupAttachment({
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
  final int createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'entryId': entryId,
    'fileName': fileName,
    'mimeType': mimeType,
    'relativePath': relativePath,
    'createdAt': createdAt,
  };

  factory BackupAttachment.fromJson(Map<String, dynamic> json) =>
      BackupAttachment(
        id: json['id'] as String,
        entryId: json['entryId'] as String? ?? '',
        fileName: json['fileName'] as String? ?? '',
        mimeType: json['mimeType'] as String? ?? 'image/png',
        relativePath: json['relativePath'] as String? ?? '',
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class BackupLink {
  const BackupLink({required this.fromId, required this.toId});

  final String fromId;
  final String toId;

  Map<String, dynamic> toJson() => {'fromId': fromId, 'toId': toId};

  factory BackupLink.fromJson(Map<String, dynamic> json) => BackupLink(
    fromId: json['fromId'] as String? ?? '',
    toId: json['toId'] as String? ?? '',
  );
}
