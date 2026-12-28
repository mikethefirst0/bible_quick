/// Immutable model representing a free-form personal Bible record.
class BibleRecord {
  /// Creates a [BibleRecord] instance.
  const BibleRecord({
    this.id,
    this.title = '',
    required this.text,
    this.folder = '',
    this.tags = const <String>[],
    this.pinned = false,
    int? createdAt,
    required this.updatedAt,
  }) : createdAt = createdAt ?? 0;

  /// Creates a [BibleRecord] from a SQLite row map.
  factory BibleRecord.fromMap(Map<String, Object?> map) {
    return BibleRecord(
      id: map['id'] as int?,
      title: (map['title'] as String?) ?? '',
      text: map['text']! as String,
      folder: (map['folder'] as String?) ?? '',
      tags: parseTags((map['tags'] as String?) ?? ''),
      pinned: ((map['pinned'] as int?) ?? 0) != 0,
      createdAt: map['created_at']! as int,
      updatedAt: map['updated_at']! as int,
    );
  }

  /// Auto-increment SQLite primary key, or `null` before persistence.
  final int? id;

  /// Optional short heading shown above the record body.
  final String title;

  /// Record body with normalized scripture references and light markup.
  final String text;

  /// Optional folder name grouping the record, or an empty string.
  final String folder;

  /// Tags attached to the record (normalized: trimmed, non-empty, unique).
  final List<String> tags;

  /// Whether the record is pinned to the top of the list.
  final bool pinned;

  /// Creation timestamp in Unix epoch milliseconds.
  final int createdAt;

  /// Last edit timestamp in Unix epoch milliseconds.
  final int updatedAt;

  /// Parses a comma-separated [raw] tag list into trimmed unique tags.
  static List<String> parseTags(String raw) {
    final seen = <String>{};
    final tags = <String>[];
    for (final part in raw.split(',')) {
      final tag = part.trim();
      if (tag.isEmpty) {
        continue;
      }
      if (seen.add(tag.toLowerCase())) {
        tags.add(tag);
      }
    }
    return List<String>.unmodifiable(tags);
  }

  /// Returns the searchable text used for the normalized FTS index.
  String get searchableText => <String>[
    title,
    text,
    folder,
    ...tags,
  ].where((part) => part.trim().isNotEmpty).join(' ');

  /// Title used for alphabetical sorting: explicit title or first body line.
  String get sortTitle {
    final explicit = title.trim();
    if (explicit.isNotEmpty) {
      return explicit;
    }
    for (final rawLine in text.split('\n')) {
      final line = rawLine
          .trim()
          .replaceFirst(RegExp(r'^#{1,6}\s+'), '')
          .replaceFirst(RegExp(r'^([-*•]|\d+[.)])\s+'), '')
          .replaceAll('**', '')
          .replaceAll('*', '')
          .trim();
      if (line.isNotEmpty) {
        return line;
      }
    }
    return '';
  }

  /// Returns a copy with overridden fields.
  BibleRecord copyWith({
    int? id,
    String? title,
    String? text,
    String? folder,
    List<String>? tags,
    bool? pinned,
    int? createdAt,
    int? updatedAt,
  }) {
    return BibleRecord(
      id: id ?? this.id,
      title: title ?? this.title,
      text: text ?? this.text,
      folder: folder ?? this.folder,
      tags: tags ?? this.tags,
      pinned: pinned ?? this.pinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Converts this record into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      if (id != null) 'id': id,
      'title': title,
      'text': text,
      'folder': folder,
      'tags': tags.join(', '),
      'pinned': pinned ? 1 : 0,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BibleRecord &&
        other.id == id &&
        other.title == title &&
        other.text == text &&
        other.folder == folder &&
        _sameTags(other.tags, tags) &&
        other.pinned == pinned &&
        other.createdAt == createdAt &&
        other.updatedAt == updatedAt;
  }

  static bool _sameTags(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    text,
    folder,
    Object.hashAll(tags),
    pinned,
    createdAt,
    updatedAt,
  );

  @override
  String toString() =>
      'BibleRecord(id: $id, title: $title, text: $text, folder: $folder, '
      'tags: $tags, pinned: $pinned, createdAt: $createdAt, '
      'updatedAt: $updatedAt)';
}
