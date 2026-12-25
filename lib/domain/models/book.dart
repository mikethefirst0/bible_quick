/// Immutable metadata model for a Bible book.
class Book {
  /// Creates a [Book] instance.
  const Book({
    required this.id,
    required this.code,
    required this.name,
    required this.chapters,
    required this.abbr,
  });

  /// Creates a [Book] from a SQLite row map.
  factory Book.fromMap(Map<String, Object?> map) {
    return Book(
      id: map['id']! as int,
      code: map['code']! as String,
      name: map['name']! as String,
      chapters: map['chapters']! as int,
      abbr: map['abbr']! as String,
    );
  }

  /// Canonical book number (1..66).
  final int id;

  /// Short uppercase quick-input code (e.g. `БТ`, `1СМ`).
  final String code;

  /// Display book name in Russian.
  final String name;

  /// Total number of chapters in this book.
  final int chapters;

  /// Short display abbreviation without trailing periods (e.g. `Мф`, `1 Кор`).
  final String abbr;

  /// Converts this book into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'code': code,
      'name': name,
      'chapters': chapters,
      'abbr': abbr,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Book &&
        other.id == id &&
        other.code == code &&
        other.name == name &&
        other.chapters == chapters &&
        other.abbr == abbr;
  }

  @override
  int get hashCode => Object.hash(id, code, name, chapters, abbr);

  @override
  String toString() =>
      'Book(id: $id, code: $code, name: $name, chapters: $chapters, abbr: $abbr)';
}
