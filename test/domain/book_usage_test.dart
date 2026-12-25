import 'package:bib_go/domain/book_usage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('counters survive encoding and skip malformed entries', () {
    const usage = <int, int>{43: 5, 19: 12, 1: 1};
    expect(encodeBookUsage(usage), '1:1,19:12,43:5');
    expect(decodeBookUsage(encodeBookUsage(usage)), usage);
    expect(decodeBookUsage(null), isEmpty);
    expect(decodeBookUsage('43:5,oops,70:2,19:0,1:x'), <int, int>{43: 5});
  });

  test('increment keeps the old map untouched', () {
    const usage = <int, int>{43: 5};
    final next = incrementBookUsage(usage, 43);
    expect(next, <int, int>{43: 6});
    expect(usage, <int, int>{43: 5});
    expect(incrementBookUsage(usage, 19), <int, int>{43: 5, 19: 1});
    expect(identical(incrementBookUsage(usage, 0), usage), isTrue);
  });

  test('frequent books: most opened first, one visit does not count', () {
    const usage = <int, int>{43: 5, 19: 12, 1: 1, 45: 5, 40: 2};
    expect(frequentBookIds(usage), <int>[19, 43, 45, 40]);
    expect(frequentBookIds(usage, limit: 2), <int>[19, 43]);
    expect(frequentBookIds(const <int, int>{1: 1}), isEmpty);
  });
}
