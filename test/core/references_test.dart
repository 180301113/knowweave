import 'package:flutter_test/flutter_test.dart';
import 'package:knowhub/src/core/references.dart';

void main() {
  group('extractReferenceTitles', () {
    test('finds references in order', () {
      const notes = '先看 [[合成层]]，再看 [[引用]]。';
      expect(extractReferenceTitles(notes), ['合成层', '引用']);
    });

    test('trims whitespace and de-duplicates', () {
      const notes = '[[ Stage ]] [[Stage]] [[Layer]]';
      expect(extractReferenceTitles(notes), ['Stage', 'Layer']);
    });

    test('ignores empty, nested and multi-line tokens', () {
      const notes = '[[ ]] [[a[b]] [[line\nbreak]] [[ok]]';
      expect(extractReferenceTitles(notes), ['ok']);
    });

    test('returns empty list when there are no references', () {
      expect(extractReferenceTitles('普通心得，没有引用。'), isEmpty);
    });
  });

  group('replaceReferenceTitle', () {
    test('replaces exact references', () {
      const notes = '参见 [[旧标题]] 与 [[旧标题二]]。';
      expect(
        replaceReferenceTitle(notes, '旧标题', '新标题'),
        '参见 [[新标题]] 与 [[旧标题二]]。',
      );
    });

    test('handles regex-significant characters', () {
      const notes = '[[C++ (基础)]] 与 [[C++ (基础) 进阶]]';
      expect(
        replaceReferenceTitle(notes, 'C++ (基础)', 'C++ 入门'),
        '[[C++ 入门]] 与 [[C++ (基础) 进阶]]',
      );
    });

    test('is a no-op for identical titles', () {
      expect(replaceReferenceTitle('[[A]]', 'A', 'A'), '[[A]]');
    });
  });
}
