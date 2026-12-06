import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'database.dart';

const exerciseMuscleMappingColumn = 'muscle_mapping_json';

const _muscleGroups = <_MuscleGroup>[
  _MuscleGroup('abdominals', 'Karın'),
  _MuscleGroup('abductors', 'Kalça dışı'),
  _MuscleGroup('adductors', 'İç bacak'),
  _MuscleGroup('biceps', 'Biceps'),
  _MuscleGroup('calves', 'Baldır'),
  _MuscleGroup('chest', 'Göğüs'),
  _MuscleGroup('forearms', 'Ön kol'),
  _MuscleGroup('glutes', 'Kalça'),
  _MuscleGroup('hamstrings', 'Arka bacak'),
  _MuscleGroup('lats', 'Kanat'),
  _MuscleGroup('lower back', 'Bel'),
  _MuscleGroup('middle back', 'Orta sırt'),
  _MuscleGroup('neck', 'Boyun'),
  _MuscleGroup('obliques', 'Yan karın'),
  _MuscleGroup('quadriceps', 'Ön bacak'),
  _MuscleGroup('shoulders', 'Omuz'),
  _MuscleGroup('traps', 'Trapez'),
  _MuscleGroup('triceps', 'Triceps'),
];

const _regionLabels = <String, String>{
  'abs': 'Karın',
  'adductors': 'İç bacak',
  'biceps': 'Biceps',
  'calves': 'Baldır',
  'chest': 'Göğüs',
  'deltoids': 'Omuz',
  'forearm': 'Ön kol',
  'gluteal': 'Kalça',
  'hamstring': 'Arka bacak',
  'lower-back': 'Bel',
  'neck': 'Boyun',
  'obliques': 'Yan karın',
  'quadriceps': 'Ön bacak',
  'trapezius': 'Trapez',
  'triceps': 'Triceps',
  'upper-back': 'Sırt',
};

const _muscleToRegion = <String, String>{
  'abdominals': 'abs',
  'abductors': 'gluteal',
  'adductors': 'adductors',
  'biceps': 'biceps',
  'calves': 'calves',
  'chest': 'chest',
  'forearms': 'forearm',
  'glutes': 'gluteal',
  'hamstrings': 'hamstring',
  'lats': 'upper-back',
  'lower back': 'lower-back',
  'middle back': 'upper-back',
  'neck': 'neck',
  'obliques': 'obliques',
  'quadriceps': 'quadriceps',
  'shoulders': 'deltoids',
  'traps': 'trapezius',
  'triceps': 'triceps',
};

const _equipmentLabels = <String, String>{
  'band': 'Direnç bandı',
  'barbell': 'Barbell',
  'bench': 'Sehpa',
  'bodyweight': 'Vücut ağırlığı',
  'cable': 'Kablo',
  'dip bars': 'Dips barı',
  'dumbbell': 'Dumbbell',
  'exercise ball': 'Pilates topu',
  'ez bar': 'EZ bar',
  'foam roller': 'Foam roller',
  'kettlebell': 'Kettlebell',
  'landmine': 'Landmine',
  'machine': 'Makine',
  'medicine ball': 'Sağlık topu',
  'other': 'Diğer',
  'plate': 'Plaka',
  'pull-up bar': 'Barfiks barı',
  'smith machine': 'Smith makinesi',
  'suspension': 'Askı (TRX)',
};

const _typeLabels = <String, String>{
  'cardio': 'Kardiyo',
  'mobility': 'Mobilite',
  'olympic': 'Olimpik halter',
  'other': 'Diğer',
  'plyometric': 'Pliometrik',
  'powerlifting': 'Powerlifting',
  'strength': 'Kuvvet',
  'stretching': 'Esneme',
  'strongman': 'Strongman',
};

const _svgMuscleRegions = <String>[
  'abs',
  'adductors',
  'ankles',
  'biceps',
  'calves',
  'chest',
  'deltoids',
  'feet',
  'forearm',
  'gluteal',
  'hair',
  'hands',
  'head',
  'hamstring',
  'knees',
  'lower-back',
  'neck',
  'obliques',
  'quadriceps',
  'tibialis',
  'trapezius',
  'triceps',
  'upper-back',
];

class _MuscleGroup {
  final String id;
  final String label;

  const _MuscleGroup(this.id, this.label);
}

class ExerciseMuscleSource {
  final String source;
  final String license;
  final List<String> authors;

  const ExerciseMuscleSource({
    required this.source,
    required this.license,
    this.authors = const [],
  });

  factory ExerciseMuscleSource.fromJson(Map<String, dynamic> json) {
    return ExerciseMuscleSource(
      source: json['source'] as String,
      license: json['license'] as String,
      authors: List<String>.from(json['authors'] as List? ?? const []),
    );
  }

  String get attribution =>
      [source, license, if (authors.isNotEmpty) authors.join(', ')].join(' • ');
}

class ExerciseMuscleEntry {
  final String id;
  final String name;
  final List<String> aliases;
  final List<String> primaryMuscles;
  final List<String> secondaryMuscles;
  final List<String> tertiaryMuscles;
  final List<String> equipment;
  final String? type;
  final List<ExerciseMuscleSource> sources;

  const ExerciseMuscleEntry({
    required this.id,
    required this.name,
    required this.primaryMuscles,
    required this.secondaryMuscles,
    this.aliases = const [],
    this.tertiaryMuscles = const [],
    this.equipment = const [],
    this.type,
    this.sources = const [],
  });

  factory ExerciseMuscleEntry.fromJson(Map<String, dynamic> json) {
    List<String> strings(String key) =>
        List<String>.from(json[key] as List? ?? const []);
    return ExerciseMuscleEntry(
      id: json['id'] as String,
      name: json['name'] as String,
      aliases: strings('aliases'),
      primaryMuscles: List<String>.from(json['primaryMuscles'] as List),
      secondaryMuscles: List<String>.from(json['secondaryMuscles'] as List),
      tertiaryMuscles: strings('tertiaryMuscles'),
      equipment: strings('equipment'),
      type: json['type'] as String?,
      sources: [
        for (final source in json['sources'] as List? ?? const [])
          ExerciseMuscleSource.fromJson(source as Map<String, dynamic>),
      ],
    );
  }

  /// Turkish equipment and movement type labels, for list subtitles.
  String get details => [
    for (final item in equipment) _equipmentLabels[item] ?? item,
    if (type != null && type != 'other') _typeLabels[type] ?? type!,
  ].join(' • ');
}

class ExerciseNameSelection {
  final String name;
  final ExerciseMuscleEntry? catalogEntry;

  const ExerciseNameSelection.freeform(this.name) : catalogEntry = null;

  ExerciseNameSelection.catalog(ExerciseMuscleEntry entry)
    : name = entry.name,
      catalogEntry = entry;
}

class ExerciseMuscleCatalog {
  final List<ExerciseMuscleEntry> exercises;
  final Map<String, ExerciseMuscleEntry> byId;
  final Map<String, List<ExerciseMuscleEntry>> _byName = {};
  final Map<String, List<ExerciseMuscleEntry>> _byAlias = {};

  /// Normalized name (first) and aliases of every entry, computed once.
  late final List<List<String>> _searchNames = [
    for (final exercise in exercises)
      [
        _normalizeExerciseName(exercise.name),
        ...exercise.aliases.map(_normalizeExerciseName),
      ],
  ];

  ExerciseMuscleCatalog._(this.exercises)
    : byId = {for (final exercise in exercises) exercise.id: exercise} {
    for (var i = 0; i < exercises.length; i++) {
      final [name, ...aliases] = _searchNames[i];
      _byName.putIfAbsent(name, () => []).add(exercises[i]);
      for (final alias in aliases.toSet()) {
        _byAlias.putIfAbsent(alias, () => []).add(exercises[i]);
      }
    }
  }

  static Future<ExerciseMuscleCatalog>? _cached;

  static Future<ExerciseMuscleCatalog> load() {
    return _cached ??= rootBundle
        .loadString('assets/exercise_muscles.json')
        .then(
          (source) =>
              ExerciseMuscleCatalog.fromJson(jsonDecode(source) as List),
        );
  }

  factory ExerciseMuscleCatalog.fromJson(List<dynamic> rows) {
    return ExerciseMuscleCatalog._(
      rows
          .map(
            (row) => ExerciseMuscleEntry.fromJson(row as Map<String, dynamic>),
          )
          .toList(growable: false),
    );
  }

  /// A unique match by name, otherwise a unique match by alias.
  ExerciseMuscleEntry? exactMatch(String exerciseName) {
    final query = _normalizeExerciseName(exerciseName);
    final matches = _byName[query] ?? _byAlias[query];
    return matches?.length == 1 ? matches!.single : null;
  }

  List<ExerciseMuscleEntry> suggestions(String query, {int limit = 20}) {
    final normalizedQuery = _normalizeExerciseName(query);
    if (normalizedQuery.isEmpty) {
      return exercises.take(limit).toList(growable: false);
    }
    final queryTokens = normalizedQuery.split(' ').toSet();
    final scored = <({ExerciseMuscleEntry exercise, double score})>[];
    for (var i = 0; i < exercises.length; i++) {
      var best = 0.0;
      for (var j = 0; j < _searchNames[i].length; j++) {
        final name = _searchNames[i][j];
        double score;
        if (name == normalizedQuery) {
          score = j == 0 ? 2 : 1.5;
        } else {
          final nameTokens = name.split(' ').toSet();
          final commonCount = queryTokens.intersection(nameTokens).length;
          final coverage = commonCount / queryTokens.length;
          final precision = commonCount / nameTokens.length;
          score = coverage * 0.7 + precision * 0.3;
          if (name.contains(normalizedQuery) && score < 0.95) score = 0.95;
        }
        if (score > best) best = score;
      }
      if (best >= 0.25) scored.add((exercise: exercises[i], score: best));
    }
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0
          ? byScore
          : a.exercise.name.compareTo(b.exercise.name);
    });
    return scored
        .take(limit)
        .map((item) => item.exercise)
        .toList(growable: false);
  }
}

class ExerciseMuscleMapping {
  final String? catalogExerciseId;
  final List<String> primaryMuscles;
  final List<String> secondaryMuscles;
  final List<String> tertiaryMuscles;

  const ExerciseMuscleMapping.catalog(String id)
    : catalogExerciseId = id,
      primaryMuscles = const [],
      secondaryMuscles = const [],
      tertiaryMuscles = const [];

  const ExerciseMuscleMapping.manual({
    required this.primaryMuscles,
    required this.secondaryMuscles,
    this.tertiaryMuscles = const [],
  }) : catalogExerciseId = null;

  bool get isCatalogMapping => catalogExerciseId != null;

  String toJson() {
    if (catalogExerciseId case final id?) {
      return jsonEncode({'catalog_id': id});
    }
    return jsonEncode({
      'primary': primaryMuscles,
      'secondary': secondaryMuscles,
      if (tertiaryMuscles.isNotEmpty) 'tertiary': tertiaryMuscles,
    });
  }

  static ExerciseMuscleMapping? tryParse(String? source) {
    if (source == null || source.trim().isEmpty) return null;
    try {
      final json = jsonDecode(source) as Map<String, dynamic>;
      if (json['catalog_id'] case final String id when id.isNotEmpty) {
        return ExerciseMuscleMapping.catalog(id);
      }
      final primary = List<String>.from(json['primary'] as List);
      final secondary = List<String>.from(json['secondary'] as List);
      final tertiary = List<String>.from(json['tertiary'] as List? ?? const []);
      final all = [...primary, ...secondary, ...tertiary];
      if (primary.isEmpty ||
          all.any(
            (muscle) => !_muscleGroups.any((group) => group.id == muscle),
          ) ||
          all.toSet().length != all.length) {
        return null;
      }
      return ExerciseMuscleMapping.manual(
        primaryMuscles: primary,
        secondaryMuscles: secondary,
        tertiaryMuscles: tertiary,
      );
    } on Object {
      return null;
    }
  }

  static bool isValidJson(String? source) {
    return source == null || source.trim().isEmpty || tryParse(source) != null;
  }
}

/// Keep in sync with normalize() in tool/build_exercise_catalog.py.
String _normalizeExerciseName(String value) {
  final ascii = value
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .replaceAllMapped(
        RegExp(r'\b(push|pull) (up|down)(s?)\b'),
        (match) => '${match[1]}${match[2]}${match[3]}',
      );
  return ascii
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .map((token) {
        final singular =
            token.length > 4 && token.endsWith('s') && !token.endsWith('ss')
            ? token.substring(0, token.length - 1)
            : token;
        return switch (singular) {
          'db' || 'dumbell' => 'dumbbell',
          'bb' => 'barbell',
          'latt' => 'lat',
          'peck' => 'pec',
          'flye' || 'flys' => 'fly',
          _ => singular,
        };
      })
      .join(' ');
}

String? _regionForMuscle(String muscle) => _muscleToRegion[muscle];

String _muscleLabel(String id) {
  for (final group in _muscleGroups) {
    if (group.id == id) return group.label;
  }
  return id;
}

class _ResolvedMuscles {
  final String name;
  final List<String> primary;
  final List<String> secondary;
  final List<String> tertiary;

  const _ResolvedMuscles({
    required this.name,
    required this.primary,
    required this.secondary,
    required this.tertiary,
  });
}

_ResolvedMuscles? _resolveMuscles(
  Exercise exercise,
  ExerciseMuscleCatalog catalog,
) {
  final mapping = ExerciseMuscleMapping.tryParse(exercise.muscleMappingJson);
  if (mapping?.catalogExerciseId case final id?) {
    final entry = catalog.byId[id];
    if (entry == null) return null;
    return _ResolvedMuscles(
      name: entry.name,
      primary: entry.primaryMuscles,
      secondary: entry.secondaryMuscles,
      tertiary: entry.tertiaryMuscles,
    );
  }
  if (mapping != null) {
    return _ResolvedMuscles(
      name: exercise.name,
      primary: mapping.primaryMuscles,
      secondary: mapping.secondaryMuscles,
      tertiary: mapping.tertiaryMuscles,
    );
  }
  final exact = catalog.exactMatch(exercise.name);
  if (exact == null) return null;
  return _ResolvedMuscles(
    name: exact.name,
    primary: exact.primaryMuscles,
    secondary: exact.secondaryMuscles,
    tertiary: exact.tertiaryMuscles,
  );
}

Future<void> showExerciseMuscles(
  BuildContext context,
  AppDatabase db,
  Exercise exercise,
) async {
  try {
    final catalog = await ExerciseMuscleCatalog.load();
    if (!context.mounted) return;
    if (!ExerciseMuscleMapping.isValidJson(exercise.muscleMappingJson)) {
      throw const FormatException('Kayıtlı kas eşlemesi geçersiz.');
    }
    var mapping = ExerciseMuscleMapping.tryParse(exercise.muscleMappingJson);
    var mappingToEdit = mapping;
    if (mapping == null) {
      final exact = catalog.exactMatch(exercise.name);
      if (exact != null) {
        mapping = ExerciseMuscleMapping.catalog(exact.id);
        mappingToEdit = mapping;
        await db.setExerciseMuscleMapping(
          exerciseId: exercise.id,
          muscleMappingJson: mapping.toJson(),
        );
      }
    }

    while (true) {
      if (!context.mounted) return;
      mapping ??= await showModalBottomSheet<ExerciseMuscleMapping>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _ExerciseMusclePicker(
          catalog: catalog,
          exerciseName: exercise.name,
          initialMapping: mappingToEdit,
        ),
      );
      if (mapping == null || !context.mounted) return;
      if (!ExerciseMuscleMapping.isValidJson(mapping.toJson())) {
        throw const FormatException('Kas grubu eşlemesi geçersiz.');
      }
      await db.setExerciseMuscleMapping(
        exerciseId: exercise.id,
        muscleMappingJson: mapping.toJson(),
      );
      if (!context.mounted) return;
      final changeMapping = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _ExerciseMuscleDetails(
          exerciseName: exercise.name,
          mapping: mapping!,
          catalog: catalog,
        ),
      );
      if (changeMapping != true || !context.mounted) return;
      mappingToEdit = mapping;
      mapping = null;
    }
  } on Object catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Kas bilgisi açılamadı: $error')));
  }
}

Future<ExerciseNameSelection?> showExerciseNamePicker(
  BuildContext context,
) async {
  try {
    final catalog = await ExerciseMuscleCatalog.load();
    if (!context.mounted) return null;
    return showDialog<ExerciseNameSelection>(
      context: context,
      builder: (_) => ExerciseNamePickerDialog(catalog: catalog),
    );
  } on Object catch (error) {
    if (!context.mounted) return null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Hareket kataloğu açılamadı: $error')),
    );
    return null;
  }
}

Future<void> showWorkoutMuscleSummary(
  BuildContext context,
  AppDatabase db,
  int profileId, {
  int? workoutId,
}) async {
  try {
    final catalog = await ExerciseMuscleCatalog.load();
    final joined = db.select(db.workoutExercises).join([
      innerJoin(
        db.workouts,
        db.workouts.id.equalsExp(db.workoutExercises.workoutId),
      ),
      innerJoin(
        db.exercises,
        db.exercises.id.equalsExp(db.workoutExercises.exerciseId),
      ),
      leftOuterJoin(
        db.exerciseRules,
        db.exerciseRules.exerciseId.equalsExp(db.exercises.id),
      ),
    ]);
    Expression<bool> filter = db.workouts.profileId.equals(profileId);
    if (workoutId != null) {
      filter = filter & db.workoutExercises.workoutId.equals(workoutId);
    }
    joined.where(filter);
    final rows = await joined.get();
    final scores = <String, double>{};
    var matchedSlots = 0;
    var unmatchedSlots = 0;
    var plannedSets = 0;
    for (final row in rows) {
      final exercise = row.readTable(db.exercises);
      final muscles = _resolveMuscles(exercise, catalog);
      if (muscles == null) {
        unmatchedSlots++;
        continue;
      }
      matchedSlots++;
      final rule = row.readTableOrNull(db.exerciseRules);
      final setCount = rule?.setCount ?? 3;
      plannedSets += setCount;
      _addMuscleContribution(scores, muscles.primary, setCount.toDouble());
      _addMuscleContribution(scores, muscles.secondary, setCount * 0.5);
      _addMuscleContribution(scores, muscles.tertiary, setCount * 0.25);
    }
    if (!context.mounted) return;
    final title = workoutId == null
        ? 'Program kas dağılımı'
        : 'Workout kas dağılımı';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WorkoutMuscleSummary(
        title: title,
        scores: scores,
        matchedSlots: matchedSlots,
        unmatchedSlots: unmatchedSlots,
        plannedSets: plannedSets,
      ),
    );
  } on Object catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Kas özeti oluşturulamadı: $error')));
  }
}

void _addMuscleContribution(
  Map<String, double> scores,
  List<String> muscles,
  double contribution,
) {
  for (final muscle in muscles) {
    final region = _regionForMuscle(muscle);
    if (region != null) {
      scores.update(
        region,
        (value) => value + contribution,
        ifAbsent: () => contribution,
      );
    }
  }
}

Map<String, double> muscleContributions({
  required List<String> primaryMuscles,
  required List<String> secondaryMuscles,
  required int setCount,
  List<String> tertiaryMuscles = const [],
}) {
  final scores = <String, double>{};
  _addMuscleContribution(scores, primaryMuscles, setCount.toDouble());
  _addMuscleContribution(scores, secondaryMuscles, setCount * 0.5);
  _addMuscleContribution(scores, tertiaryMuscles, setCount * 0.25);
  return scores;
}

class ExerciseNamePickerDialog extends StatefulWidget {
  final ExerciseMuscleCatalog catalog;

  const ExerciseNamePickerDialog({super.key, required this.catalog});

  @override
  State<ExerciseNamePickerDialog> createState() =>
      _ExerciseNamePickerDialogState();
}

class _ExerciseNamePickerDialogState extends State<ExerciseNamePickerDialog> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim();
    final suggestions = query.isEmpty
        ? const <ExerciseMuscleEntry>[]
        : widget.catalog.suggestions(query, limit: 8);

    return AlertDialog(
      title: const Text('Hareket ekle'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Hareket adını yazıp katalogdan seçin veya kendi adınızla ekleyin.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Hareket adı',
                hintText: 'Örn. Hammer curl',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: query.isEmpty
                  ? const Center(
                      child: Text(
                        'Katalog önerilerini görmek için yazmaya başlayın.',
                      ),
                    )
                  : suggestions.isEmpty
                  ? const Center(
                      child: Text(
                        'Eşleşme yok. Serbest isimle ekleyebilirsiniz.',
                      ),
                    )
                  : ListView.builder(
                      itemCount: suggestions.length,
                      itemBuilder: (context, index) {
                        final entry = suggestions[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(entry.name),
                          subtitle: Text(
                            [
                              if (entry.details.isNotEmpty) entry.details,
                              'Birincil: ${_labelsForMuscles(entry.primaryMuscles)}',
                              'İkincil: ${_labelsForMuscles(entry.secondaryMuscles)}',
                            ].join('\n'),
                          ),
                          isThreeLine: true,
                          onTap: () => Navigator.pop(
                            context,
                            ExerciseNameSelection.catalog(entry),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: query.isEmpty
                  ? null
                  : () => Navigator.pop(
                      context,
                      ExerciseNameSelection.freeform(query),
                    ),
              icon: const Icon(Icons.edit_outlined),
              label: Text(
                query.isEmpty
                    ? 'Serbest isimle ekle'
                    : '“$query” olarak serbest ekle',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExerciseMusclePicker extends StatefulWidget {
  final ExerciseMuscleCatalog catalog;
  final String exerciseName;
  final ExerciseMuscleMapping? initialMapping;

  const _ExerciseMusclePicker({
    required this.catalog,
    required this.exerciseName,
    this.initialMapping,
  });

  @override
  State<_ExerciseMusclePicker> createState() => _ExerciseMusclePickerState();
}

class _ExerciseMusclePickerState extends State<_ExerciseMusclePicker> {
  late final TextEditingController _search;
  bool _manual = false;
  final Set<String> _primary = {};
  final Set<String> _secondary = {};
  final Set<String> _tertiary = {};

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: widget.exerciseName);
    if (widget.initialMapping case final mapping?) {
      _primary.addAll(mapping.primaryMuscles);
      _secondary.addAll(mapping.secondaryMuscles);
      _tertiary.addAll(mapping.tertiaryMuscles);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.catalog.suggestions(_search.text);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text(
                'Kas eşleştirmesi: ${widget.exerciseName}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Katalogdan seç'),
                    icon: Icon(Icons.search),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Kendim seçeyim'),
                    icon: Icon(Icons.tune),
                  ),
                ],
                selected: {_manual},
                onSelectionChanged: (value) =>
                    setState(() => _manual = value.single),
              ),
            ),
            if (!_manual) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'Egzersiz adı',
                    hintText: 'Örn. Dumbbell Bench Press',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              Expanded(
                child: matches.isEmpty
                    ? const Center(child: Text('Benzer egzersiz bulunamadı.'))
                    : ListView.builder(
                        itemCount: matches.length,
                        itemBuilder: (_, index) {
                          final match = matches[index];
                          return ListTile(
                            title: Text(match.name),
                            subtitle: Text(
                              [
                                if (match.details.isNotEmpty) match.details,
                                'Birincil: ${_labelsForMuscles(match.primaryMuscles)}',
                              ].join('\n'),
                            ),
                            trailing: const Icon(Icons.arrow_forward),
                            onTap: () => Navigator.pop(
                              context,
                              ExerciseMuscleMapping.catalog(match.id),
                            ),
                          );
                        },
                      ),
              ),
            ] else ...[
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  children: [
                    Text(
                      'Birincil kaslar',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _muscleChips(_primary, [_secondary, _tertiary]),
                    const SizedBox(height: 20),
                    Text(
                      'İkincil kaslar',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _muscleChips(_secondary, [_primary, _tertiary]),
                    const SizedBox(height: 20),
                    Text(
                      'Üçüncül kaslar (isteğe bağlı)',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    _muscleChips(_tertiary, [_primary, _secondary]),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: FilledButton(
                  onPressed: _primary.isEmpty
                      ? null
                      : () => Navigator.pop(
                          context,
                          ExerciseMuscleMapping.manual(
                            primaryMuscles: _primary.toList(),
                            secondaryMuscles: _secondary.toList(),
                            tertiaryMuscles: _tertiary.toList(),
                          ),
                        ),
                  child: const Text('Kasları kaydet'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _muscleChips(Set<String> selected, List<Set<String>> otherRoles) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final group in _muscleGroups)
          FilterChip(
            label: Text(group.label),
            selected: selected.contains(group.id),
            onSelected: (value) {
              setState(() {
                if (value) {
                  selected.add(group.id);
                  for (final other in otherRoles) {
                    other.remove(group.id);
                  }
                } else {
                  selected.remove(group.id);
                }
              });
            },
          ),
      ],
    );
  }
}

String _labelsForMuscles(List<String> muscles) {
  return muscles.map(_muscleLabel).join(', ');
}

class _ExerciseMuscleDetails extends StatelessWidget {
  final String exerciseName;
  final ExerciseMuscleMapping mapping;
  final ExerciseMuscleCatalog catalog;

  const _ExerciseMuscleDetails({
    required this.exerciseName,
    required this.mapping,
    required this.catalog,
  });

  @override
  Widget build(BuildContext context) {
    final entry = mapping.catalogExerciseId == null
        ? null
        : catalog.byId[mapping.catalogExerciseId];
    final primary = entry?.primaryMuscles ?? mapping.primaryMuscles;
    final secondary = entry?.secondaryMuscles ?? mapping.secondaryMuscles;
    final tertiary = entry?.tertiaryMuscles ?? mapping.tertiaryMuscles;
    final theme = Theme.of(context);
    final highlights = <String, Color>{};
    for (final muscle in tertiary) {
      final region = _regionForMuscle(muscle);
      if (region != null) highlights[region] = theme.colorScheme.primary;
    }
    for (final muscle in secondary) {
      final region = _regionForMuscle(muscle);
      if (region != null) highlights[region] = theme.colorScheme.tertiary;
    }
    for (final muscle in primary) {
      final region = _regionForMuscle(muscle);
      if (region != null) highlights[region] = theme.colorScheme.error;
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Çalışan kaslar', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              entry == null
                  ? 'Özel eşleştirme • $exerciseName'
                  : '$exerciseName → ${entry.name}',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            MuscleBodyDiagram(highlights: highlights),
            const SizedBox(height: 12),
            _MuscleLegend(
              items: [
                (theme.colorScheme.error, 'Birincil'),
                (theme.colorScheme.tertiary, 'İkincil'),
                if (tertiary.isNotEmpty) (theme.colorScheme.primary, 'Üçüncül'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Birincil: ${_labelsForMuscles(primary)}',
              style: theme.textTheme.bodyMedium,
            ),
            if (secondary.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'İkincil: ${_labelsForMuscles(secondary)}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            if (tertiary.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Üçüncül: ${_labelsForMuscles(tertiary)}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            if (entry != null && entry.sources.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Veri kaynağı (uyarlanmıştır):\n'
                '${entry.sources.map((source) => source.attribution).toSet().join('\n')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Eşleştirmeyi düzenle'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WorkoutMuscleSummary extends StatelessWidget {
  final String title;
  final Map<String, double> scores;
  final int matchedSlots;
  final int unmatchedSlots;
  final int plannedSets;

  const _WorkoutMuscleSummary({
    required this.title,
    required this.scores,
    required this.matchedSlots,
    required this.unmatchedSlots,
    required this.plannedSets,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final highest = scores.values.fold<double>(0, (a, b) => a > b ? a : b);
    final colors = <String, Color>{
      for (final entry in scores.entries)
        entry.key: Color.lerp(
          const Color(0xFFFFC078),
          theme.colorScheme.error,
          highest == 0 ? 0 : (entry.value / highest).clamp(0.0, 1.0).toDouble(),
        )!,
    };
    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              '$matchedSlots eşleşen hareket • $plannedSets planlı set',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            MuscleBodyDiagram(highlights: colors),
            const SizedBox(height: 8),
            const _MuscleLegend(
              items: [
                (Color(0xFFFFC078), 'Daha az katkı'),
                (Color(0xFFE44848), 'Daha çok katkı'),
              ],
            ),
            const SizedBox(height: 12),
            if (sorted.isEmpty)
              const Text('Henüz eşleşmiş kas bilgisi yok.')
            else
              for (final item in sorted)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 8,
                    backgroundColor: colors[item.key],
                  ),
                  title: Text(_regionLabels[item.key] ?? item.key),
                  trailing: Text('${_formatScore(item.value)} set katkısı'),
                ),
            if (unmatchedSlots > 0) ...[
              const SizedBox(height: 8),
              Text(
                '$unmatchedSlots hareketin kas eşleştirmesi yok. '
                'Hareketler sekmesinden katalog eşleştirmesi yapabilir '
                'veya kasları kendin seçebilirsin.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              'Hesaplama: set başına birincil kas 1, ikincil kas 0,5, üçüncül '
              'kas 0,25 katkı. Planlanan setlere dayalı yaklaşık dağılımdır.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatScore(double score) {
  return score == score.roundToDouble()
      ? score.toStringAsFixed(0)
      : score.toStringAsFixed(1);
}

class MuscleBodyDiagram extends StatelessWidget {
  final Map<String, Color> highlights;

  const MuscleBodyDiagram({super.key, required this.highlights});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _MuscleBodySide(side: 'front', highlights: highlights),
        ),
        Expanded(
          child: _MuscleBodySide(side: 'back', highlights: highlights),
        ),
      ],
    );
  }
}

class _MuscleBodySide extends StatelessWidget {
  final String side;
  final Map<String, Color> highlights;

  const _MuscleBodySide({required this.side, required this.highlights});

  static final _templates = <String, Future<String>>{};

  Future<String> _loadSvg() {
    return _templates.putIfAbsent(
      side,
      () => rootBundle.loadString('assets/muscle_$side.svg'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(side == 'front' ? 'Ön' : 'Arka'),
        SizedBox(
          height: 280,
          child: FutureBuilder<String>(
            future: _loadSvg(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('Kas görseli yüklenemedi.'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              var svg = snapshot.data!;
              for (final region in _svgMuscleRegions) {
                final fill = _toHex(
                  highlights[region] ?? const Color(0xFF74757A),
                );
                svg = svg.replaceAll('{{$region}}', fill);
              }
              return SvgPicture.string(svg, fit: BoxFit.contain);
            },
          ),
        ),
      ],
    );
  }

  String _toHex(Color color) =>
      '#${color.toARGB32().toRadixString(16).substring(2)}';
}

class _MuscleLegend extends StatelessWidget {
  final List<(Color, String)> items;

  const _MuscleLegend({required this.items});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        for (final (color, label) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(label),
            ],
          ),
      ],
    );
  }
}
