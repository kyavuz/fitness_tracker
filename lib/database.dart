import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

class Profiles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

class Workouts extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

class Exercises extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
}

class WorkoutExercises extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get workoutId =>
      integer().references(Workouts, #id, onDelete: KeyAction.cascade)();
  IntColumn get exerciseId =>
      integer().references(Exercises, #id, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

class ExerciseRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get exerciseId =>
      integer().references(Exercises, #id, onDelete: KeyAction.cascade)();
  IntColumn get setCount => integer()();
  IntColumn get minReps => integer()();
  IntColumn get maxReps => integer()();
  RealColumn get startingWeight => real()();
  RealColumn get increaseWeight => real()();
  RealColumn get decreaseWeight => real()();
}

class Sessions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();
  IntColumn get workoutId =>
      integer().references(Workouts, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get snapshotJson => text().withDefault(const Constant('{}'))();
}

@TableIndex(
  name: 'session_exercise_notes_unique',
  columns: {#sessionId, #exerciseId},
  unique: true,
)
class SessionExerciseNotes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId =>
      integer().references(Sessions, #id, onDelete: KeyAction.cascade)();
  IntColumn get exerciseId =>
      integer().references(Exercises, #id, onDelete: KeyAction.cascade)();
  TextColumn get comment => text()();
}

class SetLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get sessionId =>
      integer().references(Sessions, #id, onDelete: KeyAction.cascade)();
  IntColumn get exerciseId =>
      integer().references(Exercises, #id, onDelete: KeyAction.cascade)();
  IntColumn get setIndex => integer()();
  IntColumn get reps => integer().nullable()();
  RealColumn get performedWeight => real().nullable()();
  RealColumn get calculatedWeight => real()();
  TextColumn get ruleSnapshotJson => text().withDefault(const Constant('{}'))();
  BoolColumn get completed => boolean().withDefault(const Constant(false))();
}

class BodyMeasurements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId =>
      integer().references(Profiles, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get measuredAt => dateTime()();
  TextColumn get valuesJson => text()();
}

class BackupWorkout {
  final int sourceId;
  final String name;
  final int sortOrder;

  const BackupWorkout({
    required this.sourceId,
    required this.name,
    required this.sortOrder,
  });
}

class BackupExercise {
  final int sourceId;
  final String name;

  const BackupExercise({required this.sourceId, required this.name});
}

class BackupRule {
  final int sourceExerciseId;
  final int setCount;
  final int minReps;
  final int maxReps;
  final double startingWeight;
  final double increaseWeight;
  final double decreaseWeight;

  const BackupRule({
    required this.sourceExerciseId,
    required this.setCount,
    required this.minReps,
    required this.maxReps,
    required this.startingWeight,
    required this.increaseWeight,
    required this.decreaseWeight,
  });
}

class BackupWorkoutExercise {
  final int sourceWorkoutId;
  final int sourceExerciseId;
  final int sortOrder;

  const BackupWorkoutExercise({
    required this.sourceWorkoutId,
    required this.sourceExerciseId,
    required this.sortOrder,
  });
}

class BackupSessionExerciseNote {
  final int sourceSessionId;
  final int sourceExerciseId;
  final String comment;

  const BackupSessionExerciseNote({
    required this.sourceSessionId,
    required this.sourceExerciseId,
    required this.comment,
  });
}

class BackupSession {
  final int sourceId;
  final int sourceWorkoutId;
  final DateTime startedAt;
  final DateTime? completedAt;
  final String snapshotJson;

  const BackupSession({
    required this.sourceId,
    required this.sourceWorkoutId,
    required this.startedAt,
    required this.completedAt,
    required this.snapshotJson,
  });
}

class BackupSetLog {
  final int sourceSessionId;
  final int sourceExerciseId;
  final int setIndex;
  final int? reps;
  final double? performedWeight;
  final double calculatedWeight;
  final String ruleSnapshotJson;
  final bool completed;

  const BackupSetLog({
    required this.sourceSessionId,
    required this.sourceExerciseId,
    required this.setIndex,
    required this.reps,
    required this.performedWeight,
    required this.calculatedWeight,
    required this.ruleSnapshotJson,
    required this.completed,
  });
}

class BackupMeasurement {
  final DateTime measuredAt;
  final String valuesJson;

  const BackupMeasurement({required this.measuredAt, required this.valuesJson});
}

class ProfileBackupData {
  final List<BackupWorkout> workouts;
  final List<BackupExercise> exercises;
  final List<BackupRule> rules;
  final List<BackupWorkoutExercise> workoutExercises;
  final List<BackupSession> sessions;
  final List<BackupSetLog> setLogs;
  final List<BackupSessionExerciseNote> exerciseNotes;
  final List<BackupMeasurement> measurements;

  const ProfileBackupData({
    required this.workouts,
    required this.exercises,
    required this.rules,
    required this.workoutExercises,
    required this.sessions,
    required this.setLogs,
    this.exerciseNotes = const [],
    required this.measurements,
  });
}

@DriftDatabase(
  tables: [
    Profiles,
    Workouts,
    Exercises,
    WorkoutExercises,
    ExerciseRules,
    Sessions,
    SessionExerciseNotes,
    SetLogs,
    BodyMeasurements,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from == 2) {
        await m.alterTable(TableMigration(workoutExercises));
      }
      if (from < 3) {
        await m.createTable(sessionExerciseNotes);
      }
    },
  );

  Future<int> createProfile(String name) =>
      into(profiles).insert(ProfilesCompanion.insert(name: name));

  Future<void> clearProfileData(int profileId) async {
    await transaction(() => _clearProfileData(profileId));
  }

  Future<void> importProfileBackup({
    required int profileId,
    required ProfileBackupData backup,
    required bool includeWorkouts,
    required bool includeHistory,
  }) async {
    await transaction(() async {
      await _clearProfileData(profileId);

      final workoutIds = <int, int>{};
      if (includeWorkouts) {
        for (final workout in backup.workouts) {
          workoutIds[workout.sourceId] = await into(workouts).insert(
            WorkoutsCompanion.insert(
              profileId: profileId,
              name: workout.name,
              sortOrder: Value(workout.sortOrder),
            ),
          );
        }
      }

      final exerciseIds = <int, int>{};
      for (final exercise in backup.exercises) {
        exerciseIds[exercise.sourceId] = await into(exercises).insert(
          ExercisesCompanion.insert(profileId: profileId, name: exercise.name),
        );
      }

      for (final rule in backup.rules) {
        final exerciseId = exerciseIds[rule.sourceExerciseId];
        if (exerciseId == null) {
          throw StateError(
            'Kural için hareket eşleşmesi bulunamadı: ${rule.sourceExerciseId}',
          );
        }
        await into(exerciseRules).insert(
          ExerciseRulesCompanion.insert(
            exerciseId: exerciseId,
            setCount: rule.setCount,
            minReps: rule.minReps,
            maxReps: rule.maxReps,
            startingWeight: rule.startingWeight,
            increaseWeight: rule.increaseWeight,
            decreaseWeight: rule.decreaseWeight,
          ),
        );
      }

      if (includeWorkouts) {
        for (final link in backup.workoutExercises) {
          final workoutId = workoutIds[link.sourceWorkoutId];
          final exerciseId = exerciseIds[link.sourceExerciseId];
          if (workoutId == null || exerciseId == null) {
            throw StateError(
              'Workout-hareket eşleşmesi geçersiz: ${link.sourceWorkoutId}/${link.sourceExerciseId}',
            );
          }
          await into(workoutExercises).insert(
            WorkoutExercisesCompanion.insert(
              workoutId: workoutId,
              exerciseId: exerciseId,
              sortOrder: Value(link.sortOrder),
            ),
          );
        }
      }

      if (includeHistory) {
        final sessionIds = <int, int>{};
        for (final session in backup.sessions) {
          final workoutId = workoutIds[session.sourceWorkoutId];
          if (workoutId == null) {
            throw StateError(
              'Oturum için workout eşleşmesi bulunamadı: ${session.sourceWorkoutId}',
            );
          }
          sessionIds[session.sourceId] = await into(sessions).insert(
            SessionsCompanion.insert(
              profileId: profileId,
              workoutId: workoutId,
              startedAt: session.startedAt,
              completedAt: Value(session.completedAt),
              snapshotJson: Value(session.snapshotJson),
            ),
          );
        }

        for (final log in backup.setLogs) {
          final sessionId = sessionIds[log.sourceSessionId];
          final exerciseId = exerciseIds[log.sourceExerciseId];
          if (sessionId == null || exerciseId == null) {
            throw StateError(
              'Set kaydı eşleşmesi geçersiz: ${log.sourceSessionId}/${log.sourceExerciseId}',
            );
          }
          await into(setLogs).insert(
            SetLogsCompanion.insert(
              sessionId: sessionId,
              exerciseId: exerciseId,
              setIndex: log.setIndex,
              reps: Value(log.reps),
              performedWeight: Value(log.performedWeight),
              calculatedWeight: log.calculatedWeight,
              ruleSnapshotJson: Value(log.ruleSnapshotJson),
              completed: Value(log.completed),
            ),
          );
        }

        for (final note in backup.exerciseNotes) {
          final sessionId = sessionIds[note.sourceSessionId];
          final exerciseId = exerciseIds[note.sourceExerciseId];
          if (sessionId == null || exerciseId == null) {
            throw StateError(
              'Oturum hareket yorumu eşleşmesi geçersiz: '
              '${note.sourceSessionId}/${note.sourceExerciseId}',
            );
          }
          await into(sessionExerciseNotes).insert(
            SessionExerciseNotesCompanion.insert(
              sessionId: sessionId,
              exerciseId: exerciseId,
              comment: note.comment,
            ),
          );
        }

        for (final measurement in backup.measurements) {
          await into(bodyMeasurements).insert(
            BodyMeasurementsCompanion.insert(
              profileId: profileId,
              measuredAt: measurement.measuredAt,
              valuesJson: measurement.valuesJson,
            ),
          );
        }
      }
    });
  }

  Future<void> _clearProfileData(int profileId) async {
    final profileWorkouts = await (select(
      workouts,
    )..where((workout) => workout.profileId.equals(profileId))).get();
    final profileExercises = await (select(
      exercises,
    )..where((exercise) => exercise.profileId.equals(profileId))).get();
    final profileSessions = await (select(
      sessions,
    )..where((session) => session.profileId.equals(profileId))).get();
    final workoutIds = profileWorkouts.map((workout) => workout.id).toList();
    final exerciseIds = profileExercises
        .map((exercise) => exercise.id)
        .toList();
    final sessionIds = profileSessions.map((session) => session.id).toList();

    if (sessionIds.isNotEmpty) {
      await (delete(
        sessionExerciseNotes,
      )..where((note) => note.sessionId.isIn(sessionIds))).go();
      await (delete(
        setLogs,
      )..where((log) => log.sessionId.isIn(sessionIds))).go();
    }
    if (exerciseIds.isNotEmpty) {
      await (delete(
        setLogs,
      )..where((log) => log.exerciseId.isIn(exerciseIds))).go();
      await (delete(
        exerciseRules,
      )..where((rule) => rule.exerciseId.isIn(exerciseIds))).go();
    }
    if (workoutIds.isNotEmpty) {
      await (delete(
        workoutExercises,
      )..where((link) => link.workoutId.isIn(workoutIds))).go();
    }
    await (delete(
      bodyMeasurements,
    )..where((measurement) => measurement.profileId.equals(profileId))).go();
    await (delete(
      sessions,
    )..where((session) => session.profileId.equals(profileId))).go();
    await (delete(
      workouts,
    )..where((workout) => workout.profileId.equals(profileId))).go();
    await (delete(
      exercises,
    )..where((exercise) => exercise.profileId.equals(profileId))).go();
  }

  Future<int> createWorkout(int profileId, String name) => into(
    workouts,
  ).insert(WorkoutsCompanion.insert(profileId: profileId, name: name));

  Future<int> createExercise(int profileId, String name) => into(
    exercises,
  ).insert(ExercisesCompanion.insert(profileId: profileId, name: name));

  Future<void> addExerciseToWorkout(int workoutId, int exerciseId) async {
    final existing = await (select(
      workoutExercises,
    )..where((t) => t.workoutId.equals(workoutId))).get();
    if (existing.any((link) => link.exerciseId == exerciseId)) return;
    final count = await (select(
      workoutExercises,
    )..where((t) => t.workoutId.equals(workoutId))).get();
    await into(workoutExercises).insert(
      WorkoutExercisesCompanion.insert(
        workoutId: workoutId,
        exerciseId: exerciseId,
        sortOrder: Value(count.length),
      ),
    );
  }

  Future<void> updateSessionExerciseComment({
    required int sessionId,
    required int exerciseId,
    required String comment,
  }) async {
    final trimmedComment = comment.trim();
    if (trimmedComment.isEmpty) {
      await (delete(sessionExerciseNotes)..where(
            (note) =>
                note.sessionId.equals(sessionId) &
                note.exerciseId.equals(exerciseId),
          ))
          .go();
      return;
    }
    await into(sessionExerciseNotes).insertOnConflictUpdate(
      SessionExerciseNotesCompanion.insert(
        sessionId: sessionId,
        exerciseId: exerciseId,
        comment: trimmedComment,
      ),
    );
  }

  Stream<String?> watchSessionExerciseComment({
    required int sessionId,
    required int exerciseId,
  }) {
    final query = select(sessionExerciseNotes)
      ..where(
        (note) =>
            note.sessionId.equals(sessionId) &
            note.exerciseId.equals(exerciseId),
      );
    return query.watch().map((notes) => notes.firstOrNull?.comment);
  }

  Future<String?> sessionExerciseComment({
    required int sessionId,
    required int exerciseId,
  }) async {
    final notes =
        await (select(sessionExerciseNotes)..where(
              (note) =>
                  note.sessionId.equals(sessionId) &
                  note.exerciseId.equals(exerciseId),
            ))
            .get();
    return notes.firstOrNull?.comment;
  }

  Future<void> saveRule({
    required int exerciseId,
    required int setCount,
    required int minReps,
    required int maxReps,
    required double startingWeight,
    required double increaseWeight,
    required double decreaseWeight,
  }) async {
    final existing = await (select(
      exerciseRules,
    )..where((r) => r.exerciseId.equals(exerciseId))).get();
    if (existing.isEmpty) {
      await into(exerciseRules).insert(
        ExerciseRulesCompanion.insert(
          exerciseId: exerciseId,
          setCount: setCount,
          minReps: minReps,
          maxReps: maxReps,
          startingWeight: startingWeight,
          increaseWeight: increaseWeight,
          decreaseWeight: decreaseWeight,
        ),
      );
    } else {
      await (update(
        exerciseRules,
      )..where((r) => r.exerciseId.equals(exerciseId))).write(
        ExerciseRulesCompanion(
          setCount: Value(setCount),
          minReps: Value(minReps),
          maxReps: Value(maxReps),
          startingWeight: Value(startingWeight),
          increaseWeight: Value(increaseWeight),
          decreaseWeight: Value(decreaseWeight),
        ),
      );
    }
  }

  Future<int> createWorkoutSession({
    required int profileId,
    required int workoutId,
  }) async {
    final now = DateTime.now();
    final workoutWeek = await _nextWorkoutWeek(
      profileId: profileId,
      startedAt: now,
    );
    final links = await (select(
      workoutExercises,
    )..where((link) => link.workoutId.equals(workoutId))).get();
    final setLogs =
        <
          ({
            int exerciseId,
            int setIndex,
            double calculatedWeight,
            String ruleSnapshot,
          })
        >[];
    for (final link in links) {
      final rule = await ruleForExercise(link.exerciseId);
      final setCount = rule?.setCount ?? 3;
      final calculatedWeight = await calculatedWeightFor(link.exerciseId);
      final ruleSnapshot = jsonEncode({
        'setCount': setCount,
        'minReps': rule?.minReps,
        'maxReps': rule?.maxReps,
        'startingWeight': rule?.startingWeight,
        'increaseWeight': rule?.increaseWeight,
        'decreaseWeight': rule?.decreaseWeight,
      });
      for (var setIndex = 0; setIndex < setCount; setIndex++) {
        setLogs.add((
          exerciseId: link.exerciseId,
          setIndex: setIndex,
          calculatedWeight: calculatedWeight,
          ruleSnapshot: ruleSnapshot,
        ));
      }
    }

    return transaction(() async {
      final sessionId = await into(sessions).insert(
        SessionsCompanion.insert(
          profileId: profileId,
          workoutId: workoutId,
          startedAt: now,
          snapshotJson: Value(jsonEncode({'workoutWeek': workoutWeek})),
        ),
      );
      for (final log in setLogs) {
        await into(this.setLogs).insert(
          SetLogsCompanion.insert(
            sessionId: sessionId,
            exerciseId: log.exerciseId,
            setIndex: log.setIndex,
            calculatedWeight: log.calculatedWeight,
            ruleSnapshotJson: Value(log.ruleSnapshot),
          ),
        );
      }
      return sessionId;
    });
  }

  Future<int> _nextWorkoutWeek({
    required int profileId,
    required DateTime startedAt,
  }) async {
    final profile = await (select(
      profiles,
    )..where((item) => item.id.equals(profileId))).getSingleOrNull();
    if (profile == null) {
      throw StateError('Profil bulunamadı: $profileId');
    }

    final workoutRows = await (select(
      workouts,
    )..where((workout) => workout.profileId.equals(profileId))).get();
    if (workoutRows.isEmpty) {
      return _calendarWorkoutWeek(profile.createdAt, startedAt);
    }
    final workoutIds = workoutRows.map((workout) => workout.id).toSet();
    final profileSessions =
        await (select(sessions)
              ..where((session) => session.profileId.equals(profileId))
              ..orderBy([
                (session) => OrderingTerm.desc(session.startedAt),
                (session) => OrderingTerm.desc(session.id),
              ]))
            .get();
    if (profileSessions.isEmpty) {
      return _calendarWorkoutWeek(profile.createdAt, startedAt);
    }

    final currentWeek = _storedWorkoutWeek(
      profile.createdAt,
      profileSessions.first,
    );
    final completedWorkouts = profileSessions
        .where(
          (session) =>
              session.completedAt != null &&
              _storedWorkoutWeek(profile.createdAt, session) == currentWeek &&
              workoutIds.contains(session.workoutId),
        )
        .map((session) => session.workoutId)
        .toSet();
    return completedWorkouts.length == workoutIds.length
        ? currentWeek + 1
        : currentWeek;
  }

  int _storedWorkoutWeek(DateTime profileCreatedAt, Session session) {
    final snapshot = jsonDecode(session.snapshotJson) as Map<String, dynamic>;
    final storedWeek = snapshot['workoutWeek'];
    if (storedWeek is num && storedWeek > 0) return storedWeek.toInt();
    return _calendarWorkoutWeek(profileCreatedAt, session.startedAt);
  }

  Future<void> updateSessionSet({
    required int sessionId,
    required int exerciseId,
    required int setIndex,
    required int? reps,
    required double? performedWeight,
    required String repsText,
    required String weightText,
  }) async {
    final matchingLogs = await (select(
      setLogs,
    )..where((log) => log.sessionId.equals(sessionId))).get();
    final log = matchingLogs
        .where(
          (item) => item.exerciseId == exerciseId && item.setIndex == setIndex,
        )
        .firstOrNull;
    if (log == null) {
      throw StateError('Set kaydı bulunamadı: $exerciseId / $setIndex');
    }
    final ruleSnapshot =
        jsonDecode(log.ruleSnapshotJson) as Map<String, dynamic>;
    await (update(setLogs)..where((item) => item.id.equals(log.id))).write(
      SetLogsCompanion(
        reps: Value(reps),
        performedWeight: Value(performedWeight),
        completed: Value(reps != null && performedWeight != null),
        ruleSnapshotJson: Value(
          jsonEncode({
            ...ruleSnapshot,
            'inputReps': repsText,
            'inputWeight': weightText,
          }),
        ),
      ),
    );
  }

  Future<SetLog?> setLogForSession({
    required int sessionId,
    required int exerciseId,
    required int setIndex,
  }) async {
    final exerciseLogs = await (select(
      setLogs,
    )..where((log) => log.sessionId.equals(sessionId))).get();
    return exerciseLogs
        .where(
          (log) => log.exerciseId == exerciseId && log.setIndex == setIndex,
        )
        .firstOrNull;
  }

  Future<void> completeWorkoutSession(int sessionId) async {
    await (update(sessions)..where((session) => session.id.equals(sessionId)))
        .write(SessionsCompanion(completedAt: Value(DateTime.now())));
  }

  Future<Session?> latestUnfinishedSession(int profileId) async {
    final profileSessions =
        await (select(sessions)
              ..where((session) => session.profileId.equals(profileId))
              ..orderBy([(session) => OrderingTerm.desc(session.startedAt)]))
            .get();
    return profileSessions
        .where((session) => session.completedAt == null)
        .firstOrNull;
  }

  Future<Session?> unfinishedSessionForWorkout({
    required int profileId,
    required int workoutId,
  }) async {
    final unfinished =
        await (select(sessions)
              ..where(
                (session) =>
                    session.profileId.equals(profileId) &
                    session.workoutId.equals(workoutId) &
                    session.completedAt.isNull(),
              )
              ..orderBy([(session) => OrderingTerm.desc(session.startedAt)]))
            .get();
    return unfinished.firstOrNull;
  }

  Future<void> discardWorkoutSession(int sessionId) async {
    await transaction(() async {
      await (delete(
        setLogs,
      )..where((log) => log.sessionId.equals(sessionId))).go();
      await (delete(
        sessions,
      )..where((session) => session.id.equals(sessionId))).go();
    });
  }

  Future<void> clearWorkout(int workoutId) async {
    await (delete(
      workoutExercises,
    )..where((link) => link.workoutId.equals(workoutId))).go();
  }

  Future<ExerciseRule?> ruleForExercise(int exerciseId) async => (await (select(
    exerciseRules,
  )..where((r) => r.exerciseId.equals(exerciseId))).get()).firstOrNull;

  Future<double> calculatedWeightFor(int exerciseId) async {
    final rule = await ruleForExercise(exerciseId);
    if (rule == null) return 0;

    final lastWeights = await (customSelect(
      'SELECT sl.performed_weight, sl.reps '
      'FROM set_logs sl '
      'JOIN sessions se ON se.id = sl.session_id '
      'WHERE sl.exercise_id = ? AND sl.completed = 1 AND se.completed_at IS NOT NULL '
      'ORDER BY se.completed_at DESC, sl.id DESC',
      variables: [Variable.withInt(exerciseId)],
    ).get());

    if (lastWeights.isEmpty) return rule.startingWeight;

    final completed = <Map<String, dynamic>>[];
    // The query is ordered newest-first and the first completed set identifies
    // the most recent session. Keep only sets from that same session.
    final rows = await customSelect(
      'SELECT sl.performed_weight, sl.reps, sl.completed, se.id AS session_id '
      'FROM set_logs sl JOIN sessions se ON se.id = sl.session_id '
      'WHERE sl.exercise_id = ? AND sl.completed = 1 AND se.completed_at IS NOT NULL '
      'ORDER BY se.completed_at DESC, se.id DESC, sl.set_index ASC',
      variables: [Variable.withInt(exerciseId)],
    ).get();
    if (rows.isEmpty) return rule.startingWeight;
    final newestSessionId = rows.first.data['session_id'] as int;
    for (final row in rows) {
      if (row.data['session_id'] == newestSessionId) completed.add(row.data);
    }
    if (completed.isEmpty) return rule.startingWeight;

    final performedWeight = (completed.first['performed_weight'] as num?)
        ?.toDouble();
    final baseWeight = performedWeight ?? rule.startingWeight;
    final reps = completed
        .map((r) => (r['reps'] as num?)?.toDouble())
        .whereType<double>()
        .toList();
    if (reps.isEmpty) return baseWeight;
    final average = reps.reduce((a, b) => a + b) / reps.length;
    if (average < rule.minReps) {
      return (baseWeight - rule.decreaseWeight).clamp(0, double.infinity);
    }
    if (average >= rule.maxReps) {
      return baseWeight + rule.increaseWeight;
    }
    return baseWeight;
  }

  Future<List<SetLog>> setLogsForSession(int sessionId) =>
      (select(setLogs)..where((t) => t.sessionId.equals(sessionId))).get();
}

int _calendarWorkoutWeek(DateTime profileCreatedAt, DateTime date) {
  DateTime monday(DateTime value) {
    final local = DateTime(value.year, value.month, value.day);
    return local.subtract(Duration(days: local.weekday - DateTime.monday));
  }

  return (monday(date).difference(monday(profileCreatedAt)).inDays ~/ 7) + 1;
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/fitness_tracker.sqlite');
    return NativeDatabase.createInBackground(file);
  });
}
