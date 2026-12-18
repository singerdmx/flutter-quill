import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:flutter_quill/src/rules/insert.dart';
import 'package:test/test.dart';

const rule = AutoFormatMultipleLinksRule();

void main() {
  test('URL completion formats the exact range after a UTF-16 prefix', () {
    const prefix = '😀中文\n\t';
    const url = 'https://example.org/path';
    final doc = Document.fromJson([
      {'insert': '😀中文\n\thttps://example.org/pth \n'},
    ]);
    addTearDown(doc.close);
    final at = prefix.length + url.indexOf('ath');
    final change = rule.apply(doc, at, data: 'a', len: 0);
    final expected =
        (Delta()
              ..retain(at)
              ..insert('a'))
            .compose(
              Delta()
                ..retain(prefix.length)
                ..retain(url.length, {'link': url}),
            );
    expect(change, expected);
  });

  test('local lookup agrees with full-text lookup at every caret', () {
    // An embed on a separate line selects the original lookup path without
    // changing any word in the sample.
    for (final text in [
      '\n',
      '中文😀 http://a.test/path?x=1  https://b.test/#片段\n\n',
      '\t https://a.test\tb \r\n\u3000https://x.test/\u00a0\n',
      '第一行\nhttps://example.org/abc\n末尾\n',
    ]) {
      final local = Document.fromJson([
        {'insert': text},
      ]);
      final reference = Document.fromJson([
        {'insert': text},
        {
          'insert': {'image': 'https://example.org/p.png'},
        },
        {'insert': '\n'},
      ]);
      addTearDown(local.close);
      addTearDown(reference.close);
      expect(reference.toPlainText(), startsWith(text));
      for (var i = 0; i < text.length; i++) {
        if ((text.codeUnitAt(i) & 0xfc00) == 0xdc00) continue;
        for (final data in [
          '测',
          ' ',
          '\n',
          '/',
          'https://a.test https://b.test',
        ]) {
          expect(
            rule.apply(local, i, data: data, len: 0)?.toJson(),
            rule.apply(reference, i, data: data, len: 0)?.toJson(),
            reason: 'text=$text offset=$i data=$data',
          );
        }
      }
    }
  });

  test('style boundaries inside a URL do not split the word', () {
    const text = '之前 https://example.org/path 之后\n';
    final plain = Document.fromJson([
      {'insert': text},
    ]);
    final styled = Document.fromJson([
      {'insert': '之前 https://exa'},
      {
        'insert': 'mple',
        'attributes': {'bold': true},
      },
      {'insert': '.org/path 之后\n'},
    ]);
    addTearDown(plain.close);
    addTearDown(styled.close);
    for (var i = 0; i < text.length; i++) {
      expect(
        rule.apply(styled, i, data: 'x', len: 0)?.toJson(),
        rule.apply(plain, i, data: 'x', len: 0)?.toJson(),
        reason: 'offset=$i',
      );
    }
  });
}
