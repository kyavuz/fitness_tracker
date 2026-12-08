import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

import 'progression.dart';
import 'units.dart';

part 'database.g.dart';

class Profiles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get weightUnit => text().withDefault(const Constant('kg'))();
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
  TextColumn get muscleMappingJson => text().nullable()();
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
  DateTimeColumn get lastUpdatedAt => dateTime().nullable()();
}

class ExerciseLastPerformance {
  final DateTime performedAt;
  final Map<int, int> repsBySet;

  const ExerciseLastPerformance({
    required this.performedAt,
    required this.repsBySet,
  });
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
  final String? muscleMappingJson;

  const BackupExercise({
    required this.sourceId,
    required this.name,
    this.muscleMappingJson,
  });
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
  final DateTime? lastUpdatedAt;

  const BackupSetLog({
    required this.sourceSessionId,
    required this.sourceExerciseId,
    required this.setIndex,
    required this.reps,
    required this.performedWeight,
    required this.calculatedWeight,
    required this.ruleSnapshotJson,
    required this.completed,
    this.lastUpdatedAt,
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
  int get schemaVersion => 6;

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
      if (from < 4) {
        await m.addColumn(setLogs, setLogs.lastUpdatedAt);
      }
      if (from < 5) {
        await m.addColumn(exercises, exercises.muscleMappingJson);
      }
      if (from < 6) {
        await m.addColumn(profiles, profiles.weightUnit);
      }
    },
  );

  Future<int> createProfile(String name) =>
      into(profiles).insert(ProfilesCompanion.insert(name: name));

  Future<WeightUnit> weightUnitForProfile(int profileId) async {
    final profile = await (select(
      profiles,
    )..where((item) => item.id.equals(profileId))).getSingleOrNull();
    return WeightUnit.parse(profile?.weightUnit);
  }

  Future<void> setProfileWeightUnit(int profileId, WeightUnit unit) async {
    await (update(profiles)..where((item) => item.id.equals(profileId))).write(
      ProfilesCompanion(weightUnit: Value(unit.name)),
    );
  }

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
          ExercisesCompanion.insert(
            profileId: profileId,
            name: exercise.name,
            muscleMappingJson: Value(exercise.muscleMappingJson),
          ),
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
              lastUpdatedAt: Value(log.lastUpdatedAt),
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

  Future<void> setExerciseMuscleMapping({
    required int exerciseId,
    required String? muscleMappingJson,
  }) async {
    await (update(exercises)
          ..where((exercise) => exercise.id.equals(exerciseId)))
        .write(ExercisesCompanion(muscleMappingJson: Value(muscleMappingJson)));
  }

  Future<void> addExerciseToWorkout(int workoutId, int exerciseId) async {
    final existing = await (select(
      workoutExercises,
    )..where((t) => t.workoutId.equals(workoutId))).get();
    if (existing.any((link) => link.exerciseId == exerciseId)) return;
    // Not the count: removing an exercise leaves a gap in the order.
    final next = existing.fold(0, (n, link) => max(n, link.sortOrder + 1));
    await into(workoutExercises).insert(
      WorkoutExercisesCompanion.insert(
        workoutId: workoutId,
        exerciseId: exerciseId,
        sortOrder: Value(next),
      ),
    );
  }

  /// The exercises of a workout, in the order the user arranged them.
  SimpleSelectStatement<$WorkoutExercisesTable, WorkoutExercise>
  orderedWorkoutExercises(int workoutId) => select(workoutExercises)
    ..where((link) => link.workoutId.equals(workoutId))
    ..orderBy([
      (link) => OrderingTerm.asc(link.sortOrder),
      (link) => OrderingTerm.asc(link.id),
    ]);

  Future<void> reorderWorkoutExercises(List<int> linkIds) =>
      transaction(() async {
        for (var i = 0; i < linkIds.length; i++) {
          await (update(workoutExercises)
                ..where((link) => link.id.equals(linkIds[i])))
              .write(WorkoutExercisesCompanion(sortOrder: Value(i)));
        }
      });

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
    await into(sessionExerciseNotes).insert(
      SessionExerciseNotesCompanion.insert(
        sessionId: sessionId,
        exerciseId: exerciseId,
        comment: trimmedComment,
      ),
      onConflict: DoUpdate(
        (_) => SessionExerciseNotesCompanion(comment: Value(trimmedComment)),
        target: [
          sessionExerciseNotes.sessionId,
          sessionExerciseNotes.exerciseId,
        ],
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
    final links = await orderedWorkoutExercises(workoutId).get();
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
        lastUpdatedAt: Value(DateTime.now()),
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

  Future<Map<int, ExerciseLastPerformance>> latestExercisePerformances({
    required int profileId,
    required Set<int> exerciseIds,
    required int excludedSessionId,
  }) async {
    if (exerciseIds.isEmpty) return const {};

    final exercisePlaceholders = List.filled(exerciseIds.length, '?').join(',');
    final rows = await customSelect(
      'WITH session_activity AS ('
      ' SELECT sl.exercise_id, s.id AS session_id, '
      ' MAX(COALESCE(sl.last_updated_at, s.completed_at, s.started_at)) '
      ' AS performed_at '
      ' FROM set_logs sl '
      ' JOIN sessions s ON s.id = sl.session_id '
      ' WHERE s.profile_id = ? '
      ' AND sl.exercise_id IN ($exercisePlaceholders) '
      ' AND sl.session_id != ? '
      ' AND sl.completed = 1 AND sl.reps IS NOT NULL '
      ' GROUP BY sl.exercise_id, s.id'
      '), ranked_sessions AS ('
      ' SELECT exercise_id, session_id, performed_at, '
      ' ROW_NUMBER() OVER (PARTITION BY exercise_id '
      ' ORDER BY performed_at DESC, session_id DESC) AS session_rank '
      ' FROM session_activity'
      ') '
      'SELECT sl.exercise_id, sl.set_index, sl.reps, '
      ' ranked_sessions.performed_at '
      'FROM ranked_sessions '
      'JOIN set_logs sl ON sl.session_id = ranked_sessions.session_id '
      ' AND sl.exercise_id = ranked_sessions.exercise_id '
      'WHERE ranked_sessions.session_rank = 1 '
      ' AND sl.completed = 1 AND sl.reps IS NOT NULL '
      'ORDER BY sl.exercise_id, sl.set_index',
      variables: [
        Variable.withInt(profileId),
        ...exerciseIds.map(Variable.withInt),
        Variable.withInt(excludedSessionId),
      ],
    ).get();

    final performances = <int, ExerciseLastPerformance>{};
    final repsByExercise = <int, Map<int, int>>{};
    final performedAtByExercise = <int, DateTime>{};
    for (final row in rows) {
      final exerciseId = row.read<int>('exercise_id');
      repsByExercise.putIfAbsent(exerciseId, () => {})[row.read<int>(
        'set_index',
      )] = row.read<int>(
        'reps',
      );
      performedAtByExercise.putIfAbsent(
        exerciseId,
        () => DateTime.fromMillisecondsSinceEpoch(
          row.read<int>('performed_at') * 1000,
        ),
      );
    }

    for (final exerciseId in repsByExercise.keys) {
      performances[exerciseId] = ExerciseLastPerformance(
        performedAt: performedAtByExercise[exerciseId]!,
        repsBySet: repsByExercise[exerciseId]!,
      );
    }
    return performances;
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

  Stream<ExerciseRule?> watchRuleForExercise(int exerciseId) =>
      (select(exerciseRules)..where((r) => r.exerciseId.equals(exerciseId)))
          .watch()
          .map((rules) => rules.firstOrNull);

  Future<double> calculatedWeightFor(int exerciseId) async {
    final rule = await ruleForExercise(exerciseId);
    if (rule == null) return 0;

    final rows = await customSelect(
      'SELECT sl.performed_weight, sl.reps '
      'FROM set_logs sl '
      'JOIN sessions se ON se.id = sl.session_id '
      'WHERE sl.exercise_id = ? AND se.completed_at IS NOT NULL '
      'AND se.id = ('
      ' SELECT se2.id FROM sessions se2 '
      ' JOIN set_logs sl2 ON sl2.session_id = se2.id '
      ' WHERE sl2.exercise_id = ? AND se2.completed_at IS NOT NULL '
      ' AND (sl2.reps IS NOT NULL OR sl2.performed_weight IS NOT NULL) '
      ' ORDER BY se2.completed_at DESC, se2.id DESC LIMIT 1'
      ') '
      'ORDER BY sl.set_index ASC',
      variables: [Variable.withInt(exerciseId), Variable.withInt(exerciseId)],
    ).get();
    if (rows.isEmpty) return rule.startingWeight;

    final performedWeight = rows
        .map((row) => (row.data['performed_weight'] as num?)?.toDouble())
        .whereType<double>()
        .firstOrNull;
    final baseWeight = performedWeight ?? rule.startingWeight;
    final reps = rows
        .map((row) => (row.data['reps'] as num?)?.toDouble())
        .toList();
    // Add and subtract in the profile's unit, so that pound users do not
    // collect fractions from the stored kilograms.
    final exercise = await (select(
      exercises,
    )..where((item) => item.id.equals(exerciseId))).getSingle();
    final unit = await weightUnitForProfile(exercise.profileId);
    return unit.toKg(
      calculateProgression(
        completedReps: reps,
        lastPerformedWeight: unit.fromKg(baseWeight),
        startingWeight: unit.fromKg(rule.startingWeight),
        minReps: rule.minReps,
        maxReps: rule.maxReps,
        increaseWeight: unit.fromKg(rule.increaseWeight),
        decreaseWeight: unit.fromKg(rule.decreaseWeight),
      ).nextWeight,
    );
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
