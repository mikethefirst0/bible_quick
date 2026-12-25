import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/hardware_keyboard_mapper.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Book> allBooks;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  group('mapHardwareKeyToQuickInputAction', () {
    test('maps Cyrillic letters and EN JCUKEN layout fallback during book selection', () {
      final controller = InputController(allBooks);

      final ruM = mapHardwareKeyToQuickInputAction(
        state: controller.state,
        character: 'м',
        isEnter: false,
        isBackspace: false,
        isEscape: false,
        isSpace: false,
        hasModifierKey: false,
      );
      expect(ruM, isA<QuickInputCodeChar>());
      expect((ruM! as QuickInputCodeChar).char, 'М');

      final ruYo = mapHardwareKeyToQuickInputAction(
        state: controller.state,
        character: 'ё',
        isEnter: false,
        isBackspace: false,
        isEscape: false,
        isSpace: false,
        hasModifierKey: false,
      );
      expect((ruYo! as QuickInputCodeChar).char, 'Е');

      // Latin layout keys map to Russian book-code characters: v->М, a->Ф, ,->Б, '->Э
      expect(
        (mapHardwareKeyToQuickInputAction(
                  state: controller.state,
                  character: 'v',
                  isEnter: false,
                  isBackspace: false,
                  isEscape: false,
                  isSpace: false,
                  hasModifierKey: false,
                )!
                as QuickInputCodeChar)
            .char,
        'М',
      );
      expect(
        (mapHardwareKeyToQuickInputAction(
                  state: controller.state,
                  character: 'a',
                  isEnter: false,
                  isBackspace: false,
                  isEscape: false,
                  isSpace: false,
                  hasModifierKey: false,
                )!
                as QuickInputCodeChar)
            .char,
        'Ф',
      );
      expect(
        (mapHardwareKeyToQuickInputAction(
                  state: controller.state,
                  character: ',',
                  isEnter: false,
                  isBackspace: false,
                  isEscape: false,
                  isSpace: false,
                  hasModifierKey: false,
                )!
                as QuickInputCodeChar)
            .char,
        'Б',
      );
      expect(
        (mapHardwareKeyToQuickInputAction(
                  state: controller.state,
                  character: "'",
                  isEnter: false,
                  isBackspace: false,
                  isEscape: false,
                  isSpace: false,
                  hasModifierKey: false,
                )!
                as QuickInputCodeChar)
            .char,
        'Э',
      );

      // Leading digits in book selection map to QuickInputCodeChar
      final bookDigit = mapHardwareKeyToQuickInputAction(
        state: controller.state,
        character: '1',
        isEnter: false,
        isBackspace: false,
        isEscape: false,
        isSpace: false,
        hasModifierKey: false,
      );
      expect(bookDigit, isA<QuickInputCodeChar>());
      expect((bookDigit! as QuickInputCodeChar).char, '1');
    });

    test(
      'maps digits, separators, Enter, Backspace, Escape and ignores modifiers',
      () {
        final controller = InputController(allBooks);
        controller.inputCodeChar('М');
        controller.inputCodeChar('Ф');

        // Cannot colon/space before entering chapter
        expect(
          mapHardwareKeyToQuickInputAction(
            state: controller.state,
            character: ':',
            isEnter: false,
            isBackspace: false,
            isEscape: false,
            isSpace: false,
            hasModifierKey: false,
          ),
          isNull,
        );

        final chDigit = mapHardwareKeyToQuickInputAction(
          state: controller.state,
          character: '6',
          isEnter: false,
          isBackspace: false,
          isEscape: false,
          isSpace: false,
          hasModifierKey: false,
        );
        expect((chDigit! as QuickInputDigit).digit, 6);
        controller.inputDigit(6);

        // Colon, semicolon, dot, slash, and space all enter verse mode after a valid chapter
        for (final sep in const <String>[':', ';', '.', '/']) {
          expect(
            mapHardwareKeyToQuickInputAction(
              state: controller.state,
              character: sep,
              isEnter: false,
              isBackspace: false,
              isEscape: false,
              isSpace: false,
              hasModifierKey: false,
            ),
            isA<QuickInputColon>(),
          );
        }
        expect(
          mapHardwareKeyToQuickInputAction(
            state: controller.state,
            character: ' ',
            isEnter: false,
            isBackspace: false,
            isEscape: false,
            isSpace: true,
            hasModifierKey: false,
          ),
          isA<QuickInputColon>(),
        );

        controller.inputColon();
        controller.inputDigit(3);
        controller.inputDigit(3);

        expect(
          mapHardwareKeyToQuickInputAction(
            state: controller.state,
            character: null,
            isEnter: true,
            isBackspace: false,
            isEscape: false,
            isSpace: false,
            hasModifierKey: false,
          ),
          isA<QuickInputSubmit>(),
        );

        expect(
          mapHardwareKeyToQuickInputAction(
            state: controller.state,
            character: null,
            isEnter: false,
            isBackspace: true,
            isEscape: false,
            isSpace: false,
            hasModifierKey: false,
          ),
          isA<QuickInputBackspace>(),
        );

        expect(
          mapHardwareKeyToQuickInputAction(
            state: controller.state,
            character: null,
            isEnter: false,
            isBackspace: false,
            isEscape: true,
            isSpace: false,
            hasModifierKey: false,
          ),
          isA<QuickInputClear>(),
        );

        // Modifier shortcuts (Ctrl/Alt/Meta) must be ignored
        expect(
          mapHardwareKeyToQuickInputAction(
            state: controller.state,
            character: 'f',
            isEnter: false,
            isBackspace: false,
            isEscape: false,
            isSpace: false,
            hasModifierKey: true,
          ),
          isNull,
        );
      },
    );

    test('Enter confirms ambiguous exact match', () {
      const syntheticBooks = <Book>[
        Book(id: 1, code: 'ПС', name: 'Книга 1', chapters: 10, abbr: 'Пс'),
        Book(id: 2, code: 'ПСМ', name: 'Книга 2', chapters: 5, abbr: 'Псм'),
      ];
      final controller = InputController(syntheticBooks);
      controller.inputCodeChar('П');
      controller.inputCodeChar('С');

      expect(
        mapHardwareKeyToQuickInputAction(
          state: controller.state,
          character: null,
          isEnter: true,
          isBackspace: false,
          isEscape: false,
          isSpace: false,
          hasModifierKey: false,
        ),
        isA<QuickInputConfirmBook>(),
      );
    });
  });
}
