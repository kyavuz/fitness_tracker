import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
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

  test('exercise muscle mapping is stored with its profile exercise', () async {
    final profileId = await db.createProfile('Test');
    final exerciseId = await db.createExercise(profileId, 'Hammer curl');

    await db.setExerciseMuscleMapping(
      exerciseId: exerciseId,
      muscleMappingJson: '{"catalog_id":"Hammer_Curls"}',
    );

    final exercise = await (db.select(
      db.exercises,
    )..where((item) => item.id.equals(exerciseId))).getSingle();
    expect(exercise.muscleMappingJson, '{"catalog_id":"Hammer_Curls"}');
  });

  test(
    'missing reps in a set count as zero when calculating next weight',
    () async {
      final profileId = await db.createProfile('Test');
      final workoutId = await db.createWorkout(profileId, 'Workout A');
      final exerciseId = await db.createExercise(profileId, 'Squat');
      await db.addExerciseToWorkout(workoutId, exerciseId);
      await db.saveRule(
        exerciseId: exerciseId,
        setCount: 3,
        minReps: 8,
        maxReps: 12,
        startingWeight: 40,
        increaseWeight: 2.5,
        decreaseWeight: 2.5,
      );
      final sessionId = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: workoutId,
      );
      for (var setIndex = 0; setIndex < 2; setIndex++) {
        await db.updateSessionSet(
          sessionId: sessionId,
          exerciseId: exerciseId,
          setIndex: setIndex,
          reps: 12,
          performedWeight: 50,
          repsText: '12',
          weightText: '50',
        );
      }

      await db.completeWorkoutSession(sessionId);

      expect(await db.calculatedWeightFor(exerciseId), 50);
    },
  );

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

  test('exercise comments are scoped to a single workout session', () async {
    final profileId = await db.createProfile('Test');
    final workoutId = await db.createWorkout(profileId, 'Workout A');
    final exerciseId = await db.createExercise(profileId, 'Squat');
    await db.addExerciseToWorkout(workoutId, exerciseId);
    final firstSessionId = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );
    final secondSessionId = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );

    await db.updateSessionExerciseComment(
      sessionId: firstSessionId,
      exerciseId: exerciseId,
      comment: 'Keep back straight',
    );
    expect(
      await db.sessionExerciseComment(
        sessionId: firstSessionId,
        exerciseId: exerciseId,
      ),
      'Keep back straight',
    );
    expect(
      await db.sessionExerciseComment(
        sessionId: secondSessionId,
        exerciseId: exerciseId,
      ),
      isNull,
    );

    await db.updateSessionExerciseComment(
      sessionId: firstSessionId,
      exerciseId: exerciseId,
      comment: '',
    );
    expect(
      await db.sessionExerciseComment(
        sessionId: firstSessionId,
        exerciseId: exerciseId,
      ),
      isNull,
    );
  });

  test(
    'latest exercise performance uses the most recently edited prior session',
    () async {
      final profileId = await db.createProfile('Test');
      final firstWorkoutId = await db.createWorkout(profileId, 'Workout A');
      final secondWorkoutId = await db.createWorkout(profileId, 'Workout B');
      final exerciseId = await db.createExercise(profileId, 'Hammer curl');
      await db.addExerciseToWorkout(firstWorkoutId, exerciseId);
      await db.addExerciseToWorkout(secondWorkoutId, exerciseId);
      await db.saveRule(
        exerciseId: exerciseId,
        setCount: 2,
        minReps: 8,
        maxReps: 12,
        startingWeight: 10,
        increaseWeight: 2,
        decreaseWeight: 2,
      );

      final olderSessionId = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: firstWorkoutId,
      );
      final newerSessionId = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: secondWorkoutId,
      );
      final currentSessionId = await db.createWorkoutSession(
        profileId: profileId,
        workoutId: secondWorkoutId,
      );
      for (final (sessionId, repsBySet) in [
        (olderSessionId, [8, 7]),
        (newerSessionId, [10, 9]),
        (currentSessionId, [12, 11]),
      ]) {
        for (var setIndex = 0; setIndex < repsBySet.length; setIndex++) {
          await db.updateSessionSet(
            sessionId: sessionId,
            exerciseId: exerciseId,
            setIndex: setIndex,
            reps: repsBySet[setIndex],
            performedWeight: 10,
            repsText: '${repsBySet[setIndex]}',
            weightText: '10',
          );
        }
      }

      await db.customStatement(
        'UPDATE set_logs SET last_updated_at = ? WHERE session_id = ?',
        [2200000000, olderSessionId],
      );
      await db.customStatement(
        'UPDATE set_logs SET last_updated_at = ? WHERE session_id = ?',
        [2100000000, newerSessionId],
      );

      final previous = await db.latestExercisePerformances(
        profileId: profileId,
        exerciseIds: {exerciseId},
        excludedSessionId: currentSessionId,
      );

      expect(previous[exerciseId]?.repsBySet, {0: 8, 1: 7});
      expect(
        previous[exerciseId]?.performedAt,
        DateTime.fromMillisecondsSinceEpoch(2200000000 * 1000),
      );
    },
  );

  test('schema upgrade moves comments out of workout exercise links', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fitness_tracker_migration_',
    );
    final file = File('${directory.path}/database.sqlite');
    final previousWarningSetting =
        driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final oldDatabase = AppDatabase(NativeDatabase(file));
    var oldDatabaseOpen = true;
    try {
      final profileId = await oldDatabase.createProfile('Test');
      final workoutId = await oldDatabase.createWorkout(profileId, 'Workout A');
      final exerciseId = await oldDatabase.createExercise(profileId, 'Squat');
      await oldDatabase.addExerciseToWorkout(workoutId, exerciseId);
      final originalLink = (await (oldDatabase.select(
        oldDatabase.workoutExercises,
      )..where((link) => link.workoutId.equals(workoutId))).get()).single;

      await oldDatabase.customStatement(
        'ALTER TABLE workout_exercises '
        "ADD COLUMN comment TEXT NOT NULL DEFAULT ''",
      );
      await oldDatabase.customStatement(
        'UPDATE workout_exercises SET comment = ? WHERE id = ?',
        ['Old shared note', originalLink.id],
      );
      await oldDatabase.customStatement('DROP TABLE session_exercise_notes');
      await oldDatabase.customStatement(
        'ALTER TABLE set_logs DROP COLUMN last_updated_at',
      );
      await oldDatabase.customStatement(
        'ALTER TABLE exercises DROP COLUMN muscle_mapping_json',
      );
      await oldDatabase.customStatement(
        'ALTER TABLE profiles DROP COLUMN weight_unit',
      );
      await oldDatabase.customStatement('PRAGMA user_version = 2');
      await oldDatabase.close();
      oldDatabaseOpen = false;

      final upgradedDatabase = AppDatabase(NativeDatabase(file));
      try {
        final upgradedLinks = await upgradedDatabase
            .select(upgradedDatabase.workoutExercises)
            .get();
        expect(upgradedLinks, hasLength(1));
        expect(upgradedLinks.single.exerciseId, exerciseId);
        final profile = await upgradedDatabase
            .select(upgradedDatabase.profiles)
            .getSingle();
        expect(profile.weightUnit, 'kg');
        final columns = await upgradedDatabase
            .customSelect('PRAGMA table_info("workout_exercises")')
            .get();
        expect(
          columns.any((row) => row.read<String>('name') == 'comment'),
          isFalse,
        );
        expect(
          await upgradedDatabase
              .select(upgradedDatabase.sessionExerciseNotes)
              .get(),
          isEmpty,
        );
        final setLogColumns = await upgradedDatabase
            .customSelect('PRAGMA table_info("set_logs")')
            .get();
        expect(
          setLogColumns.any(
            (row) => row.read<String>('name') == 'last_updated_at',
          ),
          isTrue,
        );
      } finally {
        await upgradedDatabase.close();
      }
    } finally {
      if (oldDatabaseOpen) await oldDatabase.close();
      driftRuntimeOptions.dontWarnAboutMultipleDatabases =
          previousWarningSetting;
      await directory.delete(recursive: true);
    }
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

  test('full backup import restores history and replaces duplicates', () async {
    final profileId = await db.createProfile('Target profile');
    final startedAt = DateTime(2026, 12, 1, 10);
    final backup = ProfileBackupData(
      workouts: const [
        BackupWorkout(sourceId: 10, name: 'Workout A', sortOrder: 2),
      ],
      exercises: const [
        BackupExercise(
          sourceId: 20,
          name: 'Squat',
          muscleMappingJson: '{"catalog_id":"Hammer_Curls"}',
        ),
      ],
      rules: const [
        BackupRule(
          sourceExerciseId: 20,
          setCount: 1,
          minReps: 8,
          maxReps: 12,
          startingWeight: 60,
          increaseWeight: 2.5,
          decreaseWeight: 2.5,
        ),
      ],
      workoutExercises: const [
        BackupWorkoutExercise(
          sourceWorkoutId: 10,
          sourceExerciseId: 20,
          sortOrder: 0,
        ),
      ],
      sessions: [
        BackupSession(
          sourceId: 30,
          sourceWorkoutId: 10,
          startedAt: startedAt,
          completedAt: startedAt.add(const Duration(minutes: 45)),
          snapshotJson: '{"workoutWeek":2}',
        ),
      ],
      exerciseNotes: const [
        BackupSessionExerciseNote(
          sourceSessionId: 30,
          sourceExerciseId: 20,
          comment: 'Keep back straight',
        ),
      ],
      setLogs: const [
        BackupSetLog(
          sourceSessionId: 30,
          sourceExerciseId: 20,
          setIndex: 0,
          reps: 10,
          performedWeight: 60,
          calculatedWeight: 60,
          ruleSnapshotJson: '{"setCount":1}',
          completed: true,
        ),
      ],
      measurements: [
        BackupMeasurement(measuredAt: startedAt, valuesJson: '{"weight":80}'),
      ],
    );

    await db.importProfileBackup(
      profileId: profileId,
      backup: backup,
      includeWorkouts: true,
      includeHistory: true,
    );
    await db.importProfileBackup(
      profileId: profileId,
      backup: backup,
      includeWorkouts: true,
      includeHistory: true,
    );

    final sessions = await (db.select(
      db.sessions,
    )..where((session) => session.profileId.equals(profileId))).get();
    expect(sessions, hasLength(1));
    expect(sessions.single.startedAt, startedAt);
    expect(jsonDecode(sessions.single.snapshotJson)['workoutWeek'], 2);
    final importedExercise = await (db.select(
      db.exercises,
    )..where((item) => item.name.equals('Squat'))).getSingle();
    expect(importedExercise.muscleMappingJson, '{"catalog_id":"Hammer_Curls"}');
    expect(
      await db.sessionExerciseComment(
        sessionId: sessions.single.id,
        exerciseId: importedExercise.id,
      ),
      'Keep back straight',
    );
    final importedProfile = await (db.select(
      db.profiles,
    )..where((item) => item.id.equals(profileId))).getSingle();
    expect(importedProfile.name, 'Target profile');
    expect(await db.setLogsForSession(sessions.single.id), hasLength(1));
    expect(
      await (db.select(
        db.bodyMeasurements,
      )..where((measurement) => measurement.profileId.equals(profileId))).get(),
      hasLength(1),
    );
  });

  test(
    'movement-only import leaves workout structure and history empty',
    () async {
      final profileId = await db.createProfile('Target profile');
      const backup = ProfileBackupData(
        workouts: [BackupWorkout(sourceId: 1, name: 'Workout A', sortOrder: 0)],
        exercises: [BackupExercise(sourceId: 2, name: 'Squat')],
        rules: [],
        workoutExercises: [],
        sessions: [],
        setLogs: [],
        measurements: [],
      );

      await db.importProfileBackup(
        profileId: profileId,
        backup: backup,
        includeWorkouts: false,
        includeHistory: false,
      );

      expect(await db.select(db.exercises).get(), hasLength(1));
      expect(await db.select(db.workouts).get(), isEmpty);
      expect(await db.select(db.sessions).get(), isEmpty);
    },
  );

  test('structure-only import restores workouts without history', () async {
    final profileId = await db.createProfile('Target profile');
    final startedAt = DateTime(2026, 12, 1);
    final backup = ProfileBackupData(
      workouts: [BackupWorkout(sourceId: 1, name: 'Workout A', sortOrder: 0)],
      exercises: [BackupExercise(sourceId: 2, name: 'Squat')],
      rules: const [],
      workoutExercises: const [
        BackupWorkoutExercise(
          sourceWorkoutId: 1,
          sourceExerciseId: 2,
          sortOrder: 0,
        ),
      ],
      sessions: [
        BackupSession(
          sourceId: 3,
          sourceWorkoutId: 1,
          startedAt: startedAt,
          completedAt: startedAt.add(const Duration(hours: 1)),
          snapshotJson: '{}',
        ),
      ],
      setLogs: const [],
      measurements: const [],
    );

    await db.importProfileBackup(
      profileId: profileId,
      backup: backup,
      includeWorkouts: true,
      includeHistory: false,
    );

    expect(await db.select(db.workouts).get(), hasLength(1));
    expect(await db.select(db.exercises).get(), hasLength(1));
    expect(await db.select(db.workoutExercises).get(), hasLength(1));
    expect(await db.select(db.sessions).get(), isEmpty);
    expect(await db.select(db.setLogs).get(), isEmpty);
  });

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

  test('a saved exercise comment can be edited and removed', () async {
    final profileId = await db.createProfile('Test');
    final workoutId = await db.createWorkout(profileId, 'Workout A');
    final exerciseId = await db.createExercise(profileId, 'Squat');
    await db.addExerciseToWorkout(workoutId, exerciseId);
    final sessionId = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );

    Future<String?> save(String comment) async {
      await db.updateSessionExerciseComment(
        sessionId: sessionId,
        exerciseId: exerciseId,
        comment: comment,
      );
      return db.sessionExerciseComment(
        sessionId: sessionId,
        exerciseId: exerciseId,
      );
    }

    expect(await save('first'), 'first');
    expect(await save('second'), 'second');
    expect(await save(''), isNull);
  });
}

Future<int> _workoutWeekForSession(AppDatabase db, int sessionId) async {
  final session = await (db.select(
    db.sessions,
  )..where((item) => item.id.equals(sessionId))).getSingle();
  return (jsonDecode(session.snapshotJson)
          as Map<String, dynamic>)['workoutWeek']
      as int;
}
