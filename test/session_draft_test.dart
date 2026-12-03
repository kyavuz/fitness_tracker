import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('draft workout saves set input and resumes until completed', () async {
    final profileId = await db.createProfile('Test');
    final workoutId = await db.createWorkout(profileId, 'Workout A');
    final firstExerciseId = await db.createExercise(profileId, 'Squat');
    final secondExerciseId = await db.createExercise(profileId, 'Press');
    await db.addExerciseToWorkout(workoutId, firstExerciseId);
    await db.addExerciseToWorkout(workoutId, secondExerciseId);
    for (final exerciseId in [firstExerciseId, secondExerciseId]) {
      await db.saveRule(
        exerciseId: exerciseId,
        setCount: 2,
        minReps: 8,
        maxReps: 12,
        startingWeight: 40,
        increaseWeight: 2.5,
        decreaseWeight: 2.5,
      );
    }

    final sessionId = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );
    expect(await db.latestUnfinishedSession(profileId), isNotNull);

    await db.updateSessionSet(
      sessionId: sessionId,
      exerciseId: secondExerciseId,
      setIndex: 0,
      reps: 10,
      performedWeight: 42.5,
      repsText: '10',
      weightText: '42.5',
    );
    final secondSet = await db.setLogForSession(
      sessionId: sessionId,
      exerciseId: secondExerciseId,
      setIndex: 0,
    );
    expect(secondSet?.completed, isTrue);
    expect(secondSet?.performedWeight, 42.5);
    expect(
      (jsonDecode(secondSet!.ruleSnapshotJson)
          as Map<String, dynamic>)['inputWeight'],
      '42.5',
    );
    final firstExerciseSet = await db.setLogForSession(
      sessionId: sessionId,
      exerciseId: firstExerciseId,
      setIndex: 0,
    );
    expect(firstExerciseSet?.completed, isFalse);

    await db.completeWorkoutSession(sessionId);
    expect(await db.latestUnfinishedSession(profileId), isNull);
  });

  test('discarding a draft removes it and its saved sets', () async {
    final profileId = await db.createProfile('Test');
    final workoutId = await db.createWorkout(profileId, 'Workout A');
    final exerciseId = await db.createExercise(profileId, 'Squat');
    await db.addExerciseToWorkout(workoutId, exerciseId);
    final sessionId = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );

    await db.discardWorkoutSession(sessionId);

    expect(await db.latestUnfinishedSession(profileId), isNull);
    expect(await db.setLogsForSession(sessionId), isEmpty);
  });

  test(
    'clearing profile data preserves its profile and removes its content',
    () async {
      final profileId = await db.createProfile('New profile');
      final workoutId = await db.createWorkout(profileId, 'Workout A');
      final exerciseId = await db.createExercise(profileId, 'Squat');
      await db.addExerciseToWorkout(workoutId, exerciseId);
      final sessionId = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutId,
      );

      await db.clearProfileData(profileId);

      final profile = await (db.select(
        db.profiles,
      )..where((item) => item.id.equals(profileId))).getSingleOrNull();
      expect(profile?.name, 'New profile');
      expect(
        await (db.select(
          db.workouts,
        )..where((workout) => workout.profileId.equals(profileId))).get(),
        isEmpty,
      );
      expect(
        await (db.select(
          db.exercises,
        )..where((exercise) => exercise.profileId.equals(profileId))).get(),
        isEmpty,
      );
      expect(await db.setLogsForSession(sessionId), isEmpty);
    },
  );

  test(
    'unfinished session lookup is limited to the requested workout',
    () async {
      final profileId = await db.createProfile('Test');
      final workoutA = await db.createWorkout(profileId, 'Workout A');
      final workoutB = await db.createWorkout(profileId, 'Workout B');
      final sessionId = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutA,
      );

      expect(
        await db.unfinishedSessionForWorkout(
          profileId: profileId,
          workoutId: workoutA,
        ),
        isNotNull,
      );
      expect(
        await db.unfinishedSessionForWorkout(
          profileId: profileId,
          workoutId: workoutB,
        ),
        isNull,
      );
      expect(await db.latestUnfinishedSession(profileId), isNotNull);
      await db.discardWorkoutSession(sessionId);
    },
  );

  test(
    'workout cycles advance even when sessions share a calendar week',
    () async {
      final profileId = await db.createProfile('Test');
      final workoutA = await db.createWorkout(profileId, 'Workout A');
      final workoutB = await db.createWorkout(profileId, 'Workout B');

      final firstA = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutA,
      );
      final firstWeek = await _workoutWeekForSession(db, firstA);
      await db.completeWorkoutSession(firstA);

      final firstB = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutB,
      );
      expect(await _workoutWeekForSession(db, firstB), firstWeek);
      await db.completeWorkoutSession(firstB);

      final secondA = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutA,
      );
      final secondWeek = await _workoutWeekForSession(db, secondA);
      expect(secondWeek, firstWeek + 1);
      await db.completeWorkoutSession(secondA);

      final secondB = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutB,
      );
      expect(await _workoutWeekForSession(db, secondB), secondWeek);
    },
  );

  test(
    'clearing a workout removes exercises but preserves the workout',
    () async {
      final profileId = await db.createProfile('Test');
      final workoutId = await db.createWorkout(profileId, 'Workout A');
      final exerciseId = await db.createExercise(profileId, 'Squat');
      await db.addExerciseToWorkout(workoutId, exerciseId);
      final sessionId = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutId,
      );

      await db.clearWorkout(workoutId);

      expect(
        await (db.select(
          db.workoutExercises,
        )..where((link) => link.workoutId.equals(workoutId))).get(),
        isEmpty,
      );
      expect(
        await (db.select(
          db.workouts,
        )..where((workout) => workout.id.equals(workoutId))).getSingleOrNull(),
        isNotNull,
      );
      expect(
        await (db.select(
          db.sessions,
        )..where((session) => session.id.equals(sessionId))).getSingleOrNull(),
        isNotNull,
      );
      await db.discardWorkoutSession(sessionId);
    },
  );
}

Future<int> _workoutWeekForSession(AppDatabase db, int sessionId) async {
  final session = await (db.select(
    db.sessions,
  )..where((item) => item.id.equals(sessionId))).getSingle();
  return (jsonDecode(session.snapshotJson)
          as Map<String, dynamic>)['workoutWeek']
      as int;
}
