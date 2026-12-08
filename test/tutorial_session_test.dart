import 'package:drift/native.dart';
import 'package:fitness_tracker/database.dart';
import 'package:fitness_tracker/main.dart';
import 'package:fitness_tracker/tutorial/tutorial.dart';
import 'package:fitness_tracker/tutorial/tutorial_steps.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('every step of the workout tour is shown', (tester) async {
    tester.view.physicalSize = const Size(1260, 2280);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase(NativeDatabase.memory());
    final profileId = await db.createProfile('Test');
    final profile = await db.select(db.profiles).getSingle();
    final workoutId = await db.createWorkout(profileId, 'Bacak');
    final workout = await db.select(db.workouts).getSingle();
    final exerciseId = await db.createExercise(profileId, 'Squat');
    await db.addExerciseToWorkout(workoutId, exerciseId);
    await db.saveRule(
      exerciseId: exerciseId,
      setCount: 3,
      minReps: 8,
      maxReps: 12,
      startingWeight: 0,
      increaseWeight: 2.5,
      decreaseWeight: 2.5,
    );
    final sessionId = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: TutorialHost(
          createStore: () => TutorialStore(hasProfiles: () async => false),
          child: MaterialApp(
            home: SessionPage(
              profile: profile,
              workout: workout,
              sessionId: sessionId,
            ),
          ),
        ),
      ),
    );
    await _settle(tester);

    final steps = tutorialSteps
        .where((step) => step.id.startsWith('session.'))
        .toList();
    for (final step in steps) {
      expect(find.text(step.text), findsOneWidget, reason: step.id);
      await tester.tap(
        find.widgetWithText(
          FilledButton,
          step == steps.last ? 'Anladım' : 'İleri',
        ),
      );
      await _settle(tester);
    }
    expect(find.text('Tümünü kapat'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await db.close();
  });
}
