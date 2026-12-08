import 'package:drift/native.dart';
import 'package:fitness_tracker/database.dart';
import 'package:fitness_tracker/main.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late Profile profile;
  late Workout workout;
  late List<int> exerciseIds;

  Future<void> seed() async {
    db = AppDatabase(NativeDatabase.memory());
    final profileId = await db.createProfile('Test');
    profile = await db.select(db.profiles).getSingle();
    final workoutId = await db.createWorkout(profileId, 'Bacak');
    workout = await db.select(db.workouts).getSingle();
    exerciseIds = [];
    for (final name in ['Squat', 'Lunge', 'Deadlift']) {
      final id = await db.createExercise(profileId, name);
      await db.addExerciseToWorkout(workoutId, id);
      exerciseIds.add(id);
    }
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(home: page),
      ),
    );
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  }

  Future<void> saveRule(int exerciseId) => db.saveRule(
    exerciseId: exerciseId,
    setCount: 4,
    minReps: 5,
    maxReps: 7,
    startingWeight: 20,
    increaseWeight: 2.5,
    decreaseWeight: 2.5,
  );

  List<String> namesOnScreen(WidgetTester tester) {
    final names = ['Squat', 'Lunge', 'Deadlift'];
    names.sort(
      (a, b) => tester
          .getTopLeft(find.text(a))
          .dy
          .compareTo(tester.getTopLeft(find.text(b)).dy),
    );
    return names;
  }

  testWidgets('exercise card shows a rule as soon as it is saved', (
    tester,
  ) async {
    await seed();
    await open(tester, Scaffold(body: ExercisesPage(profile: profile)));
    expect(find.text('Kurallar tanımlanmadı'), findsNWidgets(3));

    await saveRule(exerciseIds.first);
    await settle(tester);

    expect(find.textContaining('4 set • 5-7 tekrar'), findsOneWidget);
    await close(tester);
  });

  testWidgets('workout card shows a rule as soon as it is saved', (
    tester,
  ) async {
    await seed();
    await open(tester, WorkoutDetailPage(profile: profile, workout: workout));

    await saveRule(exerciseIds.first);
    await settle(tester);

    expect(find.textContaining('4 set • 5-7 tekrar'), findsOneWidget);
    await close(tester);
  });

  testWidgets('dragged order is kept after reopening the page', (tester) async {
    await seed();
    final page = WorkoutDetailPage(profile: profile, workout: workout);
    await open(tester, page);
    expect(namesOnScreen(tester), ['Squat', 'Lunge', 'Deadlift']);

    final drag = await tester.startGesture(
      tester.getCenter(find.text('Squat')),
    );
    await tester.pump(kLongPressTimeout + kPressTimeout);
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await drag.up();
    await settle(tester);
    expect(namesOnScreen(tester), ['Lunge', 'Deadlift', 'Squat']);

    await tester.pumpWidget(const SizedBox());
    await open(tester, page);
    expect(namesOnScreen(tester), ['Lunge', 'Deadlift', 'Squat']);
    await close(tester);
  });

  test('an exercise added after a removal goes to the end', () async {
    await seed();
    await (db.delete(
      db.workoutExercises,
    )..where((link) => link.exerciseId.equals(exerciseIds.first))).go();

    final added = await db.createExercise(profile.id, 'Hip Thrust');
    await db.addExerciseToWorkout(workout.id, added);

    final links = await db.orderedWorkoutExercises(workout.id).get();
    expect(links.map((link) => link.sortOrder).toSet().length, links.length);
    expect(links.last.exerciseId, added);
    await db.close();
  });
}
