enum ProgressionOutcome { successful, unsuccessful, unchanged, unavailable }

ProgressionOutcome classifyProgressionOutcome({
  required List<double?> completedReps,
  required int minReps,
  required int maxReps,
}) {
  final enteredReps = completedReps.whereType<double>().toList();
  if (enteredReps.isEmpty) return ProgressionOutcome.unavailable;

  final average =
      completedReps.map((reps) => reps ?? 0).reduce((a, b) => a + b) /
      completedReps.length;
  if (average < minReps) return ProgressionOutcome.unsuccessful;
  if (average >= maxReps) return ProgressionOutcome.successful;
  return ProgressionOutcome.unchanged;
}

class ProgressionResult {
  final double averageReps;
  final double nextWeight;
  final String evaluatedSetCount;
  final String decision;

  const ProgressionResult({
    required this.averageReps,
    required this.nextWeight,
    required this.evaluatedSetCount,
    required this.decision,
  });
}

ProgressionResult calculateProgression({
  required List<double?> completedReps,
  required double lastPerformedWeight,
  required double startingWeight,
  required int minReps,
  required int maxReps,
  required double increaseWeight,
  required double decreaseWeight,
}) {
  final enteredReps = completedReps.whereType<double>().toList();
  if (enteredReps.isEmpty) {
    return ProgressionResult(
      averageReps: 0,
      nextWeight: lastPerformedWeight > 0
          ? lastPerformedWeight
          : startingWeight,
      evaluatedSetCount: '0 of ${completedReps.length}',
      decision: 'No completed sets',
    );
  }
  final average =
      completedReps.map((reps) => reps ?? 0).reduce((a, b) => a + b) /
      completedReps.length;
  final base = lastPerformedWeight > 0 ? lastPerformedWeight : startingWeight;
  String decision;
  double next;
  if (average < minReps) {
    next = (base - decreaseWeight).clamp(0, double.infinity);
    decision = 'Decrease weight';
  } else if (average >= maxReps) {
    next = base + increaseWeight;
    decision = 'Increase weight';
  } else {
    next = base;
    decision = 'Keep weight';
  }
  return ProgressionResult(
    averageReps: average,
    nextWeight: next,
    evaluatedSetCount: '${enteredReps.length} of ${completedReps.length}',
    decision: decision,
  );
}
