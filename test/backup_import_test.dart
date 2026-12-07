import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/excel_backup.dart' as app;

void main() {
  test('parses the complete app backup layout', () {
    final parsed = app.parseFitnessBackup(_backup());

    expect(parsed, isNotNull);
    expect(parsed!.sourceName, 'Backup profile');
    expect(parsed.data.workouts, hasLength(1));
    expect(parsed.data.exercises, hasLength(1));
    expect(
      parsed.data.exercises.single.muscleMappingJson,
      '{"catalog_id":"Hammer_Curls"}',
    );
    expect(parsed.data.rules, hasLength(1));
    expect(parsed.data.workoutExercises, hasLength(1));
    expect(parsed.data.sessions, hasLength(1));
    expect(parsed.data.setLogs, hasLength(1));
    expect(parsed.data.measurements, hasLength(1));
    expect(parsed.data.exerciseNotes.single.comment, 'Keep back straight');
    expect(parsed.data.sessions.single.snapshotJson, '{"workoutWeek":2}');
    expect(parsed.data.setLogs.single.ruleSnapshotJson, '{"setCount":1}');
    expect(
      parsed.data.setLogs.single.lastUpdatedAt,
      DateTime(2026, 12, 1, 10, 5),
    );
    expect(parsed.warnings, isEmpty);
  });

  test('maps old app backup layouts and discloses missing data sheets', () {
    final parsed = app.parseFitnessBackup(_backup(oldLayout: true));

    expect(parsed, isNotNull);
    expect(parsed!.data.sessions, hasLength(1));
    expect(parsed.data.exerciseNotes, isEmpty);
    expect(parsed.data.setLogs.single.ruleSnapshotJson, '{}');
    expect(parsed.warnings, isNotEmpty);
  });

  test('rejects a workout link to a missing exercise', () {
    expect(
      () => app.parseFitnessBackup(_backup(invalidLink: true)),
      throwsFormatException,
    );
  });
}

Excel _backup({bool oldLayout = false, bool invalidLink = false}) {
  final excel = Excel.createExcel();
  excel['Profiles'].appendRow([
    TextCellValue('profile_id'),
    TextCellValue('name'),
  ]);
  excel['Profiles'].appendRow([
    IntCellValue(1),
    TextCellValue('Backup profile'),
  ]);

  if (!oldLayout) {
    excel['Program'].appendRow([
      TextCellValue('program_type'),
      TextCellValue('profile_created_at'),
      TextCellValue('week_progression'),
    ]);
    excel['Program'].appendRow([
      TextCellValue('workout_cycle'),
      TextCellValue('2026-01-02T00:00:00.000'),
      TextCellValue('advance_after_all_workouts_complete'),
    ]);
    excel['Settings'].appendRow([TextCellValue('key'), TextCellValue('value')]);
    excel['Settings'].appendRow([
      TextCellValue('format_version'),
      IntCellValue(5),
    ]);
  }

  excel['Workouts'].appendRow([
    TextCellValue('workout_id'),
    TextCellValue('profile_id'),
    TextCellValue('name'),
    TextCellValue('sort_order'),
  ]);
  excel['Workouts'].appendRow([
    IntCellValue(10),
    IntCellValue(1),
    TextCellValue('Workout A'),
    IntCellValue(0),
  ]);

  excel['Exercises'].appendRow([
    TextCellValue('exercise_id'),
    TextCellValue('profile_id'),
    TextCellValue('name'),
    if (!oldLayout) TextCellValue('muscle_mapping_json'),
  ]);
  excel['Exercises'].appendRow([
    IntCellValue(20),
    IntCellValue(1),
    TextCellValue('Squat'),
    if (!oldLayout) TextCellValue('{"catalog_id":"Hammer_Curls"}'),
  ]);

  excel['Rules'].appendRow([
    TextCellValue('exercise_id'),
    TextCellValue('set_count'),
    TextCellValue('min_reps'),
    TextCellValue('max_reps'),
    TextCellValue('starting_weight'),
    TextCellValue('increase_weight'),
    TextCellValue('decrease_weight'),
  ]);
  excel['Rules'].appendRow([
    IntCellValue(20),
    IntCellValue(1),
    IntCellValue(8),
    IntCellValue(12),
    DoubleCellValue(60),
    DoubleCellValue(2.5),
    DoubleCellValue(2.5),
  ]);

  excel['WorkoutExercises'].appendRow([
    TextCellValue('workout_id'),
    TextCellValue('exercise_id'),
    TextCellValue('sort_order'),
  ]);
  excel['WorkoutExercises'].appendRow([
    IntCellValue(10),
    IntCellValue(invalidLink ? 999 : 20),
    IntCellValue(0),
  ]);

  excel['Sessions'].appendRow([
    TextCellValue('session_id'),
    TextCellValue('workout_id'),
    TextCellValue('started_at'),
    TextCellValue('completed_at'),
    if (!oldLayout) TextCellValue('snapshot_json'),
  ]);
  excel['Sessions'].appendRow([
    IntCellValue(30),
    IntCellValue(10),
    TextCellValue('2026-12-01T10:00:00.000'),
    TextCellValue('2026-12-01T10:45:00.000'),
    if (!oldLayout) TextCellValue('{"workoutWeek":2}'),
  ]);

  if (!oldLayout) {
    excel['Exercise Comments'].appendRow([
      TextCellValue('session_id'),
      TextCellValue('exercise_id'),
      TextCellValue('comment'),
    ]);
    excel['Exercise Comments'].appendRow([
      IntCellValue(30),
      IntCellValue(20),
      TextCellValue('Keep back straight'),
    ]);
  }

  excel['Set Details'].appendRow([
    TextCellValue('session_id'),
    TextCellValue('exercise_id'),
    TextCellValue('set_index'),
    TextCellValue('reps'),
    TextCellValue('performed_weight'),
    TextCellValue('calculated_weight'),
    if (!oldLayout) TextCellValue('rule_snapshot_json'),
    TextCellValue('completed'),
    if (!oldLayout) TextCellValue('last_updated_at'),
  ]);
  excel['Set Details'].appendRow([
    IntCellValue(30),
    IntCellValue(20),
    IntCellValue(0),
    IntCellValue(10),
    DoubleCellValue(60),
    DoubleCellValue(60),
    if (!oldLayout) TextCellValue('{"setCount":1}'),
    TextCellValue('true'),
    if (!oldLayout) TextCellValue('2026-12-01T10:05:00.000'),
  ]);

  if (!oldLayout) {
    excel['Measurements'].appendRow([
      TextCellValue('measured_at'),
      TextCellValue('values_json'),
    ]);
    excel['Measurements'].appendRow([
      TextCellValue('2026-12-01T10:00:00.000'),
      TextCellValue('{"weight":80}'),
    ]);
  }

  return excel;
}
