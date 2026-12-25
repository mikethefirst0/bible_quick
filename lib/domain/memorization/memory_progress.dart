/// Persisted Leitner spaced-repetition progress for a single [MemoryCard].
class MemoryProgress {
  /// Creates a [MemoryProgress].
  const MemoryProgress({
    required this.cardId,
    this.box = 0,
    this.correctCount = 0,
    this.wrongCount = 0,
    this.streak = 0,
    this.lastReviewedAt = 0,
    this.nextReviewAt = 0,
  });

  /// Creates a [MemoryProgress] from a SQLite `memory_progress` row map.
  factory MemoryProgress.fromMap(Map<String, Object?> map) {
    return MemoryProgress(
      cardId: map['card_id']! as String,
      box: map['box'] as int? ?? 0,
      correctCount: map['correct_count'] as int? ?? 0,
      wrongCount: map['wrong_count'] as int? ?? 0,
      streak: map['streak'] as int? ?? 0,
      lastReviewedAt: map['last_reviewed_at'] as int? ?? 0,
      nextReviewAt: map['next_review_at'] as int? ?? 0,
    );
  }

  /// Identifier matching `MemoryCard.id`.
  final String cardId;

  /// Current Leitner box (`0..5`).
  final int box;

  /// Cumulative number of correct answers.
  final int correctCount;

  /// Cumulative number of incorrect answers.
  final int wrongCount;

  /// Current consecutive clean-or-assisted answer streak.
  final int streak;

  /// Epoch milliseconds of the last review (`0` if unseen).
  final int lastReviewedAt;

  /// Epoch milliseconds when this card becomes due for review.
  final int nextReviewAt;

  /// Cards reaching Leitner box 3 (`>= 3 days` interval) count as mastered.
  bool get isMastered => box >= 3;

  /// Whether the user has made a mistake that has not yet recovered past box 0.
  bool get hasUnresolvedMistake => wrongCount > 0 && box == 0;

  /// Whether this reviewed card is due at timestamp [nowMs].
  bool isDueAt(int nowMs) => lastReviewedAt > 0 && nextReviewAt <= nowMs;

  /// Returns a copy with overridden fields.
  MemoryProgress copyWith({
    String? cardId,
    int? box,
    int? correctCount,
    int? wrongCount,
    int? streak,
    int? lastReviewedAt,
    int? nextReviewAt,
  }) {
    return MemoryProgress(
      cardId: cardId ?? this.cardId,
      box: box ?? this.box,
      correctCount: correctCount ?? this.correctCount,
      wrongCount: wrongCount ?? this.wrongCount,
      streak: streak ?? this.streak,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
      nextReviewAt: nextReviewAt ?? this.nextReviewAt,
    );
  }

  /// Converts this progress record into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'card_id': cardId,
      'box': box,
      'correct_count': correctCount,
      'wrong_count': wrongCount,
      'streak': streak,
      'last_reviewed_at': lastReviewedAt,
      'next_review_at': nextReviewAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MemoryProgress &&
        other.cardId == cardId &&
        other.box == box &&
        other.correctCount == correctCount &&
        other.wrongCount == wrongCount &&
        other.streak == streak &&
        other.lastReviewedAt == lastReviewedAt &&
        other.nextReviewAt == nextReviewAt;
  }

  @override
  int get hashCode => Object.hash(
    cardId,
    box,
    correctCount,
    wrongCount,
    streak,
    lastReviewedAt,
    nextReviewAt,
  );

  @override
  String toString() =>
      'MemoryProgress(cardId: $cardId, box: $box, correct: $correctCount, '
      'wrong: $wrongCount, streak: $streak, lastReviewedAt: $lastReviewedAt, '
      'nextReviewAt: $nextReviewAt)';
}
