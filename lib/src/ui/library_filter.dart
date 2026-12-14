import 'package:flutter/foundation.dart';

enum LibraryView { all, recent, domain, unfiled, topic }

@immutable
class LibrarySelection {
  const LibrarySelection({required this.view, this.domainId, this.topicId});

  const LibrarySelection.all()
    : view = LibraryView.all,
      domainId = null,
      topicId = null;

  const LibrarySelection.recent()
    : view = LibraryView.recent,
      domainId = null,
      topicId = null;

  const LibrarySelection.domain(this.domainId)
    : view = LibraryView.domain,
      topicId = null;

  const LibrarySelection.unfiled(this.domainId)
    : view = LibraryView.unfiled,
      topicId = null;

  const LibrarySelection.topic(this.domainId, this.topicId)
    : view = LibraryView.topic;

  final LibraryView view;
  final String? domainId;
  final String? topicId;

  bool get isAll => view == LibraryView.all;
  bool get isRecent => view == LibraryView.recent;

  bool sameAs(LibrarySelection other) =>
      view == other.view &&
      domainId == other.domainId &&
      topicId == other.topicId;
}
