import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about_licenses.dart';
import 'database.dart';
import 'excel_backup.dart';
import 'muscle_support.dart';
import 'progression.dart';
import 'tutorial/tutorial.dart';
import 'units.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerAssetLicenses();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ProviderScope(child: FitnessApp()));
}

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

const _fileAccessChannel = MethodChannel('fitness_tracker/file_access');
const _excelMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

class FitnessApp extends ConsumerWidget {
  const FitnessApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const seed = Color(0xFF64D3A8);
    final lightScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    );
    return TutorialHost(
      createStore: () => TutorialStore(
        hasProfiles: () async {
          final db = ref.read(databaseProvider);
          return (await (db.select(db.profiles)..limit(1)).get()).isNotEmpty;
        },
      ),
      child: MaterialApp(
        title: 'Fitness Tracker',
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: lightScheme,
          scaffoldBackgroundColor: const Color(0xFFF3F7F5),
          cardTheme: CardThemeData(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        darkTheme: ThemeData(
          useMaterial3: true,
          colorScheme: darkScheme,
          scaffoldBackgroundColor: const Color(0xFF111713),
          cardTheme: CardThemeData(
            elevation: 0,
            color: const Color(0xFF1A221E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: const Color(0xFF202A24),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        themeMode: ThemeMode.dark,
        home: const ProfileScreen(),
      ),
    );
  }
}

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profiller'),
        actions: [
          TextButton.icon(
            onPressed: () => _openAbout(context),
            icon: const Icon(Icons.info_outline),
            label: const Text('Hakkında'),
          ),
        ],
      ),
      body: StreamBuilder<List<Profile>>(
        stream: db.select(db.profiles).watch(),
        builder: (context, snapshot) {
          final profiles = snapshot.data ?? [];
          if (profiles.isEmpty) {
            return const Center(
              child: Text('Başlamak için bir profil oluşturun.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: profiles.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, index) {
              final profile = profiles[index];
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(profile.name.characters.first.toUpperCase()),
                  ),
                  title: Text(profile.name),
                  subtitle: Text(
                    'Oluşturuldu: ${DateFormat('d MMM y').format(profile.createdAt)}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (value) async {
                      if (value == 'rename') {
                        final name = await _prompt(
                          context,
                          'Profil adı',
                          profile.name,
                        );
                        if (name != null && name.trim().isNotEmpty) {
                          await (db.update(
                            db.profiles,
                          )..where((t) => t.id.equals(profile.id))).write(
                            ProfilesCompanion(name: Value(name.trim())),
                          );
                        }
                      } else if (value == 'delete') {
                        final confirmed = await _confirm(
                          context,
                          '${profile.name} profili silinsin mi? Tüm veriler kaybolur.',
                        );
                        if (confirmed) {
                          await (db.delete(
                            db.profiles,
                          )..where((t) => t.id.equals(profile.id))).go();
                        }
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'rename',
                        child: Text('Adı değiştir'),
                      ),
                      PopupMenuItem(value: 'delete', child: Text('Sil')),
                    ],
                  ),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => HomeScreen(profile: profile),
                      ),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: TutorialTarget(
        id: 'profiles.create',
        child: FloatingActionButton.extended(
          onPressed: () async {
            final name = await _prompt(context, 'Yeni profil');
            if (name != null && name.trim().isNotEmpty) {
              await db.createProfile(name.trim());
            }
          },
          icon: const Icon(Icons.person_add),
          label: const Text('Profil oluştur'),
        ),
      ),
    );
  }
}

class HomeScreen extends ConsumerStatefulWidget {
  final Profile profile;
  const HomeScreen({super.key, required this.profile});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  int tab = 0;
  late Profile profile = widget.profile;

  Future<void> _openSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => SettingsScreen(profile: profile)),
    );
    final db = ref.read(databaseProvider);
    final updated = await (db.select(
      db.profiles,
    )..where((item) => item.id.equals(profile.id))).getSingle();
    if (mounted) setState(() => profile = updated);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      ExercisesPage(profile: profile),
      WorkoutsPage(profile: profile),
      HistoryPage(profile: profile),
      BackupPage(profile: profile),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(profile.name),
        actions: [
          TutorialTarget(
            id: 'home.settings',
            child: IconButton(
              tooltip: 'Ayarlar',
              icon: const Icon(Icons.settings),
              onPressed: _openSettings,
            ),
          ),
          IconButton(
            tooltip: 'Profili değiştir',
            icon: const Icon(Icons.switch_account),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: pages[tab],
      bottomNavigationBar: TutorialTarget(
        id: 'home.navigation',
        child: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (value) => setState(() => tab = value),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.sports_gymnastics),
              label: 'Hareketler',
            ),
            NavigationDestination(
              icon: Icon(Icons.fitness_center),
              label: 'Workoutlar',
            ),
            NavigationDestination(icon: Icon(Icons.history), label: 'Geçmiş'),
            NavigationDestination(icon: Icon(Icons.backup), label: 'Yedek'),
          ],
        ),
      ),
    );
  }
}

void _openAbout(BuildContext context) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
  );
}

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<PackageInfo> _packageInfo;

  @override
  void initState() {
    super.initState();
    _packageInfo = PackageInfo.fromPlatform();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Hakkında')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // CircleAvatar(
                //   radius: 54,
                //   backgroundColor: colors.primaryContainer,
                //   child: ClipOval(
                //     child: Image.asset(
                //       'assets/fitness_logo.png',
                //       width: 92,
                //       height: 92,
                //       fit: BoxFit.contain,
                //     ),
                //   ),
                // ),
                Image.asset(
                  'assets/fitness_logo.png',
                  width: 92,
                  height: 92,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 20),
                Text(
                  'Fitness Tracker',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                FutureBuilder<PackageInfo>(
                  future: _packageInfo,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Text('Sürüm bilgisi alınamadı.');
                    }
                    if (!snapshot.hasData) {
                      return const SizedBox(height: 20);
                    }
                    return Text(
                      'V${snapshot.data!.version}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Antrenmanlarını planla, gelişimini takip et ve yedeklerini güvenle sakla.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 28),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.favorite,
                          color: Colors.pinkAccent,
                          size: 32,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Projeyi destekle',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'İstersen GitHub Sponsors üzerinden tek seferlik veya aylık bağış yaparak projeyi destekleyebilirsin.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _openSponsors(context),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('GitHub Sponsors’ta destek ol'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _openGithubProject(context),
                            icon: const Icon(Icons.open_in_new),
                            label: const Text('GitHub projesini görüntüle'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const LicensesCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openSponsors(BuildContext context) async {
  try {
    final opened = await launchUrl(
      Uri.parse('https://github.com/sponsors/kyavuz'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError('GitHub Sponsors bağlantısı açılamadı.');
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Bağlantı açılamadı: $error')));
  }
}

Future<void> _openGithubProject(BuildContext context) async {
  try {
    final opened = await launchUrl(
      Uri.parse('https://github.com/kyavuz/fitness_tracker'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) throw StateError('GitHub proje bağlantısı açılamadı.');
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Bağlantı açılamadı: $error')));
  }
}

class ExercisesPage extends ConsumerWidget {
  final Profile profile;
  const ExercisesPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final query = db.select(db.exercises)
      ..where((e) => e.profileId.equals(profile.id));

    return Scaffold(
      body: StreamBuilder<List<Exercise>>(
        stream: query.watch(),
        builder: (context, snapshot) {
          final exercises = snapshot.data ?? [];
          if (exercises.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Henüz hareket tanımlanmamış.\nAşağıdaki "Hareket" butonuyla ekleyebilirsin.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: exercises.length,
            itemBuilder: (_, index) {
              final exercise = exercises[index];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.sports_gymnastics),
                  ),
                  title: Text(exercise.name),
                  subtitle: FutureBuilder<ExerciseRule?>(
                    future: db.ruleForExercise(exercise.id),
                    builder: (_, ruleSnapshot) {
                      final rule = ruleSnapshot.data;
                      if (rule == null) {
                        return const Text('Kurallar tanımlanmadı');
                      }
                      return Text(
                        '${rule.setCount} set • ${rule.minReps}-${rule.maxReps} tekrar • ${WeightUnit.parse(profile.weightUnit).formatWithUnit(rule.startingWeight)}',
                      );
                    },
                  ),
                  trailing: TutorialTarget(
                    id: 'exercises.menu',
                    enabled: index == 0,
                    child: PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'edit') {
                          await _editProfileExercise(
                            context,
                            db,
                            profile,
                            exercise,
                          );
                        } else if (value == 'muscles') {
                          await showExerciseMuscles(context, db, exercise);
                        } else if (value == 'delete') {
                          final confirmed = await _confirm(
                            context,
                            '${exercise.name} hareketi silinsin mi? İlişkili workout kayıtlarından kaldırılır.',
                          );
                          if (confirmed) {
                            await (db.delete(
                              db.exercises,
                            )..where((e) => e.id.equals(exercise.id))).go();
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'muscles',
                          child: Text('Kas grupları'),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: Text('Kuralları düzenle'),
                        ),
                        PopupMenuItem(value: 'delete', child: Text('Sil')),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: TutorialTarget(
        id: 'exercises.add',
        child: FloatingActionButton.extended(
          onPressed: () async {
            final selection = await showExerciseNamePicker(context);
            if (selection == null || !context.mounted) return;
            final name = selection.name.trim();
            final candidates = await (db.select(
              db.exercises,
            )..where((e) => e.profileId.equals(profile.id))).get();
            Exercise? existing;
            for (final candidate in candidates) {
              if (candidate.name == name) {
                existing = candidate;
                break;
              }
            }
            if (existing != null) {
              final entry = selection.catalogEntry;
              if (entry != null) {
                await db.setExerciseMuscleMapping(
                  exerciseId: existing.id,
                  muscleMappingJson: ExerciseMuscleMapping.catalog(
                    entry.id,
                  ).toJson(),
                );
              }
              if (!context.mounted) return;
              await _editProfileExercise(context, db, profile, existing);
              return;
            }
            final id = await db.createExercise(profile.id, name);
            final entry = selection.catalogEntry;
            if (entry != null) {
              await db.setExerciseMuscleMapping(
                exerciseId: id,
                muscleMappingJson: ExerciseMuscleMapping.catalog(
                  entry.id,
                ).toJson(),
              );
            }
            if (!context.mounted) return;
            final exercise = await (db.select(
              db.exercises,
            )..where((e) => e.id.equals(id))).getSingle();
            if (!context.mounted) return;
            await _editProfileExercise(context, db, profile, exercise);
          },
          icon: const Icon(Icons.add),
          label: const Text('Hareket'),
        ),
      ),
    );
  }
}

Future<void> _editProfileExercise(
  BuildContext context,
  AppDatabase db,
  Profile profile,
  Exercise exercise,
) async {
  final existing = await db.ruleForExercise(exercise.id);
  if (!context.mounted) return;
  final values = await showDialog<Map<String, double>>(
    context: context,
    builder: (_) => _RuleDialog(
      exerciseName: exercise.name,
      unit: WeightUnit.parse(profile.weightUnit),
      existing: existing,
    ),
  );
  if (values == null) return;
  await db.saveRule(
    exerciseId: exercise.id,
    setCount: values['setCount']!.round(),
    minReps: values['minReps']!.round(),
    maxReps: values['maxReps']!.round(),
    startingWeight: values['startingWeight']!,
    increaseWeight: values['increaseWeight']!,
    decreaseWeight: values['decreaseWeight']!,
  );
}

int _sessionWorkoutWeek(Profile profile, Session session) {
  final snapshot = jsonDecode(session.snapshotJson) as Map<String, dynamic>;
  final storedWeek = snapshot['workoutWeek'];
  if (storedWeek is num && storedWeek > 0) return storedWeek.toInt();
  return weekNumber(profile.createdAt, session.startedAt);
}

int _activeWorkoutWeekNumber(
  Profile profile,
  List<Workout> workouts,
  List<Session> sessions,
) {
  final currentWeek = sessions.isEmpty
      ? weekNumber(profile.createdAt, DateTime.now())
      : sessions
            .map((session) => _sessionWorkoutWeek(profile, session))
            .reduce((a, b) => a > b ? a : b);
  if (workouts.isEmpty) return currentWeek;
  final workoutIds = workouts.map((workout) => workout.id).toSet();
  final completed = sessions
      .where(
        (session) =>
            session.completedAt != null &&
            _sessionWorkoutWeek(profile, session) == currentWeek &&
            workoutIds.contains(session.workoutId),
      )
      .map((session) => session.workoutId)
      .toSet();
  return completed.length == workoutIds.length ? currentWeek + 1 : currentWeek;
}

class WorkoutsPage extends ConsumerWidget {
  final Profile profile;
  const WorkoutsPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    return StreamBuilder<List<Workout>>(
      stream: (db.select(
        db.workouts,
      )..where((w) => w.profileId.equals(profile.id))).watch(),
      builder: (context, workoutSnapshot) {
        final workouts = workoutSnapshot.data ?? [];
        final sessionQuery = db.select(db.sessions)
          ..where((s) => s.profileId.equals(profile.id));
        return StreamBuilder<List<Session>>(
          stream: sessionQuery.watch(),
          builder: (context, sessionSnapshot) {
            final sessions = sessionSnapshot.data ?? [];
            final completedSessions = sessions
                .where((session) => session.completedAt != null)
                .toList();
            final weekNumber = _activeWorkoutWeekNumber(
              profile,
              workouts,
              sessions,
            );
            final completedIds = completedSessions
                .where(
                  (session) =>
                      _sessionWorkoutWeek(profile, session) == weekNumber,
                )
                .map((session) => session.workoutId)
                .toSet();
            return Scaffold(
              body: workouts.isEmpty
                  ? const Center(
                      child: Text('Henüz workout yok. İlk workoutunu oluştur.'),
                    )
                  : Column(
                      children: [
                        TutorialTarget(
                          id: 'workouts.week',
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Hafta $weekNumber',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ),
                                Text(
                                  '${completedIds.where((id) => workouts.any((w) => w.id == id)).length}/${workouts.length} tamamlandı',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                TutorialTarget(
                                  id: 'workouts.muscles',
                                  child: IconButton(
                                    tooltip: 'Tüm programın kas dağılımı',
                                    onPressed: () => showWorkoutMuscleSummary(
                                      context,
                                      db,
                                      profile.id,
                                    ),
                                    icon: const Icon(Icons.accessibility_new),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.all(12),
                            itemCount: workouts.length,
                            itemBuilder: (_, i) {
                              final completed = completedIds.contains(
                                workouts[i].id,
                              );
                              final statusColor = completed
                                  ? Colors.green
                                  : Colors.redAccent;
                              return TutorialTarget(
                                id: 'workouts.item',
                                enabled: i == 0,
                                child: Card(
                                  color: statusColor.withValues(alpha: 0.12),
                                  child: ListTile(
                                    leading: CircleAvatar(
                                      backgroundColor: statusColor,
                                      foregroundColor: Colors.white,
                                      child: Icon(
                                        completed ? Icons.check : Icons.close,
                                      ),
                                    ),
                                    title: Text(workouts[i].name),
                                    subtitle: Text(
                                      completed
                                          ? 'Bu hafta tamamlandı'
                                          : 'Bu hafta bekliyor',
                                    ),
                                    trailing: PopupMenuButton<String>(
                                      onSelected: (value) async {
                                        if (value == 'delete') {
                                          final confirmed = await _confirm(
                                            context,
                                            '${workouts[i].name} workoutu silinsin mi?',
                                          );
                                          if (confirmed) {
                                            await (db.delete(db.workouts)
                                                  ..where(
                                                    (w) => w.id.equals(
                                                      workouts[i].id,
                                                    ),
                                                  ))
                                                .go();
                                          }
                                        } else if (value == 'clear') {
                                          final confirmed = await _confirm(
                                            context,
                                            '${workouts[i].name} içindeki tüm hareketler çıkarılsın mı? Workout ve geçmiş oturumlar korunur.',
                                          );
                                          if (confirmed) {
                                            await db.clearWorkout(
                                              workouts[i].id,
                                            );
                                          }
                                        }
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: 'clear',
                                          child: Text('İçeriğini temizle'),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text('Sil'),
                                        ),
                                      ],
                                    ),
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => WorkoutDetailPage(
                                          profile: profile,
                                          workout: workouts[i],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
              floatingActionButton: TutorialTarget(
                id: 'workouts.add',
                child: FloatingActionButton(
                  onPressed: () async {
                    final name = await _prompt(context, 'Workout adı');
                    if (name != null && name.trim().isNotEmpty) {
                      await db.createWorkout(profile.id, name.trim());
                    }
                  },
                  child: const Icon(Icons.add),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class WorkoutDetailPage extends ConsumerStatefulWidget {
  final Profile profile;
  final Workout workout;
  const WorkoutDetailPage({
    super.key,
    required this.profile,
    required this.workout,
  });

  @override
  ConsumerState<WorkoutDetailPage> createState() => _WorkoutDetailPageState();
}

class _WorkoutDetailPageState extends ConsumerState<WorkoutDetailPage> {
  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final links = (db.select(db.workoutExercises)
      ..where((w) => w.workoutId.equals(widget.workout.id)));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.workout.name),
        actions: [
          IconButton(
            tooltip: 'Workout kas dağılımı',
            onPressed: () => showWorkoutMuscleSummary(
              context,
              db,
              widget.profile.id,
              workoutId: widget.workout.id,
            ),
            icon: const Icon(Icons.accessibility_new),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: StreamBuilder<List<WorkoutExercise>>(
              stream: links.watch(),
              builder: (context, snapshot) => TutorialTarget(
                id: 'detail.start',
                enabled: snapshot.data?.isNotEmpty ?? false,
                child: FilledButton.icon(
                  onPressed: () => _startWorkout(db),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Başlat'),
                ),
              ),
            ),
          ),
        ],
      ),
      body: StreamBuilder<List<WorkoutExercise>>(
        stream: links.watch(),
        builder: (context, snapshot) {
          final items = snapshot.data ?? [];
          return Column(
            children: [
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('Bu workoutta hareket yok'))
                    : ReorderableListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length,
                        onReorder: (oldIndex, newIndex) async {},
                        itemBuilder: (_, i) {
                          final link = items[i];
                          return FutureBuilder<Exercise?>(
                            key: ValueKey(link.id),
                            future:
                                (db.select(db.exercises)..where(
                                      (e) => e.id.equals(link.exerciseId),
                                    ))
                                    .getSingleOrNull(),
                            builder: (_, exerciseSnapshot) {
                              final exercise = exerciseSnapshot.data;
                              if (exercise == null)
                                return const SizedBox.shrink(
                                  key: ValueKey('empty'),
                                );
                              return Card(
                                key: ValueKey(link.id),
                                child: ListTile(
                                  title: Text(exercise.name),
                                  subtitle: FutureBuilder<ExerciseRule?>(
                                    future: db.ruleForExercise(exercise.id),
                                    builder: (_, ruleSnapshot) {
                                      final rule = ruleSnapshot.data;
                                      if (rule == null) {
                                        return const Text(
                                          'Kurallar tanımlanmadı',
                                        );
                                      }
                                      return FutureBuilder<double>(
                                        future: db.calculatedWeightFor(
                                          exercise.id,
                                        ),
                                        builder: (_, weightSnapshot) {
                                          final weight =
                                              weightSnapshot.data ??
                                              rule.startingWeight;
                                          return Text(
                                            '${rule.setCount} set • ${rule.minReps}-${rule.maxReps} tekrar • Hesaplanan: ${WeightUnit.parse(widget.profile.weightUnit).formatWithUnit(weight)}',
                                          );
                                        },
                                      );
                                    },
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Kas grupları',
                                        onPressed: () => showExerciseMuscles(
                                          context,
                                          db,
                                          exercise,
                                        ),
                                        icon: const Icon(
                                          Icons.accessibility_new,
                                        ),
                                      ),
                                      TutorialTarget(
                                        id: 'detail.menu',
                                        enabled: i == 0,
                                        child: PopupMenuButton<String>(
                                          onSelected: (value) async {
                                            if (value == 'edit') {
                                              await _editRule(
                                                context,
                                                db,
                                                exercise,
                                              );
                                            } else if (value == 'remove') {
                                              final confirmed = await _confirm(
                                                context,
                                                '${exercise.name} bu workouttan çıkarılsın mı?',
                                              );
                                              if (confirmed) {
                                                await (db.delete(
                                                      db.workoutExercises,
                                                    )..where(
                                                      (l) =>
                                                          l.id.equals(link.id),
                                                    ))
                                                    .go();
                                              }
                                            }
                                          },
                                          itemBuilder: (_) => const [
                                            PopupMenuItem(
                                              value: 'edit',
                                              child: Text('Kuralları düzenle'),
                                            ),
                                            PopupMenuItem(
                                              value: 'remove',
                                              child: Text('Workouttan çıkar'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: TutorialTarget(
                  id: 'detail.add',
                  child: FilledButton.icon(
                    onPressed: () async {
                      final linked =
                          await (db.select(db.workoutExercises)..where(
                                (link) =>
                                    link.workoutId.equals(widget.workout.id),
                              ))
                              .get();
                      final linkedIds = linked
                          .map((link) => link.exerciseId)
                          .toSet();
                      final candidates =
                          await (db.select(db.exercises)..where(
                                (exercise) => exercise.profileId.equals(
                                  widget.profile.id,
                                ),
                              ))
                              .get();
                      final available = candidates
                          .where((exercise) => !linkedIds.contains(exercise.id))
                          .toList();
                      if (available.isEmpty) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Eklenebilecek yeni hareket yok. Önce Hareketler sekmesinden hareket tanımlayın.',
                            ),
                          ),
                        );
                        return;
                      }
                      if (!context.mounted) return;
                      final exercise = await showModalBottomSheet<Exercise>(
                        context: context,
                        showDragHandle: true,
                        builder: (_) => SafeArea(
                          child: ListView(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  4,
                                  12,
                                  8,
                                ),
                                child: Text(
                                  'Hareket seç',
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              for (final candidate in available)
                                Card(
                                  child: ListTile(
                                    leading: const Icon(
                                      Icons.sports_gymnastics,
                                    ),
                                    title: Text(candidate.name),
                                    trailing: const Icon(
                                      Icons.add_circle_outline,
                                    ),
                                    onTap: () =>
                                        Navigator.pop(context, candidate),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                      if (exercise == null) return;
                      await db.addExerciseToWorkout(
                        widget.workout.id,
                        exercise.id,
                      );
                      if (!context.mounted) return;
                      await _editRule(context, db, exercise);
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('Hareket ekle'),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _startWorkout(AppDatabase db) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final unfinished = await db.unfinishedSessionForWorkout(
        profileId: widget.profile.id,
        workoutId: widget.workout.id,
      );
      var resumeSession = false;
      if (unfinished != null) {
        if (!mounted) return;
        final choice = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Yarım kalan antrenman bulundu'),
            content: const Text(
              'Bu workoutta daha önce başladığın bir oturum var. Kaldığın yerden devam edebilir veya kayıtlı ilerlemeyi silip sıfırdan başlayabilirsin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'cancel'),
                child: const Text('İptal'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'discard'),
                child: const Text('Sıfırdan başlat'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, 'resume'),
                child: const Text('Devam et'),
              ),
            ],
          ),
        );
        if (choice == null || choice == 'cancel' || !mounted) return;
        if (choice == 'discard') {
          await db.discardWorkoutSession(unfinished.id);
        } else {
          resumeSession = true;
        }
      }

      final sessionId = unfinished != null && resumeSession
          ? unfinished.id
          : await db.createWorkoutSession(
              profileId: widget.profile.id,
              workoutId: widget.workout.id,
            );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SessionPage(
            profile: widget.profile,
            workout: widget.workout,
            sessionId: sessionId,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Antrenman başlatılamadı: $error')),
      );
    }
  }

  Future<void> _editRule(
    BuildContext context,
    AppDatabase db,
    Exercise exercise,
  ) async {
    final existing = await db.ruleForExercise(exercise.id);
    final values = await showDialog<Map<String, double>>(
      context: context,
      builder: (_) => _RuleDialog(
        exerciseName: exercise.name,
        unit: WeightUnit.parse(widget.profile.weightUnit),
        existing: existing,
      ),
    );
    if (values == null) return;
    await db.saveRule(
      exerciseId: exercise.id,
      setCount: values['setCount']!.round(),
      minReps: values['minReps']!.round(),
      maxReps: values['maxReps']!.round(),
      startingWeight: values['startingWeight']!,
      increaseWeight: values['increaseWeight']!,
      decreaseWeight: values['decreaseWeight']!,
    );
  }
}

class _RuleDialog extends StatefulWidget {
  final String exerciseName;
  final WeightUnit unit;
  final ExerciseRule? existing;
  const _RuleDialog({
    required this.exerciseName,
    required this.unit,
    this.existing,
  });

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  late final TextEditingController sets;
  late final TextEditingController min;
  late final TextEditingController max;
  late final TextEditingController start;
  late final TextEditingController increase;
  late final TextEditingController decrease;

  @override
  void initState() {
    super.initState();
    sets = TextEditingController(text: '${widget.existing?.setCount ?? 3}');
    min = TextEditingController(text: '${widget.existing?.minReps ?? 8}');
    max = TextEditingController(text: '${widget.existing?.maxReps ?? 12}');
    start = TextEditingController(
      text: _initial(widget.existing?.startingWeight, 0),
    );
    increase = TextEditingController(
      text: _initial(widget.existing?.increaseWeight, widget.unit.defaultStep),
    );
    decrease = TextEditingController(
      text: _initial(widget.existing?.decreaseWeight, widget.unit.defaultStep),
    );
  }

  String _initial(double? storedKg, double fallback) =>
      storedKg == null ? formatNumber(fallback) : widget.unit.format(storedKg);

  double _weight(
    TextEditingController controller,
    double? storedKg,
    double fallback,
  ) {
    // An untouched field keeps the exact stored value.
    if (storedKg != null && controller.text == widget.unit.format(storedKg)) {
      return storedKg;
    }
    return widget.unit.toKg(parseNumber(controller.text) ?? fallback);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.exerciseName),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Setlerin ortalama tekrarı maksimuma ulaşırsa ağırlık artar, minimumun altında kalırsa azalır, arada kalırsa aynı kalır. Boş set 0 sayılır; hiç tekrar girilmezse ağırlık değişmez.',
              ),
            ),
            _field(sets, 'Set sayısı'),
            _field(min, 'Minimum tekrar'),
            _field(max, 'Maksimum tekrar'),
            _field(start, 'Başlangıç ağırlığı (${widget.unit.label})'),
            _field(increase, 'Artış miktarı (${widget.unit.label})'),
            _field(decrease, 'Azalış miktarı (${widget.unit.label})'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {
            'setCount': parseNumber(sets.text) ?? 3,
            'minReps': parseNumber(min.text) ?? 8,
            'maxReps': parseNumber(max.text) ?? 12,
            'startingWeight': _weight(
              start,
              widget.existing?.startingWeight,
              0,
            ),
            'increaseWeight': _weight(
              increase,
              widget.existing?.increaseWeight,
              widget.unit.defaultStep,
            ),
            'decreaseWeight': _weight(
              decrease,
              widget.existing?.decreaseWeight,
              widget.unit.defaultStep,
            ),
          }),
          child: const Text('Kaydet'),
        ),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

class SessionPage extends ConsumerStatefulWidget {
  final Profile profile;
  final Workout workout;
  final int sessionId;
  const SessionPage({
    super.key,
    required this.profile,
    required this.workout,
    required this.sessionId,
  });

  @override
  ConsumerState<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends ConsumerState<SessionPage>
    with WidgetsBindingObserver {
  final Map<String, TextEditingController> reps = {};
  final Map<String, TextEditingController> weights = {};

  /// The kilograms behind each weight field, so switching units never drifts.
  final Map<String, double?> weightsKg = {};

  /// Exercises whose fields are temporarily typed in the other unit.
  final Set<int> otherUnitExercises = {};
  late Future<Map<int, ExerciseLastPerformance>> _previousPerformances;
  Future<void> _pendingSave = Future<void>.value();
  Object? _lastSaveError;
  bool saving = false;
  bool allowPop = false;
  bool showingExitDialog = false;

  WeightUnit get _unit => WeightUnit.parse(widget.profile.weightUnit);

  WeightUnit _inputUnit(int exerciseId) =>
      otherUnitExercises.contains(exerciseId) ? _unit.other : _unit;

  void _toggleInputUnit(int exerciseId) {
    setState(() {
      if (!otherUnitExercises.remove(exerciseId)) {
        otherUnitExercises.add(exerciseId);
      }
      final unit = _inputUnit(exerciseId);
      for (final entry in weights.entries) {
        if (!entry.key.startsWith('$exerciseId-')) continue;
        final kg = weightsKg[entry.key];
        entry.value.text = kg == null ? '' : unit.format(kg);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _previousPerformances = _loadPreviousPerformances();
  }

  Future<Map<int, ExerciseLastPerformance>> _loadPreviousPerformances() async {
    final db = ref.read(databaseProvider);
    final links = await (db.select(
      db.workoutExercises,
    )..where((link) => link.workoutId.equals(widget.workout.id))).get();
    return db.latestExercisePerformances(
      profileId: widget.profile.id,
      exerciseIds: links.map((link) => link.exerciseId).toSet(),
      excludedSessionId: widget.sessionId,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      await _pendingSave;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in [...reps.values, ...weights.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final db = ref.watch(databaseProvider);
    final linksQuery = db.select(db.workoutExercises)
      ..where((l) => l.workoutId.equals(widget.workout.id));
    return PopScope(
      canPop: allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeaveSession();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.workout.name),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: _confirmLeaveSession,
          ),
        ),
        body: StreamBuilder<List<WorkoutExercise>>(
          stream: linksQuery.watch(),
          builder: (context, snapshot) {
            final links = snapshot.data ?? [];
            if (links.isEmpty)
              return const Center(
                child: Text('Önce workouta hareket ekleyin.'),
              );
            return FutureBuilder<Map<int, ExerciseLastPerformance>>(
              future: _previousPerformances,
              builder: (context, performanceSnapshot) {
                if (performanceSnapshot.hasError) {
                  return Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text('Son kayıtlar yüklenemedi.'),
                            ),
                            TextButton(
                              onPressed: () => setState(
                                () => _previousPerformances =
                                    _loadPreviousPerformances(),
                              ),
                              child: const Text('Yeniden dene'),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: _sessionExerciseList(db, links, const {}),
                      ),
                    ],
                  );
                }
                if (!performanceSnapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return _sessionExerciseList(
                  db,
                  links,
                  performanceSnapshot.data!,
                );
              },
            );
          },
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              height: 52,
              child: TutorialTarget(
                id: 'session.finish',
                child: FilledButton.icon(
                  onPressed: saving ? null : () => _finish(db),
                  icon: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(
                    saving ? 'Kaydediliyor...' : 'Antrenmanı tamamla',
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sessionExerciseList(
    AppDatabase db,
    List<WorkoutExercise> links,
    Map<int, ExerciseLastPerformance> previousPerformances,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      itemCount: links.length,
      itemBuilder: (_, index) => FutureBuilder<Exercise?>(
        future:
            (db.select(db.exercises)
                  ..where((e) => e.id.equals(links[index].exerciseId)))
                .getSingleOrNull(),
        builder: (_, exerciseSnapshot) {
          final exercise = exerciseSnapshot.data;
          if (exercise == null) return const SizedBox.shrink();
          return _exerciseCard(
            db,
            exercise,
            previousPerformances[exercise.id],
            showTutorial: index == 0,
          );
        },
      ),
    );
  }

  void _queueSetSave(AppDatabase db, int exerciseId, int setIndex) {
    final key = '$exerciseId-$setIndex';
    final repsValue = int.tryParse(reps[key]?.text ?? '');
    final weightValue = weightsKg[key];
    final repsText = reps[key]?.text ?? '';
    // Saved input is always in the profile's unit, whatever was typed in.
    final weightText = weightValue == null ? '' : _unit.format(weightValue);
    _pendingSave = _pendingSave
        .then((_) {
          _lastSaveError = null;
          return db.updateSessionSet(
            sessionId: widget.sessionId,
            exerciseId: exerciseId,
            setIndex: setIndex,
            reps: repsValue,
            performedWeight: weightValue,
            repsText: repsText,
            weightText: weightText,
          );
        })
        .catchError((Object error) {
          _lastSaveError = error;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Set otomatik kaydedilemedi: $error')),
            );
          }
        });
  }

  Future<void> _confirmLeaveSession() async {
    if (showingExitDialog) return;
    showingExitDialog = true;
    await _pendingSave;
    if (!mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Antrenmandan çıkılsın mı?'),
        content: const Text(
          'Setlerin otomatik kaydediliyor. İstersen daha sonra bu antrenmana kaldığın yerden devam edebilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'stay'),
            child: const Text('Antrenmana dön'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, 'save'),
            child: const Text('Kaydedip çık'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'discard'),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Kaydetmeden çık'),
          ),
        ],
      ),
    );
    showingExitDialog = false;
    if (!mounted || (action != 'save' && action != 'discard')) return;
    if (action == 'discard') {
      try {
        await ref
            .read(databaseProvider)
            .discardWorkoutSession(widget.sessionId);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Antrenman silinemedi: $error')),
          );
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() => allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Widget _exerciseCard(
    AppDatabase db,
    Exercise exercise,
    ExerciseLastPerformance? previousPerformance, {
    required bool showTutorial,
  }) {
    return FutureBuilder<ExerciseRule?>(
      future: db.ruleForExercise(exercise.id),
      builder: (context, snapshot) {
        final rule = snapshot.data;
        final setCount = rule?.setCount ?? 3;
        final minReps = rule?.minReps ?? 8;
        final maxReps = rule?.maxReps ?? 12;
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exercise.name,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (previousPerformance != null)
                            Text(
                              'Son kayıt: ${DateFormat('d MMM').format(previousPerformance.performedAt)}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Kas gruplarını görüntüle',
                      onPressed: () =>
                          showExerciseMuscles(context, db, exercise),
                      icon: const Icon(Icons.accessibility_new),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        rule == null ? 'Kural yok' : '$minReps-$maxReps tekrar',
                        style: TextStyle(
                          color: Theme.of(
                            context,
                          ).colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                StreamBuilder<String?>(
                  stream: db.watchSessionExerciseComment(
                    sessionId: widget.sessionId,
                    exerciseId: exercise.id,
                  ),
                  builder: (context, noteSnapshot) {
                    final comment = noteSnapshot.data ?? '';
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () => _editSessionExerciseComment(
                                context,
                                db,
                                sessionId: widget.sessionId,
                                exerciseId: exercise.id,
                                initialComment: comment,
                              ),
                              icon: const Icon(
                                Icons.comment_outlined,
                                size: 18,
                              ),
                              label: Text(
                                comment.isEmpty
                                    ? 'Yorum ekle'
                                    : 'Yorumu düzenle',
                              ),
                            ),
                            const Spacer(),
                            TutorialTarget(
                              id: 'session.unit',
                              enabled: showTutorial,
                              child: ActionChip(
                                tooltip: 'Ağırlık birimini değiştir',
                                avatar: const Icon(Icons.swap_horiz, size: 18),
                                label: Text(
                                  '${_unit.label} ⇄ ${_unit.other.label}',
                                ),
                                onPressed: () => _toggleInputUnit(exercise.id),
                              ),
                            ),
                          ],
                        ),
                        if (comment.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(comment),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
                for (var setIndex = 0; setIndex < setCount; setIndex++)
                  FutureBuilder<SetLog?>(
                    future: db.setLogForSession(
                      sessionId: widget.sessionId,
                      exerciseId: exercise.id,
                      setIndex: setIndex,
                    ),
                    builder: (_, weightSnapshot) {
                      final key = '${exercise.id}-$setIndex';
                      if (weightSnapshot.connectionState !=
                              ConnectionState.done &&
                          weightSnapshot.data == null) {
                        return const SizedBox(
                          height: 50,
                          child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      }
                      if (weightSnapshot.hasError) {
                        return Text('Set yüklenemedi: ${weightSnapshot.error}');
                      }
                      final draftSet = weightSnapshot.data;
                      final savedInput = draftSet == null
                          ? <String, dynamic>{}
                          : jsonDecode(draftSet.ruleSnapshotJson)
                                as Map<String, dynamic>;
                      final calculated =
                          draftSet?.calculatedWeight ??
                          rule?.startingWeight ??
                          0;
                      final inputUnit = _inputUnit(exercise.id);
                      weights.putIfAbsent(key, () {
                        // An empty saved input means the user cleared it.
                        final kg = savedInput['inputWeight'] == ''
                            ? null
                            : draftSet?.performedWeight ?? calculated;
                        weightsKg[key] = kg;
                        return TextEditingController(
                          text: kg == null ? '' : inputUnit.format(kg),
                        );
                      });
                      reps.putIfAbsent(
                        key,
                        () => TextEditingController(
                          text:
                              savedInput['inputReps'] as String? ??
                              draftSet?.reps?.toString() ??
                              '',
                        ),
                      );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${setIndex + 1}',
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TutorialTarget(
                                  id: 'session.reps',
                                  enabled: showTutorial && setIndex == 0,
                                  child: TextField(
                                    controller: reps[key],
                                    textAlign: TextAlign.center,
                                    keyboardType: TextInputType.number,
                                    onChanged: (_) => _queueSetSave(
                                      db,
                                      exercise.id,
                                      setIndex,
                                    ),
                                    decoration: InputDecoration(
                                      labelText: 'Tekrar',
                                      // A blank helper keeps both fields level.
                                      helperText: previousPerformance == null
                                          ? ' '
                                          : 'Son: ${previousPerformance.repsBySet[setIndex] ?? '—'} tekrar',
                                      helperStyle: TextStyle(fontSize: 10),
                                      helperMaxLines: 1,
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 12,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TutorialTarget(
                                  id: 'session.weight',
                                  enabled: showTutorial && setIndex == 0,
                                  child: ValueListenableBuilder(
                                    valueListenable: weights[key]!,
                                    builder: (context, _, _) {
                                      final kg = weightsKg[key];
                                      return TextField(
                                        controller: weights[key],
                                        textAlign: TextAlign.center,
                                        onChanged: (text) {
                                          final value = parseNumber(text);
                                          weightsKg[key] = value == null
                                              ? null
                                              : inputUnit.toKg(value);
                                          _queueSetSave(
                                            db,
                                            exercise.id,
                                            setIndex,
                                          );
                                        },
                                        keyboardType:
                                            const TextInputType.numberWithOptions(
                                              decimal: true,
                                            ),
                                        decoration: InputDecoration(
                                          labelText:
                                              'Ağırlık ${inputUnit.label}',
                                          helperText: kg == null
                                              ? ' '
                                              : '≈ ${inputUnit.other.formatWithUnit(kg)}',
                                          helperStyle: const TextStyle(
                                            fontSize: 10,
                                          ),
                                          helperMaxLines: 1,
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 12,
                                              ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 58,
                                child: TutorialTarget(
                                  id: 'session.suggestion',
                                  enabled: showTutorial && setIndex == 0,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Text(
                                        'Öneri',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                      Text(
                                        inputUnit.format(calculated),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _finish(AppDatabase db) async {
    setState(() => saving = true);
    try {
      await _pendingSave;
      if (_lastSaveError != null) {
        throw StateError(
          'Son set değişiklikleri kaydedilemedi: $_lastSaveError',
        );
      }
      await db.completeWorkoutSession(widget.sessionId);
      if (!mounted) return;
      await _exportProfile(db, widget.profile, context, true);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Antrenman kaydedildi')));
      setState(() => allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Kayıt hatası: $error')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}

class HistoryPage extends ConsumerWidget {
  final Profile profile;
  const HistoryPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final query = db.select(db.sessions)
      ..where((s) => s.profileId.equals(profile.id));
    return StreamBuilder<List<Session>>(
      stream: query.watch(),
      builder: (context, snapshot) {
        final sessions =
            (snapshot.data ?? [])
                .where((session) => session.completedAt != null)
                .toList()
              ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        if (sessions.isEmpty)
          return const Center(child: Text('Henüz tamamlanmış oturum yok.'));
        final groupedByWeek = <int, List<Session>>{};
        for (final session in sessions) {
          final week = _sessionWorkoutWeek(profile, session);
          groupedByWeek.putIfAbsent(week, () => []).add(session);
        }
        final weeks = groupedByWeek.keys.toList()
          ..sort((a, b) => b.compareTo(a));
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: weeks.length,
          itemBuilder: (_, i) {
            final week = weeks[i];
            final weekSessions = groupedByWeek[week]!
              ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
            final oldestSession = weekSessions.last.startedAt;
            final newestSession = weekSessions.first.startedAt;
            final dateRange =
                DateFormat('d MMM y').format(oldestSession) ==
                    DateFormat('d MMM y').format(newestSession)
                ? DateFormat('d MMM y').format(oldestSession)
                : '${DateFormat('d MMM y').format(oldestSession)} - ${DateFormat('d MMM y').format(newestSession)}';
            return TutorialTarget(
              id: 'history.week',
              enabled: i == 0,
              child: Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ExpansionTile(
                  initiallyExpanded: i == 0,
                  leading: const Icon(Icons.calendar_view_week),
                  title: Text(
                    'Hafta $week',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(dateRange),
                  children: weekSessions.map((session) {
                    return FutureBuilder<Workout?>(
                      future:
                          (db.select(db.workouts)
                                ..where((w) => w.id.equals(session.workoutId)))
                              .getSingleOrNull(),
                      builder: (_, workoutSnapshot) {
                        final workoutName =
                            workoutSnapshot.data?.name ?? 'Workout';
                        return ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.event_available),
                          ),
                          title: Text(
                            '${DateFormat('d MMMM y • HH:mm').format(session.startedAt)} - $workoutName',
                          ),
                          subtitle: Text(
                            session.completedAt == null
                                ? 'Devam ediyor'
                                : 'Tamamlandı',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SessionDetailPage(
                                profile: profile,
                                session: session,
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  }).toList(),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class SessionDetailPage extends ConsumerWidget {
  final Profile profile;
  final Session session;
  const SessionDetailPage({
    super.key,
    required this.profile,
    required this.session,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Oturum ayrıntısı')),
      body: StreamBuilder<List<SetLog>>(
        stream: (db.select(
          db.setLogs,
        )..where((l) => l.sessionId.equals(session.id))).watch(),
        builder: (context, snapshot) {
          final logs = snapshot.data ?? [];
          if (logs.isEmpty) return const Center(child: Text('Set kaydı yok.'));
          final grouped = <int, List<SetLog>>{};
          for (final log in logs) {
            grouped.putIfAbsent(log.exerciseId, () => []).add(log);
          }
          final exerciseIds = grouped.keys.toList();
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: exerciseIds.length,
            itemBuilder: (_, i) {
              final exerciseId = exerciseIds[i];
              final exerciseLogs = grouped[exerciseId]!
                ..sort((a, b) => a.setIndex.compareTo(b.setIndex));
              return FutureBuilder<Exercise?>(
                future: (db.select(
                  db.exercises,
                )..where((e) => e.id.equals(exerciseId))).getSingleOrNull(),
                builder: (_, exerciseSnapshot) {
                  final name = exerciseSnapshot.data?.name ?? 'Hareket';
                  final evaluatedCount = exerciseLogs
                      .where((log) => log.completed)
                      .length;
                  final ruleSnapshot = exerciseLogs
                      .firstWhere(
                        (log) => log.completed,
                        orElse: () => exerciseLogs.first,
                      )
                      .ruleSnapshotJson;
                  final snapshotData =
                      jsonDecode(ruleSnapshot) as Map<String, dynamic>?;
                  final minReps = (snapshotData?['minReps'] as num?)?.toInt();
                  final maxReps = (snapshotData?['maxReps'] as num?)?.toInt();
                  final outcome = minReps == null || maxReps == null
                      ? ProgressionOutcome.unavailable
                      : classifyProgressionOutcome(
                          completedReps: exerciseLogs
                              .map((log) => log.reps?.toDouble())
                              .toList(),
                          minReps: minReps,
                          maxReps: maxReps,
                        );
                  final outcomeLabel = switch (outcome) {
                    ProgressionOutcome.successful => 'BAŞARILI',
                    ProgressionOutcome.unsuccessful => 'BAŞARISIZ',
                    ProgressionOutcome.unchanged => 'AĞIRLIK AYNI',
                    ProgressionOutcome.unavailable => 'DEĞERLENDİRİLEMEDİ',
                  };
                  final outcomeColor = switch (outcome) {
                    ProgressionOutcome.successful => Colors.green,
                    ProgressionOutcome.unsuccessful => Colors.redAccent,
                    ProgressionOutcome.unchanged => Colors.white,
                    ProgressionOutcome.unavailable => Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant,
                  };
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              Text(
                                '$evaluatedCount/${exerciseLogs.length} tamamlandı',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TutorialTarget(
                            id: 'sessionDetail.outcome',
                            enabled: i == 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: outcomeColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                outcomeLabel,
                                style: TextStyle(
                                  color: outcomeColor,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: exerciseLogs.map((log) {
                              final reps = log.reps?.toString() ?? '-';
                              final unit = WeightUnit.parse(profile.weightUnit);
                              final weight = log.performedWeight == null
                                  ? '- ${unit.label}'
                                  : unit.formatWithUnit(log.performedWeight!);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${log.setIndex + 1}: $reps tekrar • $weight',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          FutureBuilder<String?>(
                            future: db.sessionExerciseComment(
                              sessionId: session.id,
                              exerciseId: exerciseId,
                            ),
                            builder: (_, noteSnapshot) {
                              final comment = noteSnapshot.data;
                              if (comment == null || comment.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest
                                        .withValues(alpha: 0.45),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.comment_outlined,
                                        size: 18,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(comment)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class BackupPage extends ConsumerWidget {
  final Profile profile;
  const BackupPage({super.key, required this.profile});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Yedekleme',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        TutorialTarget(
          id: 'backup.export',
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.file_download),
              title: const Text('Excel dışa aktar'),
              subtitle: const Text(
                'Profil, workout, hareket, kurallar ve geçmiş',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Excel dosyası oluşturuluyor...'),
                  ),
                );
                await _exportProfile(db, profile, context);
              },
            ),
          ),
        ),
        TutorialTarget(
          id: 'backup.import',
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.file_upload),
              title: const Text('Excel içe aktar'),
              subtitle: const Text('Dosyayı doğrula ve önizle'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await _importProfile(context, db, profile);
              },
            ),
          ),
        ),
        TutorialTarget(
          id: 'backup.sqlite',
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.storage),
              title: const Text('Yerel SQLite yedeği'),
              subtitle: const Text(
                'Veritabanının güvenli kopyasını dışa aktar',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('SQLite yedeği hazırlanıyor...'),
                  ),
                );
                await _exportSqliteBackup(db, context);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class SettingsScreen extends ConsumerStatefulWidget {
  final Profile profile;
  const SettingsScreen({super.key, required this.profile});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late WeightUnit unit = WeightUnit.parse(widget.profile.weightUnit);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TutorialTarget(
            id: 'settings.unit',
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ağırlık birimi',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '"${widget.profile.name}" profili için kurallar, antrenman, geçmiş ve Excel bu birimde gösterilir. Kayıtlı ağırlıklar değişmez.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<WeightUnit>(
                        segments: const [
                          ButtonSegment(
                            value: WeightUnit.kg,
                            label: Text('Kilogram (kg)'),
                          ),
                          ButtonSegment(
                            value: WeightUnit.lb,
                            label: Text('Pound (lb)'),
                          ),
                        ],
                        selected: {unit},
                        onSelectionChanged: (selection) async {
                          await ref
                              .read(databaseProvider)
                              .setProfileWeightUnit(
                                widget.profile.id,
                                selection.single,
                              );
                          if (mounted) setState(() => unit = selection.single);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          TutorialTarget(
            id: 'settings.folder',
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Excel klasörü'),
                subtitle: const Text(
                  'Excel dosyaları ve otomatik yedekler seçilen klasörde (örn. Fitness Tracker) profil adlı alt klasöre kaydedilir',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (!Platform.isAndroid) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Klasör seçimi Android cihazlarda kullanılabilir',
                        ),
                      ),
                    );
                    return;
                  }
                  try {
                    final canChoose = await _fileAccessChannel
                        .invokeMethod<bool>('canChooseBackupDirectory');
                    if (canChoose != true) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Klasör seçici bulunamadı. Telefonun "Dosyalar" sistem uygulaması kapalı olabilir; o zamana kadar Excel dosyaları Downloads/FitnessTracker altına kaydedilir.',
                          ),
                        ),
                      );
                      return;
                    }
                    final uri = await _fileAccessChannel.invokeMethod<String>(
                      'chooseBackupDirectory',
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          uri == null
                              ? 'Klasör seçimi iptal edildi'
                              : 'Excel klasörü kaydedildi',
                        ),
                      ),
                    );
                  } catch (error) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Klasör seçilemedi: $error')),
                    );
                  }
                },
              ),
            ),
          ),
          TutorialTarget(
            id: 'settings.replay',
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.school_outlined),
                title: const Text('Tutorial\'ı tekrar göster'),
                subtitle: const Text('Sayfalardaki ipuçları baştan gösterilir'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final navigator = Navigator.of(context);
                  await TutorialHost.maybeOf(context)?.restart();
                  navigator.popUntil((route) => route.isFirst);
                },
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Hakkında'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openAbout(context),
            ),
          ),
        ],
      ),
    );
  }
}

Future<String?> _prompt(
  BuildContext context,
  String title, [
  String? initial,
]) async {
  return showDialog<String>(
    context: context,
    builder: (_) => TextInputDialog(
      title: title,
      initialValue: initial,
      confirmLabel: 'Tamam',
    ),
  );
}

class TextInputDialog extends StatefulWidget {
  final String title;
  final String? initialValue;
  final String confirmLabel;
  final String? hintText;
  final int minLines;
  final int maxLines;
  final TextCapitalization textCapitalization;

  const TextInputDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    this.initialValue,
    this.hintText,
    this.minLines = 1,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  State<TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<TextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        textCapitalization: widget.textCapitalization,
        decoration: InputDecoration(
          hintText: widget.hintText,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

Future<bool> _confirm(BuildContext context, String message) async {
  return await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Onay'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Devam et'),
            ),
          ],
        ),
      ) ??
      false;
}

Future<void> _editSessionExerciseComment(
  BuildContext context,
  AppDatabase db, {
  required int sessionId,
  required int exerciseId,
  required String initialComment,
}) async {
  try {
    final comment = await showDialog<String>(
      context: context,
      builder: (_) => TextInputDialog(
        title: 'Hareket yorumu',
        initialValue: initialComment,
        confirmLabel: 'Kaydet',
        hintText: 'Bu antrenmandaki hareket için not ekle',
        minLines: 2,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
      ),
    );
    if (comment == null) return;
    await db.updateSessionExerciseComment(
      sessionId: sessionId,
      exerciseId: exerciseId,
      comment: comment,
    );
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Yorum kaydedilemedi: $error')));
  }
}

enum _ProfileImportMode { full, movementsOnly, structureOnly }

Future<String?> _saveBackupFile({
  required String fileName,
  required String mimeType,
  required Uint8List bytes,
}) async {
  try {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Yedeği kaydet',
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
    );
    return uri?.toString();
  } on PlatformException catch (error) {
    if (!Platform.isAndroid || error.code != 'explorer_not_found') rethrow;
    return _fileAccessChannel.invokeMethod<String>('saveBackupToDownloads', {
      'fileName': fileName,
      'mimeType': mimeType,
      'bytes': bytes,
    });
  }
}

Future<Uint8List?> _pickExcelBackup() async {
  try {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['xlsx'],
    );
    return file?.readAsBytes();
  } on PlatformException catch (error) {
    if (!Platform.isAndroid || error.code != 'explorer_not_found') rethrow;
    try {
      return await _fileAccessChannel.invokeMethod<Uint8List>('pickBackupFile');
    } on PlatformException catch (error) {
      if (error.code != 'file_picker_unavailable') rethrow;
      throw const FormatException(
        'Dosya seçici bulunamadı. Telefonun "Dosyalar" sistem uygulamasını etkinleştir.',
      );
    }
  }
}

Future<Uint8List?> _chooseExcelBackup(BuildContext context) async {
  if (!Platform.isAndroid) return _pickExcelBackup();

  final rawBackups = await _fileAccessChannel.invokeMethod<List<dynamic>>(
    'listExcelBackups',
  );
  final backups = <Map<String, String>>[];
  for (final item in rawBackups ?? const []) {
    if (item is Map) {
      final name = item['name'];
      final uri = item['uri'];
      if (name is String && uri is String) {
        backups.add({'name': name, 'uri': uri});
      }
    }
  }
  if (backups.isEmpty) return _pickExcelBackup();
  if (!context.mounted) return null;

  const browseFiles = '__browse_files__';
  final selectedUri = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Yedek dosyası seç'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final backup in backups)
                ListTile(
                  leading: const Icon(Icons.table_view),
                  title: Text(backup['name']!),
                  onTap: () => Navigator.pop(dialogContext, backup['uri']),
                ),
              ListTile(
                leading: const Icon(Icons.folder_open),
                title: const Text('Başka dosya seç'),
                onTap: () => Navigator.pop(dialogContext, browseFiles),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('İptal'),
        ),
      ],
    ),
  );
  if (selectedUri == null) return null;
  if (selectedUri == browseFiles) return _pickExcelBackup();

  return _fileAccessChannel.invokeMethod<Uint8List>('readExcelBackup', {
    'uri': selectedUri,
  });
}

/// False when no folder is chosen and the phone has no folder picker, for
/// example because the system "Files" app is disabled.
Future<bool> _canUseBackupDirectory() async {
  final current = await _fileAccessChannel.invokeMethod<String>(
    'getBackupDirectory',
  );
  if (current != null) return true;
  final canChoose = await _fileAccessChannel.invokeMethod<bool>(
    'canChooseBackupDirectory',
  );
  return canChoose ?? false;
}

/// Android only lets the app write into a folder the user has picked once.
Future<bool> _ensureBackupDirectory(BuildContext context) async {
  final current = await _fileAccessChannel.invokeMethod<String>(
    'getBackupDirectory',
  );
  if (current != null) return true;
  if (!context.mounted) return false;
  final proceed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Excel klasörünü seç'),
      content: const Text(
        'Açılacak ekranda ana dizinde "Fitness Tracker" adlı bir klasör oluştur ve onu seç. Excel dosyaları bu klasörde profil adlı alt klasöre kaydedilir. Bu seçim bir kez yapılır.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Klasör seç'),
        ),
      ],
    ),
  );
  if (proceed != true) return false;
  final selected = await _fileAccessChannel.invokeMethod<String>(
    'chooseBackupDirectory',
  );
  return selected != null;
}

Future<void> _exportProfile(
  AppDatabase db,
  Profile profile, [
  BuildContext? context,
  bool automatic = false,
]) async {
  try {
    final excel = await buildWeeklyWorkbook(db, profile);

    var fileProfileName = profile.name
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .trim();
    // The name is also used as a folder, so it cannot be empty or "..".
    if (RegExp(r'^\.*$').hasMatch(fileProfileName)) fileProfileName = 'profil';
    final encoded = excel.save(
      fileName: 'fitness_tracker_$fileProfileName.xlsx',
    );
    if (encoded == null || encoded.isEmpty) {
      throw StateError('Excel yedeği oluşturulamadı.');
    }
    final bytes = Uint8List.fromList(encoded);
    final fileName =
        'fitness_tracker_${fileProfileName}_${DateFormat('yyyyMMdd_HHmmss_SSS').format(DateTime.now())}.xlsx';
    final String? savedLocation;
    var usedDownloads = false;
    if (!Platform.isAndroid) {
      savedLocation = await _saveBackupFile(
        fileName: fileName,
        mimeType: _excelMimeType,
        bytes: bytes,
      );
    } else if (!await _canUseBackupDirectory()) {
      usedDownloads = true;
      savedLocation = await _fileAccessChannel
          .invokeMethod<String>('saveBackupToDownloads', {
            'folder': fileProfileName,
            'fileName': fileName,
            'mimeType': _excelMimeType,
            'bytes': bytes,
          });
    } else if (context != null &&
        context.mounted &&
        await _ensureBackupDirectory(context)) {
      savedLocation = await _fileAccessChannel
          .invokeMethod<String>('saveExcelBackup', {
            'folder': fileProfileName,
            'fileName': fileName,
            'mimeType': _excelMimeType,
            'bytes': bytes,
          });
    } else {
      savedLocation = null;
    }
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedLocation == null
                ? (automatic
                      ? 'Otomatik Excel yedeği kaydedilemedi'
                      : 'Kayıt iptal edildi')
                : '${usedDownloads ? 'Klasör seçici bulunamadı. ' : ''}${automatic ? 'Otomatik Excel yedeği' : 'Excel yedeği'} kaydedildi: $savedLocation',
          ),
        ),
      );
    }
  } catch (error) {
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Excel dışa aktarma hatası: $error')),
      );
    }
  }
}

Future<void> _exportSqliteBackup(AppDatabase db, BuildContext context) async {
  try {
    await db.customStatement('PRAGMA wal_checkpoint(FULL)');
    final directory = await getApplicationDocumentsDirectory();
    final source = File('${directory.path}/fitness_tracker.sqlite');
    if (!await source.exists()) {
      throw Exception('Yerel veritabanı bulunamadı');
    }
    final bytes = await source.readAsBytes();
    final savedLocation = await _saveBackupFile(
      fileName:
          'fitness_tracker_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}.sqlite',
      mimeType: 'application/vnd.sqlite3',
      bytes: bytes,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedLocation == null
                ? 'Kayıt iptal edildi'
                : 'SQLite yedeği kaydedildi: $savedLocation',
          ),
        ),
      );
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('SQLite yedeği oluşturulamadı: $error')),
      );
    }
  }
}

Future<_ProfileImportMode?> _chooseProfileImportMode(
  BuildContext context,
  ParsedProfileBackup backup,
) {
  var selected = _ProfileImportMode.full;
  final data = backup.data;
  return showDialog<_ProfileImportMode>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('İçe aktarma seçenekleri'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${backup.sourceName} yedeği\n'
                  '${data.workouts.length} workout • '
                  '${data.exercises.length} hareket • '
                  '${data.sessions.length} oturum • '
                  '${data.setLogs.length} set',
                ),
                const SizedBox(height: 12),
                if (backup.warnings.isNotEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      backup.warnings.join('\n'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                RadioGroup<_ProfileImportMode>(
                  groupValue: selected,
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selected = value);
                    }
                  },
                  child: Column(
                    children: [
                      const RadioListTile<_ProfileImportMode>(
                        contentPadding: EdgeInsets.zero,
                        value: _ProfileImportMode.full,
                        title: Text('Tam aktarım'),
                        subtitle: Text(
                          'Workoutlar, hareketler, kurallar, geçmiş ve ölçümler',
                        ),
                      ),
                      const RadioListTile<_ProfileImportMode>(
                        contentPadding: EdgeInsets.zero,
                        value: _ProfileImportMode.movementsOnly,
                        title: Text('Yalnızca hareketler ve kurallar'),
                        subtitle: Text('Workoutlar ve geçmiş boş kalır'),
                      ),
                      const RadioListTile<_ProfileImportMode>(
                        contentPadding: EdgeInsets.zero,
                        value: _ProfileImportMode.structureOnly,
                        title: Text('Workout yapısı ve hareketler'),
                        subtitle: Text('Geçmiş ve ölçümler aktarılmaz'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Devam edersen seçili profilin mevcut workout, hareket ve geçmiş verileri seçeneğe göre değiştirilir. Profil adı korunur.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, selected),
            child: const Text('Seçeneği belirle'),
          ),
        ],
      ),
    ),
  );
}

Future<({String sheetName, int columnIndex, bool firstRowIsHeader})?>
_mapExternalWorkbook(BuildContext context, Excel excel) async {
  final nonEmptySheets = excel.tables.entries
      .where((entry) => entry.value.rows.isNotEmpty)
      .toList();
  if (nonEmptySheets.isEmpty) {
    throw const FormatException('Excel dosyasında kullanılabilir sayfa yok.');
  }
  var selectedSheet = nonEmptySheets.first.key;
  var selectedColumn = 0;
  var firstRowIsHeader = true;
  final mapping =
      await showDialog<
        ({String sheetName, int columnIndex, bool firstRowIsHeader})
      >(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            final rows = excel.tables[selectedSheet]!.rows;
            final headers = rows.first;
            if (selectedColumn >= headers.length) selectedColumn = 0;
            String headerLabel(int index) {
              final label = firstRowIsHeader
                  ? cellText(headers[index]).trim()
                  : '';
              return label.isEmpty ? 'Sütun ${index + 1}' : label;
            }

            final previewRowIndex = firstRowIsHeader ? 1 : 0;
            final previewValue = rows.length > previewRowIndex
                ? cellValueAt(rows[previewRowIndex], selectedColumn) ?? ''
                : '';
            return AlertDialog(
              title: const Text('Harici Excel eşlemesi'),
              content: SizedBox(
                width: double.maxFinite,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Bu dosya uygulama yedeği biçiminde değil. Yalnızca hareket adları aktarılabilir; workout, kural, set geçmişi ve ölçüm sütunları otomatik yorumlanmayacak.',
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey(selectedSheet),
                      initialValue: selectedSheet,
                      decoration: const InputDecoration(labelText: 'Sayfa'),
                      items: [
                        for (final entry in nonEmptySheets)
                          DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.key),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          selectedSheet = value;
                          selectedColumn = 0;
                        });
                      },
                    ),
                    DropdownButtonFormField<int>(
                      key: ValueKey('$selectedSheet-$selectedColumn'),
                      initialValue: headers.isEmpty ? null : selectedColumn,
                      decoration: const InputDecoration(
                        labelText: 'Hareket adı sütunu',
                      ),
                      items: [
                        for (var index = 0; index < headers.length; index++)
                          DropdownMenuItem(
                            value: index,
                            child: Text(headerLabel(index)),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => selectedColumn = value);
                        }
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: firstRowIsHeader,
                      onChanged: (value) => setDialogState(
                        () => firstRowIsHeader = value ?? firstRowIsHeader,
                      ),
                      title: const Text('İlk satır sütun başlıkları içeriyor'),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Örnek değer: $previewValue'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('İptal'),
                ),
                FilledButton(
                  onPressed: headers.isEmpty
                      ? null
                      : () => Navigator.pop(dialogContext, (
                          sheetName: selectedSheet,
                          columnIndex: selectedColumn,
                          firstRowIsHeader: firstRowIsHeader,
                        )),
                  child: const Text('Sütunu eşle'),
                ),
              ],
            );
          },
        ),
      );
  return mapping;
}

Future<void> _importProfile(
  BuildContext context,
  AppDatabase db,
  Profile profile,
) async {
  try {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Excel dosyası seçiliyor...')));
    final bytes = await _chooseExcelBackup(context);
    if (bytes == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dosya seçimi iptal edildi')),
        );
      }
      return;
    }
    final excel = Excel.decodeBytes(bytes);
    final defaultUnit = await db.weightUnitForProfile(profile.id);
    final backup =
        parseWeeklyWorkbook(excel, defaultUnit: defaultUnit) ??
        parseFitnessBackup(excel);
    if (!context.mounted) return;
    if (backup == null) {
      final mapping = await _mapExternalWorkbook(context, excel);
      if (mapping == null || !context.mounted) return;
      final sourceRows = excel.tables[mapping.sheetName]!.rows;
      final rows = sourceRows.skip(mapping.firstRowIsHeader ? 1 : 0);
      final names = <String>{};
      for (final row in rows) {
        final name = cellValueAt(row, mapping.columnIndex)?.trim() ?? '';
        if (name.isNotEmpty) names.add(name);
      }
      if (names.isEmpty) {
        throw const FormatException('Eşlenen sütunda hareket adı bulunamadı.');
      }
      final existingExercises = await (db.select(
        db.exercises,
      )..where((exercise) => exercise.profileId.equals(profile.id))).get();
      if (!context.mounted) return;
      final existingNames = existingExercises
          .map((exercise) => exercise.name.toLowerCase())
          .toSet();
      final newNames = names
          .where((name) => !existingNames.contains(name.toLowerCase()))
          .toList();
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Harici dosyayı içe aktar'),
          content: Text(
            '${names.length} hareket adı bulundu; ${newNames.length} yeni hareket eklenecek.\n\nWorkoutlar, kurallar, set geçmişi ve ölçümler eşlenmediği için aktarılmayacak. Mevcut veriler silinmeyecek.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('İptal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Hareketleri ekle'),
            ),
          ],
        ),
      );
      if (accepted != true) return;
      for (final name in newNames) {
        await db.createExercise(profile.id, name);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${newNames.length} hareket eklendi')),
        );
      }
      return;
    }

    final mode = await _chooseProfileImportMode(context, backup);
    if (mode == null || !context.mounted) return;
    final includeWorkouts = mode != _ProfileImportMode.movementsOnly;
    final includeHistory = mode == _ProfileImportMode.full;
    final modeName = switch (mode) {
      _ProfileImportMode.full => 'tam aktarım',
      _ProfileImportMode.movementsOnly => 'yalnızca hareketler ve kurallar',
      _ProfileImportMode.structureOnly => 'workout yapısı ve hareketler',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Mevcut veriler değiştirilecek'),
        content: Text(
          '"${profile.name}" profilindeki mevcut içerik silinip "${backup.sourceName}" yedeğinden $modeName aktarılacak. Profil adı korunacak.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sil ve içe aktar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    await db.importProfileBackup(
      profileId: profile.id,
      backup: backup.data,
      includeWorkouts: includeWorkouts,
      includeHistory: includeHistory,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$modeName tamamlandı')));
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('İçe aktarma hatası: $error')));
    }
  }
}
