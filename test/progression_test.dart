import 'package:flutter_test/flutter_test.dart';
import 'package:fitness_tracker/progression.dart';

void main() {
  test('classifies progression outcomes with missing sets counted as zero', () {
    expect(
      classifyProgressionOutcome(
        completedReps: [15, 15, 15],
        minReps: 12,
        maxReps: 15,
      ),
      ProgressionOutcome.successful,
    );
    expect(
      classifyProgressionOutcome(
        completedReps: [10, 11, 12],
        minReps: 12,
        maxReps: 15,
      ),
      ProgressionOutcome.unsuccessful,
    );
    expect(
      classifyProgressionOutcome(
        completedReps: [12, null, 14],
        minReps: 12,
        maxReps: 15,
      ),
      ProgressionOutcome.unsuccessful,
    );
    expect(
      classifyProgressionOutcome(
        completedReps: [12, 12, null],
        minReps: 8,
        maxReps: 12,
      ),
      ProgressionOutcome.unchanged,
    );
  });

  test('marks sets without completed reps as unavailable', () {
    expect(
      classifyProgressionOutcome(
        completedReps: [null, null],
        minReps: 8,
        maxReps: 12,
      ),
      ProgressionOutcome.unavailable,
    );
  });

  test('keeps weight for average between inclusive targets', () {
    final result = calculateProgression(
      completedReps: [12, 12, 12],
      lastPerformedWeight: 50,
      startingWeight: 40,
      minReps: 12,
      maxReps: 15,
      increaseWeight: 2.5,
      decreaseWeight: 2.5,
    );
    expect(result.nextWeight, 50);
    expect(result.decision, 'Keep weight');
  });

  test('decreases weight below minimum using performed weight', () {
    final result = calculateProgression(
      completedReps: [10, 11, 12],
      lastPerformedWeight: 55,
      startingWeight: 40,
      minReps: 12,
      maxReps: 15,
      increaseWeight: 5,
      decreaseWeight: 2.5,
    );
    expect(result.nextWeight, 52.5);
    expect(result.decision, 'Decrease weight');
  });

  test('increases weight at maximum using performed weight', () {
    final result = calculateProgression(
      completedReps: [15, 15, 15],
      lastPerformedWeight: 60,
      startingWeight: 40,
      minReps: 12,
      maxReps: 15,
      increaseWeight: 5,
      decreaseWeight: 2.5,
    );
    expect(result.nextWeight, 65);
  });

  test('counts incomplete sets as zero in the average', () {
    final result = calculateProgression(
      completedReps: [15, null, 15],
      lastPerformedWeight: 60,
      startingWeight: 40,
      minReps: 12,
      maxReps: 15,
      increaseWeight: 5,
      decreaseWeight: 2.5,
    );
    expect(result.averageReps, 10);
    expect(result.evaluatedSetCount, '2 of 3');
    expect(result.nextWeight, 57.5);
  });
}
