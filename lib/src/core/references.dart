/// Utilities for `[[title]]` references inside entry notes.
///
/// A reference is only meaningful when the title uniquely identifies a live
/// entry. Resolution against the library lives in the repository layer; this
/// file deals with the raw text.
library;

final RegExp _referencePattern = RegExp(r'\[\[([^\[\]\n]+?)\]\]');

/// Titles referenced from [notes], in order of first appearance, without
/// duplicates and with surrounding whitespace trimmed.
List<String> extractReferenceTitles(String notes) {
  final seen = <String>{};
  final titles = <String>[];
  for (final match in _referencePattern.allMatches(notes)) {
    final title = match.group(1)!.trim();
    if (title.isNotEmpty && seen.add(title)) {
      titles.add(title);
    }
  }
  return titles;
}

/// Replaces every exact `[[oldTitle]]` occurrence with `[[newTitle]]`.
///
/// Only whole reference tokens are replaced; the surrounding text and
/// references to other titles are left untouched.
String replaceReferenceTitle(String notes, String oldTitle, String newTitle) {
  if (oldTitle.isEmpty || oldTitle == newTitle) {
    return notes;
  }
  return notes.replaceAll(
    RegExp(r'\[\[' + RegExp.escape(oldTitle) + r'\]\]'),
    '[[$newTitle]]',
  );
}
