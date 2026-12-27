/// Immutable model representing a free-form personal Bible record.
class BibleRecord {
  /// Creates a [BibleRecord] instance.
  const BibleRecord({
    this.id,
    required this.text,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Creates a [BibleRecord] from a SQLite row map.
  factory BibleRecord.fromMap(Map<String, Object?> map) {
    return BibleRecord(
      id: map['id'] as int?,
      text: map['text']! as String,
      createdAt: map['created_at']! as int,
      updatedAt: map['updated_at']! as int,
    );
  }

  /// Auto-increment SQLite primary key, or `null` before persistence.
  final int? id;

  /// Record body with normalized scripture references.
  final String text;

  /// Creation timestamp in Unix epoch milliseconds.
  final int createdAt;

  /// Last edit timestamp in Unix epoch milliseconds.
  final int updatedAt;

  /// Returns a copy with overridden fields.
  BibleRecord copyWith({
    int? id,
    String? text,
    int? createdAt,
    int? updatedAt,
  }) {
    return BibleRecord(
      id: id ?? this.id,
      text: text ?? this.text,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Converts this record into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      if (id != null) 'id': id,
      'text': text,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BibleRecord &&
        other.id == id &&
        other.text == text &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(id, text, createdAt, updatedAt);

  @override
  String toString() =>
      'BibleRecord(id: $id, text: $text, createdAt: $createdAt, '
      'updatedAt: $updatedAt)';
}
