import 'package:bib_go/domain/book_number_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('first digit excludes zero', () {
    expect(BookNumberInput.allowedDigits(''), {1, 2, 3, 4, 5, 6, 7, 8, 9});
  });

  test('prefixes are limited to 66 books', () {
    expect(BookNumberInput.allowedDigits('6'), {0, 1, 2, 3, 4, 5, 6});
    expect(BookNumberInput.allowedDigits('1'), {0, 1, 2, 3, 4, 5, 6, 7, 8, 9});
    expect(BookNumberInput.allowedDigits('7'), isEmpty);
  });

  test('completion: 7 and 66 advance at once, 1 and 6 wait', () {
    expect(BookNumberInput.isComplete('7'), isTrue);
    expect(BookNumberInput.isComplete('66'), isTrue);
    expect(BookNumberInput.isComplete('19'), isTrue);
    expect(BookNumberInput.isComplete('1'), isFalse);
    expect(BookNumberInput.isComplete('6'), isFalse);
    expect(BookNumberInput.bookNumber('67'), isNull);
    expect(BookNumberInput.bookNumber(''), isNull);
  });
}
