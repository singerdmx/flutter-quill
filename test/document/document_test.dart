import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:test/test.dart';

void main() {
  group('collectStyle', () {
    test('No selection', () {
      final delta = Delta()
        ..insert('plain\n')
        ..insert('bold\n', <String, dynamic>{'bold': true})
        ..insert('italic\n', <String, dynamic>{'italic': true});
      final document = Document.fromDelta(delta);
      //
      expect(
        document.getPlainText(0, document.length),
        'plain\nbold\nitalic\n',
      );
      expect(document.length, 18);
      //
      for (var index = 0; index < 6; index++) {
        expect(const Style(), document.collectStyle(index, 0));
      }
      //
      for (var index = 6; index < 11; index++) {
        expect(
          const Style.attr({'bold': Attribute.bold}),
          document.collectStyle(index, 0),
        );
      }
      //
      for (var index = 11; index < document.length; index++) {
        expect(
          const Style.attr({'italic': Attribute.italic}),
          document.collectStyle(index, 0),
        );
      }
    });

    /// Lists and alignments have the same block attribute key but can have different values.
    /// Changing the format value updates the document but must also update the toolbar button state
    /// by ensuring the collectStyles method returns the attribute selected for the newly entered line.
    test('Change block value type', () {
      void doTest(Map<String, dynamic> start, Attribute attr) {
        /// Create a document with 2 lines of block attribute using [start]
        /// Change the format of the last line using [attr] and verify [change]
        final delta = Delta()
          ..insert('A')
          ..insert('\n', start)
          ..insert('B', {'bold': true})
          ..insert('\n', start);
        final document = Document.fromDelta(delta)
          /// insert a newline
          ..insert(3, '\n');

        /// Verify inserted blank line and block type has not changed
        expect(
          document.toDelta(),
          Delta()
            ..insert('A')
            ..insert('\n', start)
            ..insert('B', {'bold': true})
            ..insert('\n\n', start),
        );

        /// Change format of last (empty) line
        document.format(4, 0, attr);
        expect(
          document.toDelta(),
          Delta()
            ..insert('A')
            ..insert('\n', start)
            ..insert('B', {'bold': true})
            ..insert('\n', start)
            ..insert('\n', {attr.key: attr.value}),
          reason: 'document updated',
        );

        /// Verify that the reported style reflects the newly formatted state
        expect(
          document.collectStyle(4, 0),
          Style.attr({'bold': Attribute.bold, attr.key: attr}),
          reason: 'collectStyle reporting correct attribute',
        );
      }

      doTest({'list': 'ordered'}, const ListAttribute('bullet'));
      doTest({'list': 'checked'}, const ListAttribute('bullet'));
      doTest({}, const ListAttribute('bullet'));
      doTest({'align': 'center'}, const AlignAttribute('right'));
      doTest({'align': 'left'}, const AlignAttribute('center'));
      doTest({}, const AlignAttribute('center'));
    });

    /// Enter key inserts newline as plain text without inline styles.
    /// collectStyle needs to retrieve style of preceding line
    test('Simulate double enter key at end', () {
      final delta = Delta()
        ..insert('data\n')
        ..insert('second\n', <String, dynamic>{'bold': true})
        ..insert('\n\nplain\n');
      final document = Document.fromDelta(delta);
      //
      expect(
        document.getPlainText(0, document.length),
        'data\nsecond\n\n\nplain\n',
      );
      expect(document.length, 20);
      //
      expect('data\n', document.getPlainText(0, 5));
      for (var index = 0; index < 5; index++) {
        expect(const Style(), document.collectStyle(index, 0));
      }
      //
      expect('second\n', document.getPlainText(5, 7));
      for (var index = 5; index < 12; index++) {
        expect(
          const Style.attr({'bold': Attribute.bold}),
          document.collectStyle(index, 0),
        );
      }
      //
      expect('\n\n', document.getPlainText(12, 2));
      for (var index = 12; index < 14; index++) {
        expect(
          const Style.attr({'bold': Attribute.bold}),
          document.collectStyle(index, 0),
        );
      }
      //
      for (var index = 14; index < document.length; index++) {
        expect(const Style(), document.collectStyle(index, 0));
      }
    });

    test('getPlainText does not repeat content when len exceeds document', () {
      // Regression test for
      // https://github.com/singerdmx/flutter-quill/issues/2704
      final document = Document.fromDelta(Delta()..insert('This is string 1\n'));
      // Requesting more than the available length must return the content
      // once, not repeat it to fill the requested length.
      expect(document.getPlainText(0, 50), 'This is string 1\n');
    });

    test('No selection', () {
      final delta = Delta()
        ..insert('plain\n')
        ..insert('bold\n', <String, dynamic>{'bold': true})
        ..insert('italic\n', <String, dynamic>{'italic': true});
      final document = Document.fromDelta(delta);
      //
      expect(
        document.getPlainText(0, document.length),
        'plain\nbold\nitalic\n',
      );
      expect(document.length, 18);
      //
      for (var index = 0; index < 6; index++) {
        expect(const Style(), document.collectStyle(index, 0));
      }
      //
      for (var index = 6; index < 11; index++) {
        expect(
          const Style.attr({'bold': Attribute.bold}),
          document.collectStyle(index, 0),
        );
      }
      //
      for (var index = 11; index < document.length; index++) {
        expect(
          const Style.attr({'italic': Attribute.italic}),
          document.collectStyle(index, 0),
        );
      }
    });

    test('Selection', () {
      final delta = Delta()
        ..insert('data\n')
        ..insert('second\n', <String, dynamic>{'bold': true});
      final document = Document.fromDelta(delta);
      //
      expect(const Style(), document.collectStyle(0, 4));
      expect(const Style(), document.collectStyle(1, 3));
      //
      expect(
        const Style.attr({'bold': Attribute.bold}),
        document.collectStyle(5, 3),
      );
      expect(
        const Style.attr({'bold': Attribute.bold}),
        document.collectStyle(8, 3),
      );
      //
      expect(const Style(), document.collectStyle(3, 3));
    });

    /// Links do not cross a line boundary
    /// Enter key inserts newline as plain text without inline styles.
    /// collectStyle needs to retrieve style of preceding line
    test('Links and line boundaries', () {
      final delta = Delta()
        ..insert('A link ')
        ..insert('home page', <String, dynamic>{'link': 'https://unknown.com'})
        ..insert('\n\nplain\n');
      final document = Document.fromDelta(delta);
      //
      const linkStyle = Style.attr({
        'link': LinkAttribute('https://unknown.com'),
      });
      //
      expect(document.collectStyle(15, 0), linkStyle, reason: 'Within Link');
      expect(
        document.collectStyle(16, 0),
        const Style(),
        reason: 'At end of link',
      );
      expect(
        document.collectStyle(17, 0),
        const Style(),
        reason: 'start of blank line',
      );
      expect(
        document.collectStyle(18, 0),
        const Style(),
        reason: 'start of blank line',
      );
    });
  });
  group('cachedPlainText', () {
    late Document document;

    setUp(() {
      document = Document();
    });

    test('is null initially', () {
      expect(document.cachedPlainText, isNull);
    });

    test('updates to null when undo is called', () {
      document.cachedPlainText = 'Non-null cached plain text';
      expect(document.cachedPlainText, isNotNull);

      document.undo();
      expect(document.cachedPlainText, isNull);
    });

    test('updates to null when redo is called', () {
      final document = Document()
        ..cachedPlainText = 'Non-null cached plain text';
      expect(document.cachedPlainText, isNotNull);

      document.redo();
      expect(document.cachedPlainText, isNull);
    });

    test('returns cachedPlainText if not null', () {
      const example = 'Hello, World!';
      document.cachedPlainText = example;

      expect(document.cachedPlainText, example);
    });

    test('sets cachedPlainText if null when toPlainText is called', () {
      document.toPlainText();
      expect(document.cachedPlainText, isNotNull);
    });

    test('sets cachedPlainText correctly when toPlainText is called', () {
      const example = 'Hello\n';
      document = Document.fromDelta(Delta()..insert(example))..toPlainText();

      expect(document.cachedPlainText, isNotNull);
      expect(document.cachedPlainText, example);
    });

    test('sets cachedPlainText to null when loadDocument is called', () {
      document.cachedPlainText = 'Not null';
      expect(document.cachedPlainText, isNotNull);

      document.loadDocument(Delta()..insert('Hello\n'));

      expect(document.cachedPlainText, isNull);
    });

    test('sets cachedPlainText to null when compose is called', () {
      document.cachedPlainText = 'Not null';
      expect(document.cachedPlainText, isNotNull);

      document.compose(Delta()..insert('Hello\n'), ChangeSource.local);

      expect(document.cachedPlainText, isNull);
    });

    test('sets cachedPlainText correctly', () {
      // This test is useful in case this property has a getter and setter.
      document.cachedPlainText = 'Not null';
      expect(document.cachedPlainText, isNotNull);

      document.cachedPlainText = null;
      expect(document.cachedPlainText, isNull);
    });
  });

  group('deltaView', () {
    test('toDelta still returns an independent operations list', () {
      final document = Document.fromDelta(
        Delta()
          ..insert('Hello', {'bold': true})
          ..insert('\n'),
      );
      final view = document.deltaView;
      final copy = document.toDelta();

      expect(identical(copy, view), isFalse);
      expect(identical(copy.operations, view.operations), isFalse);
      copy.operations.clear();

      expect(document.toPlainText(), 'Hello\n');
      expect(document.deltaView, view);
      expect(document.toDelta().first.attributes, {'bold': true});
    });

    test('reflects the current contents without copying', () {
      final document = Document()..insert(0, 'Hello');
      final view = document.deltaView;

      expect(view, document.toDelta());
      expect(identical(view, document.deltaView), isTrue);

      document.insert(5, ' world');
      expect(document.deltaView, document.toDelta());
      expect(view, isNot(document.toDelta()));
    });
  });
}
