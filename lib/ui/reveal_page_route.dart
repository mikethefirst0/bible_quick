import 'fast_page_route.dart';

/// Page route for opening the reader (from the keypad, search and lists).
///
/// Kept as a named route for call sites; it uses the shared app page
/// transition from [FastPageRoute] (fade + 24 dp slide-up, see
/// `AppPageTransitionsBuilder`) so the reader opens with the same motion as
/// every other screen.
class RevealPageRoute<T> extends FastPageRoute<T> {
  /// Creates a [RevealPageRoute] building [builder].
  RevealPageRoute({required super.builder, super.settings});
}
