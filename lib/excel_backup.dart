import 'dart:convert';

import 'package:excel/excel.dart';

import 'database.dart';
import 'muscle_support.dart';
import 'units.dart';

String cellText(Data? cell) {
  final value = cell?.value;
  if (value is TextCellValue) return value.value.text ?? '';
  if (value is IntCellValue) return value.value.toString();
  if (value is DoubleCellValue) return value.value.toString();
  if (value is BoolCellValue) return value.value.toString();
  return '';
}

int? _cellInt(Data? cell) => int.tryParse(cellText(cell));
double? _cellDouble(Data? cell) => double.tryParse(cellText(cell));

DateTime weekMonday(DateTime date) {
  final local = DateTime(date.year, date.month, date.day);
  return local.subtract(Duration(days: local.weekday - DateTime.monday));
}

int weekNumber(DateTime profileCreatedAt, DateTime weekStart) {
  final firstWeek = weekMonday(profileCreatedAt);
  final difference = weekStart.difference(firstWeek).inDays;
  return (difference / 7).floor() + 1;
}

class ParsedProfileBackup {
  final String sourceName;
  final ProfileBackupData data;
  final List<String> warnings;

  const ParsedProfileBackup({
    required this.sourceName,
    required this.data,
    required this.warnings,
  });
}

String? cellValueAt(List<Data?> row, int index) =>
    index < row.length ? cellText(row[index]) : null;

int _requiredInt(List<Data?> row, int index, String field) {
  final value = index < row.length ? _cellInt(row[index]) : null;
  if (value == null) throw FormatException('$field alanı sayı olmalı.');
  return value;
}

double _requiredDouble(List<Data?> row, int index, String field) {
  final value = index < row.length ? _cellDouble(row[index]) : null;
  if (value == null) throw FormatException('$field alanı sayı olmalı.');
  return value;
}

DateTime _requiredDate(List<Data?> row, int index, String field) {
  final value = cellValueAt(row, index);
  final date = value == null ? null : DateTime.tryParse(value);
  if (date == null) throw FormatException('$field tarihi okunamadı.');
  return date;
}

bool _requiredBool(List<Data?> row, int index, String field) {
  final value = cellValueAt(row, index)?.toLowerCase();
  if (value == 'true' || value == '1' || value == 'evet') return true;
  if (value == 'false' || value == '0' || value == 'hayır') return false;
  throw FormatException('$field alanı true/false olmalı.');
}

String _validatedJsonObject(String value, String field) {
  if (jsonDecode(value) is! Map<String, dynamic>) {
    throw FormatException('$field bir JSON nesnesi olmalı.');
  }
  return value;
}

bool _sheetHasColumns(Excel excel, String name, List<String> columns) {
  final sheet = excel.tables[name];
  if (sheet == null || sheet.rows.isEmpty) return false;
  final headers = sheet.rows.first.map(cellText).toList();
  return columns.length <= headers.length &&
      columns.asMap().entries.every(
        (entry) => headers[entry.key] == entry.value,
      );
}

ParsedProfileBackup? parseFitnessBackup(Excel excel) {
  if (!_sheetHasColumns(excel, 'Profiles', ['profile_id', 'name']) ||
      !_sheetHasColumns(excel, 'Workouts', [
        'workout_id',
        'profile_id',
        'name',
        'sort_order',
      ]) ||
      !_sheetHasColumns(excel, 'Exercises', [
        'exercise_id',
        'profile_id',
        'name',
      ])) {
    return null;
  }

  final warnings = <String>[];
  final profiles = excel.tables['Profiles']!.rows;
  if (profiles.length < 2) {
    throw const FormatException('Yedekte profil satırı yok.');
  }
  if (profiles.length > 2 &&
      profiles
          .skip(2)
          .any((row) => row.any((cell) => cellText(cell).trim().isNotEmpty))) {
    throw const FormatException(
      'Birden fazla profil içeren yedek bu akışta desteklenmiyor.',
    );
  }
  final sourceProfileId = _requiredInt(profiles[1], 0, 'profile_id');
  final sourceName = cellValueAt(profiles[1], 1)?.trim() ?? '';
  if (sourceName.isEmpty) {
    throw const FormatException('Yedekte profil adı boş.');
  }
  if (!excel.tables.containsKey('Program')) {
    warnings.add(
      'Program sayfası yok; workout programı yalnızca workout ve hareket sayfalarından kurulacak.',
    );
  }
  DateTime? sourceProfileCreatedAt;
  final programRows = excel.tables['Program']?.rows;
  if (programRows != null) {
    if (!_sheetHasColumns(excel, 'Program', [
          'program_type',
          'profile_created_at',
          'week_progression',
        ]) ||
        programRows.length < 2) {
      throw const FormatException('Program sayfası desteklenmiyor.');
    }
    sourceProfileCreatedAt = _requiredDate(
      programRows[1],
      1,
      'profile_created_at',
    );
  }
  if (!excel.tables.containsKey('Settings')) {
    warnings.add(
      'Settings sayfası yok; bu dosya eski uygulama yedeği veya harici bir dosya olabilir.',
    );
  }

  final workouts = <BackupWorkout>[];
  final workoutRows = excel.tables['Workouts']!.rows;
  final workoutIds = <int>{};
  for (final row in workoutRows.skip(1)) {
    if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
    final id = _requiredInt(row, 0, 'workout_id');
    final name = cellValueAt(row, 2)?.trim() ?? '';
    if (name.isEmpty || !workoutIds.add(id)) {
      throw FormatException('Workout satırı geçersiz veya tekrarlı: $id');
    }
    if (_requiredInt(row, 1, 'Workouts.profile_id') != sourceProfileId) {
      throw FormatException('Workout yanlış profile bağlı: $id');
    }
    workouts.add(
      BackupWorkout(
        sourceId: id,
        name: name,
        sortOrder: _cellInt(row.length > 3 ? row[3] : null) ?? workouts.length,
      ),
    );
  }

  final exercises = <BackupExercise>[];
  final exerciseRows = excel.tables['Exercises']!.rows;
  final hasMuscleMappingColumn = _sheetHasColumns(excel, 'Exercises', [
    'exercise_id',
    'profile_id',
    'name',
    'muscle_mapping_json',
  ]);
  final exerciseIds = <int>{};
  for (final row in exerciseRows.skip(1)) {
    if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
    final id = _requiredInt(row, 0, 'exercise_id');
    final name = cellValueAt(row, 2)?.trim() ?? '';
    if (name.isEmpty || !exerciseIds.add(id)) {
      throw FormatException('Hareket satırı geçersiz veya tekrarlı: $id');
    }
    if (_requiredInt(row, 1, 'Exercises.profile_id') != sourceProfileId) {
      throw FormatException('Hareket yanlış profile bağlı: $id');
    }
    final muscleMappingJson = hasMuscleMappingColumn
        ? cellValueAt(row, 3)?.trim()
        : null;
    if (!ExerciseMuscleMapping.isValidJson(muscleMappingJson)) {
      throw FormatException('Kas eşlemesi geçersiz: $id');
    }
    exercises.add(
      BackupExercise(
        sourceId: id,
        name: name,
        muscleMappingJson: muscleMappingJson?.isEmpty == true
            ? null
            : muscleMappingJson,
      ),
    );
  }

  final rules = <BackupRule>[];
  final ruleRows = excel.tables['Rules']?.rows;
  if (ruleRows == null) {
    warnings.add('Rules sayfası bulunamadı; hareket kuralları aktarılmayacak.');
  } else {
    if (!_sheetHasColumns(excel, 'Rules', [
      'exercise_id',
      'set_count',
      'min_reps',
      'max_reps',
      'starting_weight',
      'increase_weight',
      'decrease_weight',
    ])) {
      throw const FormatException(
        'Rules sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    final ruleExerciseIds = <int>{};
    for (final row in ruleRows.skip(1)) {
      if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
      final exerciseId = _requiredInt(row, 0, 'Rules.exercise_id');
      if (!exerciseIds.contains(exerciseId) ||
          !ruleExerciseIds.add(exerciseId)) {
        throw FormatException(
          'Kural hareketi eksik veya tekrarlı: $exerciseId',
        );
      }
      rules.add(
        BackupRule(
          sourceExerciseId: exerciseId,
          setCount: _requiredInt(row, 1, 'set_count'),
          minReps: _requiredInt(row, 2, 'min_reps'),
          maxReps: _requiredInt(row, 3, 'max_reps'),
          startingWeight: _requiredDouble(row, 4, 'starting_weight'),
          increaseWeight: _requiredDouble(row, 5, 'increase_weight'),
          decreaseWeight: _requiredDouble(row, 6, 'decrease_weight'),
        ),
      );
    }
  }

  final workoutExercises = <BackupWorkoutExercise>[];
  final linksRows = excel.tables['WorkoutExercises']?.rows;
  if (linksRows == null) {
    warnings.add(
      'WorkoutExercises sayfası bulunamadı; hareket bağlantıları aktarılmayacak.',
    );
  } else {
    if (!_sheetHasColumns(excel, 'WorkoutExercises', [
      'workout_id',
      'exercise_id',
      'sort_order',
    ])) {
      throw const FormatException(
        'WorkoutExercises sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    final seenLinks = <String>{};
    for (final row in linksRows.skip(1)) {
      if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
      final workoutId = _requiredInt(row, 0, 'WorkoutExercises.workout_id');
      final exerciseId = _requiredInt(row, 1, 'WorkoutExercises.exercise_id');
      final key = '$workoutId:$exerciseId';
      if (!workoutIds.contains(workoutId) ||
          !exerciseIds.contains(exerciseId) ||
          !seenLinks.add(key)) {
        throw FormatException('Workout-hareket bağlantısı geçersiz: $key');
      }
      workoutExercises.add(
        BackupWorkoutExercise(
          sourceWorkoutId: workoutId,
          sourceExerciseId: exerciseId,
          sortOrder:
              _cellInt(row.length > 2 ? row[2] : null) ??
              workoutExercises.length,
        ),
      );
    }
  }

  final sessions = <BackupSession>[];
  final sessionIds = <int>{};
  final sessionsRows = excel.tables['Sessions']?.rows;
  final sessionsHeaders = sessionsRows?.isNotEmpty == true
      ? sessionsRows!.first.map(cellText).toList()
      : <String>[];
  if (sessionsRows == null ||
      !_sheetHasColumns(excel, 'Sessions', [
        'session_id',
        'workout_id',
        'started_at',
        'completed_at',
      ])) {
    warnings.add(
      'Sessions sayfası eksik veya uyumsuz; antrenman geçmişi aktarılamayacak.',
    );
  } else {
    for (final row in sessionsRows.skip(1)) {
      if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
      final id = _requiredInt(row, 0, 'session_id');
      final workoutId = _requiredInt(row, 1, 'Sessions.workout_id');
      if (!sessionIds.add(id) || !workoutIds.contains(workoutId)) {
        throw FormatException('Oturum satırı geçersiz veya tekrarlı: $id');
      }
      final startedAt = _requiredDate(row, 2, 'started_at');
      final completedText = cellValueAt(row, 3)?.trim() ?? '';
      final snapshotColumn = sessionsHeaders.indexOf('snapshot_json');
      final snapshotJson = _validatedJsonObject(
        snapshotColumn < 0 ? '{}' : cellValueAt(row, snapshotColumn) ?? '{}',
        'Sessions.snapshot_json',
      );
      final snapshot = jsonDecode(snapshotJson) as Map<String, dynamic>;
      if (!snapshot.containsKey('workoutWeek') &&
          sourceProfileCreatedAt != null) {
        snapshot['workoutWeek'] = weekNumber(sourceProfileCreatedAt, startedAt);
      }
      sessions.add(
        BackupSession(
          sourceId: id,
          sourceWorkoutId: workoutId,
          startedAt: startedAt,
          completedAt: completedText.isEmpty
              ? null
              : DateTime.tryParse(completedText),
          snapshotJson: jsonEncode(snapshot),
        ),
      );
      if (completedText.isNotEmpty && sessions.last.completedAt == null) {
        throw FormatException('completed_at tarihi okunamadı: $completedText');
      }
    }
  }

  final exerciseNotes = <BackupSessionExerciseNote>[];
  final exerciseNotesRows = excel.tables['Exercise Comments']?.rows;
  if (exerciseNotesRows == null) {
    warnings.add(
      'Exercise Comments sayfası yok; hareket yorumları aktarılmayacak.',
    );
  } else {
    if (!_sheetHasColumns(excel, 'Exercise Comments', [
      'session_id',
      'exercise_id',
      'comment',
    ])) {
      throw const FormatException(
        'Exercise Comments sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    final sessionById = {
      for (final session in sessions) session.sourceId: session,
    };
    final workoutExerciseKeys = {
      for (final link in workoutExercises)
        '${link.sourceWorkoutId}:${link.sourceExerciseId}',
    };
    final seenNotes = <String>{};
    for (final row in exerciseNotesRows.skip(1)) {
      if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
      final sessionId = _requiredInt(row, 0, 'Exercise Comments.session_id');
      final exerciseId = _requiredInt(row, 1, 'Exercise Comments.exercise_id');
      final comment = cellValueAt(row, 2)?.trim() ?? '';
      final session = sessionById[sessionId];
      final key = '$sessionId:$exerciseId';
      if (comment.isEmpty) continue;
      if (session == null ||
          !exerciseIds.contains(exerciseId) ||
          !workoutExerciseKeys.contains(
            '${session.sourceWorkoutId}:$exerciseId',
          ) ||
          !seenNotes.add(key)) {
        throw FormatException('Hareket yorumu eşleşmesi geçersiz: $key');
      }
      exerciseNotes.add(
        BackupSessionExerciseNote(
          sourceSessionId: sessionId,
          sourceExerciseId: exerciseId,
          comment: comment,
        ),
      );
    }
  }

  final settingsRows = excel.tables['Settings']?.rows;
  if (settingsRows != null) {
    if (!_sheetHasColumns(excel, 'Settings', ['key', 'value'])) {
      throw const FormatException(
        'Settings sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    for (final row in settingsRows.skip(1)) {
      if (cellValueAt(row, 0) != 'format_version') continue;
      final version = _cellInt(row.length > 1 ? row[1] : null);
      if (version == null || version < 1 || version > 5) {
        throw FormatException(
          'Yedek biçimi desteklenmiyor: ${cellValueAt(row, 1) ?? 'bilinmiyor'}',
        );
      }
    }
  }

  final setLogs = <BackupSetLog>[];
  final setRows = excel.tables['Set Details']?.rows;
  final setHeaders = setRows?.isNotEmpty == true
      ? setRows!.first.map(cellText).toList()
      : <String>[];
  if (setRows == null ||
      !_sheetHasColumns(excel, 'Set Details', [
        'session_id',
        'exercise_id',
        'set_index',
        'reps',
        'performed_weight',
        'calculated_weight',
      ]) ||
      !setHeaders.contains('completed')) {
    warnings.add(
      'Set Details sayfası eksik veya uyumsuz; set geçmişi aktarılamayacak.',
    );
  } else {
    final headers = setHeaders;
    int column(String name) {
      final index = headers.indexOf(name);
      if (index < 0) throw FormatException('Set Details alanı eksik: $name');
      return index;
    }

    final sessionColumn = column('session_id');
    final exerciseColumn = column('exercise_id');
    final indexColumn = column('set_index');
    final repsColumn = column('reps');
    final weightColumn = column('performed_weight');
    final calculatedWeightColumn = column('calculated_weight');
    final completedColumn = column('completed');
    final snapshotColumn = headers.indexOf('rule_snapshot_json');
    final lastUpdatedAtColumn = headers.indexOf('last_updated_at');
    final uniqueSetRows = <String>{};
    for (final row in setRows.skip(1)) {
      if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
      final sessionId = _requiredInt(
        row,
        sessionColumn,
        'Set Details.session_id',
      );
      final exerciseId = _requiredInt(
        row,
        exerciseColumn,
        'Set Details.exercise_id',
      );
      final setIndex = _requiredInt(row, indexColumn, 'set_index');
      final repsText = cellValueAt(row, repsColumn)?.trim() ?? '';
      final weightText = cellValueAt(row, weightColumn)?.trim() ?? '';
      final rowKey = '$sessionId:$exerciseId:$setIndex';
      if (!sessionIds.contains(sessionId) ||
          !exerciseIds.contains(exerciseId) ||
          !uniqueSetRows.add(rowKey)) {
        throw FormatException('Set kaydı eşleşmesi geçersiz: $rowKey');
      }
      if (repsText.isNotEmpty && int.tryParse(repsText) == null) {
        throw FormatException('Tekrar sayısı sayı olmalı: $repsText');
      }
      if (weightText.isNotEmpty && double.tryParse(weightText) == null) {
        throw FormatException('Ağırlık sayı olmalı: $weightText');
      }
      setLogs.add(
        BackupSetLog(
          sourceSessionId: sessionId,
          sourceExerciseId: exerciseId,
          setIndex: setIndex,
          reps: repsText.isEmpty ? null : int.tryParse(repsText),
          performedWeight: weightText.isEmpty
              ? null
              : double.tryParse(weightText),
          calculatedWeight: _requiredDouble(
            row,
            calculatedWeightColumn,
            'calculated_weight',
          ),
          ruleSnapshotJson: snapshotColumn < 0
              ? '{}'
              : _validatedJsonObject(
                  cellValueAt(row, snapshotColumn) ?? '{}',
                  'Set Details.rule_snapshot_json',
                ),
          completed: _requiredBool(row, completedColumn, 'completed'),
          lastUpdatedAt:
              lastUpdatedAtColumn < 0 ||
                  (cellValueAt(row, lastUpdatedAtColumn)?.trim().isEmpty ??
                      true)
              ? null
              : _requiredDate(
                  row,
                  lastUpdatedAtColumn,
                  'Set Details.last_updated_at',
                ),
        ),
      );
    }
  }

  final measurements = <BackupMeasurement>[];
  final measurementRows = excel.tables['Measurements']?.rows;
  if (measurementRows != null) {
    if (!_sheetHasColumns(excel, 'Measurements', [
      'measured_at',
      'values_json',
    ])) {
      throw const FormatException(
        'Measurements sayfasındaki sütun sırası desteklenmiyor.',
      );
    }
    for (final row in measurementRows.skip(1)) {
      if (row.every((cell) => cellText(cell).trim().isEmpty)) continue;
      measurements.add(
        BackupMeasurement(
          measuredAt: _requiredDate(row, 0, 'measured_at'),
          valuesJson: _validatedJsonObject(
            cellValueAt(row, 1) ?? '{}',
            'Measurements.values_json',
          ),
        ),
      );
    }
  } else {
    warnings.add('Measurements sayfası yok; ölçüm kayıtları aktarılamayacak.');
  }

  return ParsedProfileBackup(
    sourceName: sourceName,
    data: ProfileBackupData(
      workouts: workouts,
      exercises: exercises,
      rules: rules,
      workoutExercises: workoutExercises,
      sessions: sessions,
      setLogs: setLogs,
      exerciseNotes: exerciseNotes,
      measurements: measurements,
    ),
    warnings: warnings,
  );
}

// ---------------------------------------------------------------------------
// Weekly layout: one "hafta N" tab per workout week, followed by a "veri" tab
// holding everything the weekly tabs cannot show. On import the weekly tabs win;
// "veri" only fills the gaps.
// ---------------------------------------------------------------------------

const weeklyFormatVersion = 6;
const _dataSheetName = 'veri';
const _minSetColumns = 3;

const _exerciseHeader = 'egzersiz';
const _calculatedHeader = 'hesaplanan ağırlık';
const _performedHeader = 'yapılan ağırlık';
const _specHeader = 'set x tekrar';
const _commentHeader = 'comments';
const _previousWeekTitle = 'geçen hafta';

/// Kilogram sheets keep the plain headers; pound sheets say so.
String _weightHeader(String header, WeightUnit unit) =>
    unit == WeightUnit.kg ? header : '$header (${unit.label})';

final _weekSheetPattern = RegExp(
  r'^\s*hafta\s+(\d+)\s*$',
  caseSensitive: false,
);
final _setHeaderPattern = RegExp(r'^set\s*(\d+)$');
final _specPattern = RegExp(r'^(\d+)\s*[x×*]\s*(\d+)(?:\s*[-–]\s*(\d+))?$');

typedef _Spec = ({int sets, int min, int max});

String _specText(_Spec spec) => '${spec.sets}x${spec.min}-${spec.max}';

String _nameKey(String name) => name.trim().toLowerCase();

CellValue? _numberCell(num? value) {
  if (value == null) return null;
  return value == value.roundToDouble()
      ? IntCellValue(value.toInt())
      : DoubleCellValue(value.toDouble());
}

CellValue? _textCell(String value) =>
    value.isEmpty ? null : TextCellValue(value);

Map<String, dynamic> _jsonMap(String value) =>
    jsonDecode(value) as Map<String, dynamic>;

_Spec? _snapshotSpec(SetLog? log) {
  if (log == null) return null;
  final snapshot = _jsonMap(log.ruleSnapshotJson);
  final sets = snapshot['setCount'];
  final min = snapshot['minReps'];
  final max = snapshot['maxReps'];
  if (sets is! num || min is! num || max is! num) return null;
  return (sets: sets.toInt(), min: min.toInt(), max: max.toInt());
}

class _ExportRow {
  final String name;
  final _Spec? spec;
  final List<SetLog> logs;
  final String comment;
  final Map<int, int> previousReps;

  const _ExportRow({
    required this.name,
    required this.spec,
    required this.logs,
    required this.comment,
    required this.previousReps,
  });
}

class _ExportBlock {
  final Workout workout;
  final Session? session;
  final List<_ExportRow> rows;

  const _ExportBlock(this.workout, this.session, this.rows);
}

Future<Excel> buildWeeklyWorkbook(AppDatabase db, Profile profile) async {
  final workouts = await (db.select(
    db.workouts,
  )..where((item) => item.profileId.equals(profile.id))).get();
  workouts.sort((a, b) {
    final order = a.sortOrder.compareTo(b.sortOrder);
    return order != 0 ? order : a.id.compareTo(b.id);
  });
  final exercises = await (db.select(
    db.exercises,
  )..where((item) => item.profileId.equals(profile.id))).get();
  final exerciseById = {for (final item in exercises) item.id: item};
  final rules = <int, ExerciseRule>{};
  for (final exercise in exercises) {
    final rule = await db.ruleForExercise(exercise.id);
    if (rule != null) rules[exercise.id] = rule;
  }
  final links = await (db.select(
    db.workoutExercises,
  )..where((item) => item.workoutId.isIn(workouts.map((w) => w.id)))).get();
  links.sort((a, b) {
    final order = a.sortOrder.compareTo(b.sortOrder);
    return order != 0 ? order : a.id.compareTo(b.id);
  });
  final sessions = await (db.select(
    db.sessions,
  )..where((item) => item.profileId.equals(profile.id))).get();
  sessions.sort((a, b) {
    final order = a.startedAt.compareTo(b.startedAt);
    return order != 0 ? order : a.id.compareTo(b.id);
  });
  final sessionIds = sessions.map((session) => session.id).toList();
  final logs = await (db.select(
    db.setLogs,
  )..where((item) => item.sessionId.isIn(sessionIds))).get();
  logs.sort((a, b) => a.setIndex.compareTo(b.setIndex));
  final notes = await (db.select(
    db.sessionExerciseNotes,
  )..where((item) => item.sessionId.isIn(sessionIds))).get();
  final measurements = await (db.select(
    db.bodyMeasurements,
  )..where((item) => item.profileId.equals(profile.id))).get();

  final logsByKey = <(int, int), List<SetLog>>{};
  for (final log in logs) {
    logsByKey.putIfAbsent((log.sessionId, log.exerciseId), () => []).add(log);
  }
  final commentByKey = {
    for (final note in notes) (note.sessionId, note.exerciseId): note.comment,
  };

  int weekOf(Session session) {
    final stored = _jsonMap(session.snapshotJson)['workoutWeek'];
    if (stored is num && stored > 0) return stored.toInt();
    final week = weekNumber(profile.createdAt, session.startedAt);
    return week < 1 ? 1 : week;
  }

  final weeks = sessions.map(weekOf).toSet().toList()..sort();
  if (weeks.isEmpty) weeks.add(1);

  // Exercises of a block: what the session recorded, or the current program
  // for a workout that was not done that week.
  List<int> blockExerciseIds(Workout workout, Session? session) {
    final linked = [
      for (final link in links)
        if (link.workoutId == workout.id) link.exerciseId,
    ];
    if (session == null) return linked;
    final recorded = <int>{
      for (final key in logsByKey.keys)
        if (key.$1 == session.id) key.$2,
      for (final key in commentByKey.keys)
        if (key.$1 == session.id) key.$2,
    };
    if (recorded.isEmpty) return linked;
    final extras = recorded.difference(linked.toSet()).toList()..sort();
    return [...linked.where(recorded.contains), ...extras];
  }

  final unit = WeightUnit.parse(profile.weightUnit);
  final excel = Excel.createExcel();
  final defaultSheet = excel.getDefaultSheet()!;
  excel.rename(defaultSheet, 'hafta ${weeks.first}');
  final sessionBlocks = <int, ({int week, int block})>{};

  for (var weekIndex = 0; weekIndex < weeks.length; weekIndex++) {
    final week = weeks[weekIndex];
    final previousWeek = weekIndex == 0 ? null : weeks[weekIndex - 1];
    final blocks = <_ExportBlock>[];
    final titleCounts = <String, int>{};
    for (final workout in workouts) {
      final done = sessions
          .where((s) => s.workoutId == workout.id && weekOf(s) == week)
          .toList();
      final previous = sessions
          .where((s) => s.workoutId == workout.id && weekOf(s) == previousWeek)
          .lastOrNull;
      for (final session in done.isEmpty ? <Session?>[null] : done) {
        final titleKey = _nameKey(workout.name);
        final ordinal = titleCounts[titleKey] ?? 0;
        titleCounts[titleKey] = ordinal + 1;
        if (session != null) {
          sessionBlocks[session.id] = (week: week, block: ordinal);
        }
        blocks.add(
          _ExportBlock(workout, session, [
            for (final id in blockExerciseIds(workout, session))
              if (exerciseById[id] case final exercise?)
                () {
                  final rowLogs = session == null
                      ? const <SetLog>[]
                      : logsByKey[(session.id, id)] ?? const <SetLog>[];
                  final rule = rules[id];
                  return _ExportRow(
                    name: exercise.name,
                    spec:
                        _snapshotSpec(rowLogs.firstOrNull) ??
                        (rule == null
                            ? null
                            : (
                                sets: rule.setCount,
                                min: rule.minReps,
                                max: rule.maxReps,
                              )),
                    logs: rowLogs,
                    comment: session == null
                        ? ''
                        : commentByKey[(session.id, id)] ?? '',
                    previousReps: {
                      if (previous != null)
                        for (final log
                            in logsByKey[(previous.id, id)] ?? const <SetLog>[])
                          if (log.reps != null) log.setIndex: log.reps!,
                    },
                  );
                }(),
          ]),
        );
      }
    }
    _writeWeekSheet(excel['hafta $week'], blocks, unit);
  }

  final data = excel[_dataSheetName];
  data.appendRow([TextCellValue('tip'), TextCellValue('json')]);
  void record(String type, Map<String, Object?> value) {
    data.appendRow([TextCellValue(type), TextCellValue(jsonEncode(value))]);
  }

  record('meta', {
    'format_version': weeklyFormatVersion,
    'profile_name': profile.name,
    'weight_unit': unit.name,
    'profile_created_at': profile.createdAt.toIso8601String(),
    'exported_at': DateTime.now().toIso8601String(),
  });
  for (final workout in workouts) {
    record('workout', {
      'id': workout.id,
      'name': workout.name,
      'sort_order': workout.sortOrder,
    });
  }
  for (final exercise in exercises) {
    final rule = rules[exercise.id];
    record('exercise', {
      'id': exercise.id,
      'name': exercise.name,
      'muscle_mapping_json': exercise.muscleMappingJson,
      'rule': rule == null
          ? null
          : {
              'set_count': rule.setCount,
              'min_reps': rule.minReps,
              'max_reps': rule.maxReps,
              'starting_weight': rule.startingWeight,
              'increase_weight': rule.increaseWeight,
              'decrease_weight': rule.decreaseWeight,
            },
    });
  }
  for (final link in links) {
    record('link', {
      'workout_id': link.workoutId,
      'exercise_id': link.exerciseId,
      'sort_order': link.sortOrder,
    });
  }
  for (final session in sessions) {
    final position = sessionBlocks[session.id];
    if (position == null) continue;
    record('session', {
      'id': session.id,
      'workout_id': session.workoutId,
      'week': position.week,
      'block': position.block,
      'started_at': session.startedAt.toIso8601String(),
      'completed_at': session.completedAt?.toIso8601String(),
      'snapshot_json': session.snapshotJson,
    });
  }
  for (final log in logs) {
    record('set', {
      'session_id': log.sessionId,
      'exercise_id': log.exerciseId,
      'set_index': log.setIndex,
      'reps': log.reps,
      'performed_weight': log.performedWeight,
      'calculated_weight': log.calculatedWeight,
      'rule_snapshot_json': log.ruleSnapshotJson,
      'completed': log.completed,
      'last_updated_at': log.lastUpdatedAt?.toIso8601String(),
    });
  }
  for (final measurement in measurements) {
    record('measurement', {
      'measured_at': measurement.measuredAt.toIso8601String(),
      'values_json': measurement.valuesJson,
    });
  }
  return excel;
}

void _writeWeekSheet(Sheet sheet, List<_ExportBlock> blocks, WeightUnit unit) {
  var setColumns = _minSetColumns;
  for (final block in blocks) {
    for (final row in block.rows) {
      final needed = [
        row.spec?.sets ?? 0,
        if (row.logs.isNotEmpty) row.logs.last.setIndex + 1,
      ];
      for (final count in needed) {
        if (count > setColumns) setColumns = count;
      }
    }
  }
  const firstSetColumn = 4;
  final commentColumn = firstSetColumn + setColumns + 1;
  final previousColumn = commentColumn + 2;

  var rowIndex = 0;
  void write(int column, CellValue? value) {
    if (value == null) return;
    sheet
            .cell(
              CellIndex.indexByColumnRow(
                columnIndex: column,
                rowIndex: rowIndex,
              ),
            )
            .value =
        value;
  }

  void writeTitle(int from, int to, String title) {
    final start = CellIndex.indexByColumnRow(
      columnIndex: from,
      rowIndex: rowIndex,
    );
    sheet.merge(
      start,
      CellIndex.indexByColumnRow(columnIndex: to, rowIndex: rowIndex),
      customValue: TextCellValue(title),
    );
    sheet.cell(start).cellStyle = CellStyle(
      horizontalAlign: HorizontalAlign.Center,
    );
  }

  for (final block in blocks) {
    writeTitle(0, firstSetColumn + setColumns - 1, block.workout.name);
    writeTitle(
      previousColumn,
      previousColumn + setColumns - 1,
      _previousWeekTitle,
    );
    rowIndex++;

    write(0, TextCellValue(_exerciseHeader));
    write(1, TextCellValue(_weightHeader(_calculatedHeader, unit)));
    write(2, TextCellValue(_weightHeader(_performedHeader, unit)));
    write(3, TextCellValue(_specHeader));
    write(commentColumn, TextCellValue(_commentHeader));
    for (var set = 0; set < setColumns; set++) {
      write(firstSetColumn + set, TextCellValue('set ${set + 1}'));
      write(previousColumn + set, TextCellValue('set ${set + 1}'));
    }
    rowIndex++;

    for (final row in block.rows) {
      write(0, TextCellValue(row.name));
      final calculated = row.logs.firstOrNull?.calculatedWeight;
      final performed = row.logs
          .map((log) => log.performedWeight)
          .nonNulls
          .firstOrNull;
      write(
        1,
        _numberCell(calculated == null ? null : unit.fromKg(calculated)),
      );
      write(2, _numberCell(performed == null ? null : unit.fromKg(performed)));
      write(3, _textCell(row.spec == null ? '' : _specText(row.spec!)));
      for (final log in row.logs) {
        write(firstSetColumn + log.setIndex, _numberCell(log.reps));
      }
      write(commentColumn, _textCell(row.comment));
      for (final entry in row.previousReps.entries) {
        if (entry.key < setColumns) {
          write(previousColumn + entry.key, _numberCell(entry.value));
        }
      }
      rowIndex++;
    }
    rowIndex++;
  }
}

class _TabRow {
  final String name;
  final _Spec? spec;
  final double? calculated;
  final double? performed;
  final Map<int, int> reps;
  final String comment;

  const _TabRow({
    required this.name,
    required this.spec,
    required this.calculated,
    required this.performed,
    required this.reps,
    required this.comment,
  });

  bool get hasValues =>
      calculated != null ||
      performed != null ||
      reps.isNotEmpty ||
      comment.isNotEmpty;
}

class _TabBlock {
  final int week;
  final String workout;

  /// Position among the blocks with the same title in the same tab.
  final int ordinal;
  final List<_TabRow> rows = [];

  /// Unit written in the weight headers, if any.
  final WeightUnit? unit;

  _TabBlock(this.week, this.workout, this.ordinal, this.unit);

  bool get hasValues => rows.any((row) => row.hasValues);
}

List<_TabBlock> _readWeekSheet(String sheetName, int week, Sheet sheet) {
  final rows = sheet.rows;
  String text(int row, int column) =>
      column < rows[row].length ? cellText(rows[row][column]).trim() : '';
  String cellName(int row, int column) =>
      '"$sheetName" sayfası, ${CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row).cellId} hücresi';

  String value(int row, int column) {
    if (column >= rows[row].length) return '';
    final raw = rows[row][column]?.value;
    if (raw != null &&
        raw is! TextCellValue &&
        raw is! IntCellValue &&
        raw is! DoubleCellValue) {
      throw FormatException(
        '${cellName(row, column)}: formül veya tarih yerine düz değer olmalı.',
      );
    }
    return text(row, column);
  }

  double? number(int row, int column) {
    final raw = value(row, column);
    if (raw.isEmpty) return null;
    final parsed = double.tryParse(raw.replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed < 0) {
      throw FormatException('${cellName(row, column)}: "$raw" sayı olmalı.');
    }
    return parsed;
  }

  final headerRows = [
    for (var row = 1; row < rows.length; row++)
      if (text(row, 0).toLowerCase() == _exerciseHeader) row,
  ];
  final blocks = <_TabBlock>[];
  final titleCounts = <String, int>{};
  for (var index = 0; index < headerRows.length; index++) {
    final header = headerRows[index];
    final title = text(header - 1, 0);
    if (title.isEmpty) {
      throw FormatException('${cellName(header - 1, 0)}: workout adı boş.');
    }
    final headers = [
      for (var column = 0; column < rows[header].length; column++)
        text(header, column).toLowerCase(),
    ];
    int column(String name) {
      final found = headers.indexOf(name);
      if (found < 0) {
        throw FormatException(
          '"$sheetName" sayfası, ${header + 1}. satır: "$name" sütunu yok.',
        );
      }
      return found;
    }

    final unit =
        headers.contains(_weightHeader(_performedHeader, WeightUnit.lb))
        ? WeightUnit.lb
        : null;
    final calculatedColumn = column(
      _weightHeader(_calculatedHeader, unit ?? WeightUnit.kg),
    );
    final performedColumn = column(
      _weightHeader(_performedHeader, unit ?? WeightUnit.kg),
    );
    final specColumn = column(_specHeader);
    final commentColumn = column(_commentHeader);
    // "set N" headers right of the comments belong to last week; ignore them.
    final setColumns = <int, int>{
      for (var c = 0; c < commentColumn; c++)
        if (_setHeaderPattern.firstMatch(headers[c]) case final match?)
          int.parse(match.group(1)!) - 1: c,
    };

    final ordinal = titleCounts[_nameKey(title)] ?? 0;
    titleCounts[_nameKey(title)] = ordinal + 1;
    final block = _TabBlock(week, title, ordinal, unit);
    // The row above the next header is the next block's title.
    final end = index + 1 < headerRows.length
        ? headerRows[index + 1] - 1
        : rows.length;
    for (var row = header + 1; row < end; row++) {
      final name = text(row, 0);
      if (name.isEmpty) {
        final orphan = [
          calculatedColumn,
          performedColumn,
          specColumn,
          commentColumn,
          ...setColumns.values,
        ].any((c) => text(row, c).isNotEmpty);
        if (orphan) {
          throw FormatException('${cellName(row, 0)}: hareket adı boş.');
        }
        continue;
      }

      _Spec? spec;
      final specText = value(row, specColumn);
      if (specText.isNotEmpty) {
        final match = _specPattern.firstMatch(specText);
        if (match == null) {
          throw FormatException(
            '${cellName(row, specColumn)}: "$specText" "3x8-12" biçiminde olmalı.',
          );
        }
        final min = int.parse(match.group(2)!);
        spec = (
          sets: int.parse(match.group(1)!),
          min: min,
          max: match.group(3) == null ? min : int.parse(match.group(3)!),
        );
      }

      final reps = <int, int>{};
      for (final entry in setColumns.entries) {
        final parsed = number(row, entry.value);
        if (parsed == null) continue;
        if (parsed != parsed.roundToDouble()) {
          throw FormatException(
            '${cellName(row, entry.value)}: tekrar tam sayı olmalı.',
          );
        }
        reps[entry.key] = parsed.toInt();
      }

      block.rows.add(
        _TabRow(
          name: name,
          spec: spec,
          calculated: number(row, calculatedColumn),
          performed: number(row, performedColumn),
          reps: reps,
          comment: value(row, commentColumn),
        ),
      );
    }
    blocks.add(block);
  }
  return blocks;
}

Map<String, List<Map<String, dynamic>>> _readDataSheet(Sheet sheet) {
  final records = <String, List<Map<String, dynamic>>>{};
  for (final row in sheet.rows.skip(1)) {
    final type = cellValueAt(row, 0)?.trim() ?? '';
    if (type.isEmpty) continue;
    records
        .putIfAbsent(type, () => [])
        .add(_jsonMap(cellValueAt(row, 1) ?? '{}'));
  }
  return records;
}

/// Returns null when the workbook does not use the weekly layout.
ParsedProfileBackup? parseWeeklyWorkbook(
  Excel excel, {
  DateTime? now,
  WeightUnit defaultUnit = WeightUnit.kg,
}) {
  final weekSheets = <int, String>{};
  for (final name in excel.tables.keys) {
    final match = _weekSheetPattern.firstMatch(name);
    if (match == null) continue;
    final week = int.parse(match.group(1)!);
    if (weekSheets.containsKey(week)) {
      throw FormatException('Aynı hafta iki sayfada var: $week');
    }
    weekSheets[week] = name;
  }
  if (weekSheets.isEmpty) return null;

  final tabs = <int, List<_TabBlock>>{
    for (final week in weekSheets.keys.toList()..sort())
      week: _readWeekSheet(
        weekSheets[week]!,
        week,
        excel.tables[weekSheets[week]!]!,
      ),
  };
  final dataSheet = excel.tables[_dataSheetName];
  if (dataSheet == null && tabs.values.every((blocks) => blocks.isEmpty)) {
    return null;
  }

  try {
    return _assembleBackup(
      tabs,
      dataSheet == null ? null : _readDataSheet(dataSheet),
      now ?? DateTime.now(),
      defaultUnit,
    );
  } on TypeError {
    throw const FormatException(
      '"veri" sayfası bozuk veya eksik alan içeriyor.',
    );
  }
}

class _Builder {
  final WeightUnit unit;
  _Builder(this.unit);

  final workouts = <BackupWorkout>[];
  final exercises = <BackupExercise>[];
  final rules = <int, BackupRule>{};
  final links = <BackupWorkoutExercise>[];
  var _lastWorkoutId = 0;
  var _lastExerciseId = 0;

  int addWorkout(String name, {int? id, int? sortOrder}) {
    final sourceId = id ?? _lastWorkoutId + 1;
    if (sourceId > _lastWorkoutId) _lastWorkoutId = sourceId;
    workouts.add(
      BackupWorkout(
        sourceId: sourceId,
        name: name,
        sortOrder: sortOrder ?? workouts.length,
      ),
    );
    return sourceId;
  }

  int addExercise(String name, {int? id, String? muscleMappingJson}) {
    final sourceId = id ?? _lastExerciseId + 1;
    if (sourceId > _lastExerciseId) _lastExerciseId = sourceId;
    exercises.add(
      BackupExercise(
        sourceId: sourceId,
        name: name,
        muscleMappingJson: muscleMappingJson,
      ),
    );
    return sourceId;
  }

  void addDefaultRule(int exerciseId, _Spec? spec, double startingWeight) {
    if (spec == null) return;
    rules[exerciseId] = BackupRule(
      sourceExerciseId: exerciseId,
      setCount: spec.sets,
      minReps: spec.min,
      maxReps: spec.max,
      startingWeight: startingWeight,
      increaseWeight: unit.toKg(unit.defaultStep),
      decreaseWeight: unit.toKg(unit.defaultStep),
    );
  }

  void link(int workoutId, int exerciseId) {
    final inWorkout = links.where((l) => l.sourceWorkoutId == workoutId);
    if (inWorkout.any((l) => l.sourceExerciseId == exerciseId)) return;
    links.add(
      BackupWorkoutExercise(
        sourceWorkoutId: workoutId,
        sourceExerciseId: exerciseId,
        sortOrder: inWorkout.length,
      ),
    );
  }
}

ParsedProfileBackup _assembleBackup(
  Map<int, List<_TabBlock>> tabs,
  Map<String, List<Map<String, dynamic>>>? data,
  DateTime now,
  WeightUnit defaultUnit,
) {
  List<Map<String, dynamic>> records(String type) => data?[type] ?? const [];

  final meta = records('meta').firstOrNull;
  final version = meta?['format_version'];
  if (version is num && version > weeklyFormatVersion) {
    throw FormatException('Yedek biçimi desteklenmiyor: $version');
  }

  // Headers win; otherwise the exporting profile's unit, and for a file
  // written by hand the unit of the profile it is imported into.
  final unit =
      tabs.values
          .expand((blocks) => blocks)
          .map((b) => b.unit)
          .nonNulls
          .firstOrNull ??
      (data == null
          ? defaultUnit
          : WeightUnit.parse(meta?['weight_unit'] as String?));
  double? kilograms(double? value) => value == null ? null : unit.toKg(value);
  double? shown(double? weightKg) =>
      weightKg == null ? null : unit.fromKg(weightKg);

  final builder = _Builder(unit);
  for (final item in records('workout')) {
    builder.addWorkout(
      item['name'] as String,
      id: item['id'] as int,
      sortOrder: item['sort_order'] as int,
    );
  }
  for (final item in records('exercise')) {
    final mapping = item['muscle_mapping_json'] as String?;
    if (!ExerciseMuscleMapping.isValidJson(mapping)) {
      throw FormatException('Kas eşlemesi geçersiz: ${item['name']}');
    }
    final id = builder.addExercise(
      item['name'] as String,
      id: item['id'] as int,
      muscleMappingJson: mapping,
    );
    final rule = item['rule'] as Map<String, dynamic>?;
    if (rule != null) {
      builder.rules[id] = BackupRule(
        sourceExerciseId: id,
        setCount: rule['set_count'] as int,
        minReps: rule['min_reps'] as int,
        maxReps: rule['max_reps'] as int,
        startingWeight: (rule['starting_weight'] as num).toDouble(),
        increaseWeight: (rule['increase_weight'] as num).toDouble(),
        decreaseWeight: (rule['decrease_weight'] as num).toDouble(),
      );
    }
  }
  final exerciseIds = {for (final e in builder.exercises) e.sourceId};
  final workoutIds = {for (final w in builder.workouts) w.sourceId};
  for (final item in records('link')) {
    final workoutId = item['workout_id'] as int;
    final exerciseId = item['exercise_id'] as int;
    if (!workoutIds.contains(workoutId) || !exerciseIds.contains(exerciseId)) {
      throw FormatException(
        'Workout-hareket bağlantısı geçersiz: $workoutId/$exerciseId',
      );
    }
    builder.links.add(
      BackupWorkoutExercise(
        sourceWorkoutId: workoutId,
        sourceExerciseId: exerciseId,
        sortOrder: item['sort_order'] as int,
      ),
    );
  }

  final dataSessions = {
    for (final item in records('session'))
      (
        item['week'],
        item['block'],
        _nameKey(
          builder.workouts
              .firstWhere(
                (w) => w.sourceId == item['workout_id'],
                orElse: () => throw const FormatException(
                  'Oturumun workout kaydı bulunamadı.',
                ),
              )
              .name,
        ),
      ): item,
  };
  final dataSets = <(int, int), Map<int, Map<String, dynamic>>>{};
  for (final item in records('set')) {
    dataSets.putIfAbsent((
      item['session_id'] as int,
      item['exercise_id'] as int,
    ), () => {})[item['set_index'] as int] = item;
  }

  // Exercise identity. Newest tabs are resolved first so that the current
  // program, order and rules come from the latest week.
  final splitNames = <String>{};
  for (final blocks in tabs.values) {
    final specs = <String, _Spec>{};
    for (final row in blocks.expand((block) => block.rows)) {
      final spec = row.spec;
      if (spec == null) continue;
      final name = _nameKey(row.name);
      if (specs.putIfAbsent(name, () => spec) != spec) splitNames.add(name);
    }
  }
  final startingWeights = <String, double>{};
  for (final blocks in tabs.values) {
    for (final row in blocks.expand((block) => block.rows)) {
      final weight = kilograms(row.calculated ?? row.performed);
      if (weight == null) continue;
      startingWeights.putIfAbsent(
        '${_nameKey(row.name)}|${row.spec}',
        () => weight,
      );
    }
  }

  final workoutByTitle = <String, int>{};
  for (final workout in builder.workouts) {
    workoutByTitle.putIfAbsent(_nameKey(workout.name), () => workout.sourceId);
  }
  final bySpec = <String, int>{};
  final byWorkout = <String, int>{};
  final exerciseOfRow = <_TabRow, int>{};
  final latestWeek = tabs.keys.last;

  for (final week in tabs.keys.toList().reversed) {
    for (final block in tabs[week]!) {
      final session =
          dataSessions[(week, block.ordinal, _nameKey(block.workout))];
      final workoutId =
          session?['workout_id'] as int? ??
          workoutByTitle.putIfAbsent(
            _nameKey(block.workout),
            () => builder.addWorkout(block.workout),
          );
      final used = <int>{};
      final occurrences = <String, int>{};
      for (final row in block.rows) {
        final name = _nameKey(row.name);
        final occurrence = occurrences[name] ?? 0;
        occurrences[name] = occurrence + 1;

        int? id;
        if (data != null) {
          final candidates = [
            for (final exercise in builder.exercises)
              if (_nameKey(exercise.name) == name &&
                  !used.contains(exercise.sourceId))
                exercise.sourceId,
          ];
          id =
              candidates
                  .where((c) => dataSets.containsKey((session?['id'], c)))
                  .firstOrNull ??
              candidates
                  .where(
                    (c) => builder.links.any(
                      (l) =>
                          l.sourceWorkoutId == workoutId &&
                          l.sourceExerciseId == c,
                    ),
                  )
                  .firstOrNull ??
              candidates.firstOrNull;
          if (id == null) {
            id = builder.addExercise(row.name);
            builder.addDefaultRule(
              id,
              row.spec,
              startingWeights['$name|${row.spec}'] ?? 0,
            );
            if (week == latestWeek) builder.link(workoutId, id);
          }
        } else {
          final workoutKey = '$workoutId|$name|$occurrence';
          final specKey = '$name|${row.spec}|$occurrence';
          final shared = '$name||$occurrence';
          id = splitNames.contains(name)
              ? bySpec[specKey] ?? byWorkout[workoutKey]
              : bySpec[shared];
          if (id == null) {
            id = builder.addExercise(row.name);
            builder.addDefaultRule(
              id,
              row.spec,
              startingWeights['$name|${row.spec}'] ??
                  kilograms(row.calculated ?? row.performed) ??
                  0,
            );
          }
          bySpec[splitNames.contains(name) ? specKey : shared] = id;
          byWorkout.putIfAbsent(workoutKey, () => id!);
          builder.link(workoutId, id);
        }
        used.add(id);
        exerciseOfRow[row] = id;
      }
    }
  }

  final sessions = <BackupSession>[];
  final setLogs = <BackupSetLog>[];
  final notes = <BackupSessionExerciseNote>[];
  var lastSessionId = records(
    'session',
  ).fold(0, (last, s) => (s['id'] as int) > last ? s['id'] as int : last);

  DateTime? date(Object? value) =>
      value == null ? null : DateTime.parse(value as String);

  for (final week in tabs.keys) {
    final blocks = tabs[week]!;
    for (var position = 0; position < blocks.length; position++) {
      final block = blocks[position];
      final stored =
          dataSessions[(week, block.ordinal, _nameKey(block.workout))];
      if (stored == null && !block.hasValues) continue;

      final sessionId = stored?['id'] as int? ?? ++lastSessionId;
      // Dates are not shown in the weekly tabs, so keep week and block order.
      final startedAt =
          date(stored?['started_at']) ??
          now
              .subtract(Duration(days: 7 * (latestWeek - week)))
              .subtract(Duration(hours: blocks.length - position));
      final completed =
          week < latestWeek || block.rows.any((row) => row.reps.isNotEmpty);
      sessions.add(
        BackupSession(
          sourceId: sessionId,
          sourceWorkoutId:
              stored?['workout_id'] as int? ??
              workoutByTitle[_nameKey(block.workout)]!,
          startedAt: startedAt,
          completedAt: stored != null
              ? date(stored['completed_at'])
              : completed
              ? startedAt.add(const Duration(minutes: 30))
              : null,
          snapshotJson: jsonEncode({
            if (stored != null)
              ..._jsonMap(stored['snapshot_json'] as String? ?? '{}'),
            'workoutWeek': week,
          }),
        ),
      );

      for (final row in block.rows) {
        final exerciseId = exerciseOfRow[row]!;
        if (row.comment.isNotEmpty) {
          notes.add(
            BackupSessionExerciseNote(
              sourceSessionId: sessionId,
              sourceExerciseId: exerciseId,
              comment: row.comment,
            ),
          );
        }
        final existing = dataSets[(sessionId, exerciseId)] ?? const {};
        // A row without values and without stored sets was never performed.
        if (stored != null && existing.isEmpty && !row.hasValues) continue;

        final first = existing.keys.toList()..sort();
        final storedCalculated = first.isEmpty
            ? null
            : (existing[first.first]!['calculated_weight'] as num).toDouble();
        final storedPerformed = first
            .map((i) => existing[i]!['performed_weight'] as num?)
            .nonNulls
            .firstOrNull
            ?.toDouble();
        // Compare as written, so an untouched cell keeps the exact kilograms.
        final calculatedEdited = row.calculated != shown(storedCalculated);
        final performedEdited = row.performed != shown(storedPerformed);
        final rowPerformed = kilograms(row.performed);

        final indexes = <int>{...existing.keys, ...row.reps.keys};
        if (existing.isEmpty) {
          final count = row.spec?.sets ?? _minSetColumns;
          indexes.addAll(List.generate(count, (i) => i));
        }
        for (final setIndex in indexes.toList()..sort()) {
          final old = existing[setIndex];
          final reps = row.reps[setIndex];
          final repsEdited = reps != old?['reps'];
          final double? performed;
          if (old != null && !performedEdited) {
            performed = (old['performed_weight'] as num?)?.toDouble();
          } else if (existing.isEmpty && row.reps.isNotEmpty && reps == null) {
            performed = null;
          } else if (existing.isNotEmpty && old == null) {
            performed = reps == null ? null : rowPerformed;
          } else {
            performed = rowPerformed;
          }

          final snapshot = old != null
              ? _jsonMap(old['rule_snapshot_json'] as String? ?? '{}')
              : <String, dynamic>{
                  'setCount': row.spec?.sets ?? _minSetColumns,
                  'minReps': row.spec?.min,
                  'maxReps': row.spec?.max,
                  'startingWeight': builder.rules[exerciseId]?.startingWeight,
                  'increaseWeight': builder.rules[exerciseId]?.increaseWeight,
                  'decreaseWeight': builder.rules[exerciseId]?.decreaseWeight,
                };
          if (row.spec case final spec?) {
            snapshot['setCount'] = spec.sets;
            snapshot['minReps'] = spec.min;
            snapshot['maxReps'] = spec.max;
          }
          // Drop saved keyboard input that would hide an edited value.
          if (repsEdited) snapshot.remove('inputReps');
          if (performedEdited) snapshot.remove('inputWeight');

          setLogs.add(
            BackupSetLog(
              sourceSessionId: sessionId,
              sourceExerciseId: exerciseId,
              setIndex: setIndex,
              reps: reps,
              performedWeight: performed,
              calculatedWeight: old != null && !calculatedEdited
                  ? (old['calculated_weight'] as num).toDouble()
                  : kilograms(row.calculated ?? row.performed) ?? 0,
              ruleSnapshotJson: jsonEncode(snapshot),
              completed: old != null && !repsEdited && !performedEdited
                  ? old['completed'] as bool
                  : reps != null && performed != null,
              lastUpdatedAt: date(old?['last_updated_at']),
            ),
          );
        }
      }
    }
  }

  final sourceName = (meta?['profile_name'] as String?)?.trim() ?? '';
  return ParsedProfileBackup(
    sourceName: sourceName.isEmpty ? 'Excel' : sourceName,
    data: ProfileBackupData(
      workouts: builder.workouts,
      exercises: builder.exercises,
      rules: builder.rules.values.toList(),
      workoutExercises: builder.links,
      sessions: sessions,
      setLogs: setLogs,
      exerciseNotes: notes,
      measurements: [
        for (final item in records('measurement'))
          BackupMeasurement(
            measuredAt: DateTime.parse(item['measured_at'] as String),
            valuesJson: _validatedJsonObject(
              item['values_json'] as String,
              'measurement.values_json',
            ),
          ),
      ],
    ),
    warnings: [
      if (data == null)
        '"veri" sayfası yok: tarihler tahmin edilecek, ağırlıklar ${unit.label} '
            'sayılacak, artış/azalış ${formatNumber(unit.defaultStep)} ${unit.label} '
            'alınacak; kas eşlemeleri ve ölçümler aktarılmayacak.',
    ],
  );
}
