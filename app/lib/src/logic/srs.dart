import 'dart:math' as math;

/// Palier d'intervalle (en jours) après une réussite.
const List<int> reviewSteps = [0, 1, 3, 7, 14, 30, 60, 120];

class SrsState {
  const SrsState({
    this.streak = 0,
    this.lapses = 0,
    this.ease = 2.3,
    this.intervalDays = 0,
    this.dueAt,
  });

  final int streak;
  final int lapses;
  final double ease;
  final int intervalDays;
  final DateTime? dueAt;

  bool isDue(DateTime now) => dueAt == null || !dueAt!.isAfter(now);

  SrsState review({required bool success, required DateTime now}) {
    if (success) {
      final nextStreak = streak + 1;
      final nextInterval = reviewSteps[math.min(
        nextStreak,
        reviewSteps.length - 1,
      )];
      return SrsState(
        streak: nextStreak,
        lapses: lapses,
        ease: math.min(3.0, ease + 0.05),
        intervalDays: nextInterval,
        dueAt: now.add(Duration(days: nextInterval)),
      );
    }

    return SrsState(
      streak: 0,
      lapses: lapses + 1,
      ease: math.max(1.3, ease - 0.2),
      intervalDays: 0,
      dueAt: now.add(const Duration(minutes: 10)),
    );
  }
}
