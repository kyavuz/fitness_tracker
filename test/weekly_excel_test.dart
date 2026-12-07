import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fitness_tracker/database.dart';
import 'package:fitness_tracker/excel_backup.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  Excel example() => Excel.decodeBytes(
    File('test/fixtures/weekly_example.xlsx').readAsBytesSync(),
  );

  Future<Profile> importInto(AppDatabase target, Excel excel) async {
    final id = await target.createProfile('Test');
    await target.importProfileBackup(
      profileId: id,
      backup: parseWeeklyWorkbook(excel)!.data,
      includeWorkouts: true,
      includeHistory: true,
    );
    return (target.select(
      target.profiles,
    )..where((p) => p.id.equals(id))).getSingle();
  }

  test('imports the example workbook', () {
    final data = parseWeeklyWorkbook(example())!.data;

    expect(data.workouts.map((w) => w.name), [
      'workout a',
      'workout b',
      'workout c',
    ]);
    expect(data.sessions, hasLength(6));
    expect(data.exerciseNotes, hasLength(6));
    // Same name with a different "set x tekrar" is a separate exercise.
    expect(
      data.exercises.where((e) => e.name == 'chest fly machine'),
      hasLength(2),
    );
    expect(data.exercises.where((e) => e.name == 'hammer curl'), hasLength(1));
    expect(data.workoutExercises, hasLength(12));

    final crunch = data.exercises.singleWhere(
      (e) => e.name == 'crunch machine',
    );
    final sets = data.setLogs
        .where((s) => s.sourceExerciseId == crunch.sourceId)
        .toList();
    expect(sets.map((s) => s.reps), [12, 12, 10, 12, 12, 10]);
    expect(sets.first.calculatedWeight, 15);
    expect(sets.first.performedWeight, 12.5);
  });

  test('exporting the imported example reproduces its weekly tabs', () async {
    final profile = await importInto(db, example());
    final exported = Excel.decodeBytes(
      (await buildWeeklyWorkbook(db, profile)).encode()!,
    );

    expect(exported.tables.keys, ['hafta 1', 'hafta 2', 'veri']);

    // Workout c has an "8x5-8" row, so its tabs carry eight set columns while
    // the example has three. Compare by meaning of the column, not position.
    Map<String, String> cells(Sheet sheet, int setColumns) {
      final result = <String, String>{};
      for (var r = 0; r < sheet.rows.length; r++) {
        for (var c = 0; c < sheet.rows[r].length; c++) {
          var text = cellText(sheet.rows[r][c]);
          if (text.isEmpty) continue;
          text = text.replaceFirst(RegExp(r'\.0$'), '');
          // Map every position back to the three-set layout of the example.
          final comments = 5 + setColumns;
          final previous = comments + 2;
          final String column;
          if (c < 7) {
            column = '$c';
          } else if (c == comments) {
            column = '8';
          } else if (c >= previous && c < previous + 3) {
            column = '${10 + c - previous}';
          } else {
            continue; // headers of the extra set columns
          }
          result['$r:$column'] = text;
        }
      }
      return result;
    }

    final source = example();
    for (final name in ['hafta 1', 'hafta 2']) {
      final expected = cells(source.tables[name]!, 3);
      if (name == 'hafta 1') {
        // The first week has no previous week to show.
        expected.removeWhere((key, value) {
          final column = int.parse(key.split(':')[1]);
          return column >= 10 && num.tryParse(value) != null;
        });
      }
      expect(cells(exported.tables[name]!, 8), expected, reason: name);
    }
  });

  test('export and import keeps what the weekly tabs cannot show', () async {
    final profileId = await db.createProfile('Kaynak');
    final workoutId = await db.createWorkout(profileId, 'A');
    final squat = await db.createExercise(profileId, 'Squat');
    await db.createExercise(profileId, 'Unused');
    await db.addExerciseToWorkout(workoutId, squat);
    await db.setExerciseMuscleMapping(
      exerciseId: squat,
      muscleMappingJson: '{"catalog_id":"Hammer_Curls"}',
    );
    await db.saveRule(
      exerciseId: squat,
      setCount: 2,
      minReps: 5,
      maxReps: 8,
      startingWeight: 50,
      increaseWeight: 5,
      decreaseWeight: 1.25,
    );
    final first = await db.createWorkoutSession(
      profileId: profileId,
      workoutId: workoutId,
    );
    for (var set = 0; set < 2; set++) {
      await db.updateSessionSet(
        sessionId: first,
        exerciseId: squat,
        setIndex: set,
        reps: 8,
        performedWeight: 50.0 + set * 2.5,
        repsText: '8',
        weightText: '${50.0 + set * 2.5}',
      );
    }
    await db.completeWorkoutSession(first);
    await db.createWorkoutSession(profileId: profileId, workoutId: workoutId);
    await db
        .into(db.bodyMeasurements)
        .insert(
          BodyMeasurementsCompanion.insert(
            profileId: profileId,
            measuredAt: DateTime(2026, 1, 2),
            valuesJson: '{"weight":80}',
          ),
        );
    final profile = await (db.select(db.profiles)).getSingle();

    final target = AppDatabase(NativeDatabase.memory());
    addTearDown(target.close);
    final copy = await importInto(
      target,
      Excel.decodeBytes((await buildWeeklyWorkbook(db, profile)).encode()!),
    );

    String strip(Object row) => row.toString().replaceAll(
      RegExp(r'(id|profileId|workoutId|exerciseId|sessionId): \d+, '),
      '',
    );
    Future<List<List<String>>> dump(AppDatabase source) async => [
      [for (final r in await source.select(source.workouts).get()) strip(r)],
      [for (final r in await source.select(source.exercises).get()) strip(r)],
      [
        for (final r in await source.select(source.exerciseRules).get())
          strip(r),
      ],
      [for (final r in await source.select(source.sessions).get()) strip(r)],
      [for (final r in await source.select(source.setLogs).get()) strip(r)],
      [
        for (final r in await source.select(source.bodyMeasurements).get())
          strip(r),
      ],
    ];
    expect(copy.name, 'Test');
    expect(await dump(target), await dump(db));
  });

  test('edits made in a weekly tab win over the data sheet', () async {
    final profile = await importInto(db, example());
    final workbook = await buildWeeklyWorkbook(db, profile);
    final sheet = workbook['hafta 1'];
    sheet.cell(CellIndex.indexByString('E3')).value = IntCellValue(5);
    sheet.cell(CellIndex.indexByString('C3')).value = TextCellValue('37,5');

    final data = parseWeeklyWorkbook(workbook)!.data;
    final edited = data.setLogs.where(
      (s) =>
          s.sourceSessionId == data.sessions.first.sourceId &&
          s.sourceExerciseId == data.setLogs.first.sourceExerciseId,
    );
    expect(edited.map((s) => s.reps), [5, 7, 6]);
    expect(edited.map((s) => s.performedWeight), [37.5, 37.5, 37.5]);
  });

  test('exports the program when there is no history', () async {
    final profileId = await db.createProfile('Boş');
    final workoutId = await db.createWorkout(profileId, 'A');
    await db.addExerciseToWorkout(
      workoutId,
      await db.createExercise(profileId, 'Squat'),
    );
    final profile = await (db.select(db.profiles)).getSingle();

    final workbook = await buildWeeklyWorkbook(db, profile);
    final data = parseWeeklyWorkbook(workbook)!.data;

    expect(workbook.tables.keys, ['hafta 1', 'veri']);
    expect(data.workoutExercises, hasLength(1));
    expect(data.sessions, isEmpty);
  });

  test('reports the cell that cannot be read', () {
    final workbook = example();
    workbook['hafta 2'].cell(CellIndex.indexByString('F4')).value =
        TextCellValue('abc');

    expect(
      () => parseWeeklyWorkbook(workbook),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('F4'),
        ),
      ),
    );
  });
}
