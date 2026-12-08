import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';

import 'tutorial_steps.dart';

const _seenKey = 'tutorial.seen';
const _initializedKey = 'tutorial.initialized';

/// Long enough for data to load and for dialogs and page transitions to end.
const tutorialStartDelay = Duration(milliseconds: 500);

/// Which tutorial steps this device has already seen.
class TutorialStore {
  TutorialStore({required this.hasProfiles, this.steps = tutorialSteps});

  /// Tells a fresh install from an update of an app that is already in use.
  final Future<bool> Function() hasProfiles;
  final List<TutorialStep> steps;

  SharedPreferences? _preferences;
  Set<String> _seen = {};

  Future<void> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      _seen = {...?preferences.getStringList(_seenKey)};
      if (!(preferences.getBool(_initializedKey) ?? false)) {
        if (await hasProfiles()) {
          _seen.addAll(steps.where((step) => step.initial).map((s) => s.id));
          await preferences.setStringList(_seenKey, _seen.toList());
        }
        await preferences.setBool(_initializedKey, true);
      }
      _preferences = preferences;
    } catch (error) {
      // Without storage a tutorial would repeat forever, so show none.
      debugPrint('Tutorial disabled: $error');
    }
  }

  bool isPending(String id) => _preferences != null && !_seen.contains(id);

  Future<void> markSeen(Iterable<String> ids) async {
    _seen.addAll(ids);
    await _preferences?.setStringList(_seenKey, _seen.toList());
  }

  /// Closes every current step. Steps added by later updates still appear.
  Future<void> skipAll() => markSeen(steps.map((step) => step.id));

  Future<void> reset() async {
    _seen = {};
    await _preferences?.remove(_seenKey);
  }
}

/// Runs the tutorial for the app below it. Must wrap the [MaterialApp] so that
/// it receives the back button before the navigator does.
class TutorialHost extends StatefulWidget {
  final TutorialStore Function() createStore;
  final Widget child;
  const TutorialHost({
    super.key,
    required this.createStore,
    required this.child,
  });

  static TutorialController? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_TutorialScope>()?.controller;

  @override
  State<TutorialHost> createState() => _TutorialHostState();
}

class _TutorialHostState extends State<TutorialHost>
    with WidgetsBindingObserver {
  late final TutorialController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TutorialController._(widget.createStore());
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  Future<bool> didPopRoute() async => _controller._handleBack();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller._dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _TutorialScope(controller: _controller, child: widget.child);
}

class _TutorialScope extends InheritedWidget {
  final TutorialController controller;
  const _TutorialScope({required this.controller, required super.child});

  @override
  bool updateShouldNotify(_TutorialScope oldWidget) =>
      controller != oldWidget.controller;
}

class TutorialController {
  TutorialController._(this.store) {
    _view = ShowcaseView.register(
      disableBarrierInteraction: true,
      disableMovingAnimation: true,
      enableAutoScroll: true,
      onFinish: _onTourEnd,
    );
    _loaded = store.load();
  }

  final TutorialStore store;
  late final ShowcaseView _view;
  late final Future<void> _loaded;
  final Set<_TutorialTargetState> _targets = {};

  /// The targets of the running tour, in order.
  List<_TutorialTargetState> _tour = const [];
  int _index = 0;
  Timer? _timer;
  bool _disposed = false;

  /// Forgets everything, so the tutorial starts over.
  Future<void> restart() async {
    await store.reset();
    _schedule();
  }

  void _add(_TutorialTargetState target) {
    _targets.add(target);
    _schedule();
  }

  void _remove(_TutorialTargetState target) {
    _targets.remove(target);
    if (!_tour.contains(target)) return;
    // The widget tree is locked during dispose, so close the overlay later.
    scheduleMicrotask(() {
      if (!_disposed && _tour.contains(target)) _close();
    });
  }

  void _schedule() {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer(tutorialStartDelay, _startPending);
  }

  Future<void> _startPending() async {
    await _loaded;
    if (_disposed || _tour.isNotEmpty) return;
    final ready = <String, _TutorialTargetState>{};
    for (final target in _targets) {
      if (!target.mounted || !store.isPending(target.widget.id)) continue;
      final route = ModalRoute.of(target.context);
      if (route != null) {
        if (!route.isCurrent) continue;
        if (route.animation?.isAnimating ?? false) return _schedule();
      }
      ready[target.widget.id] = target;
    }
    final tour = [for (final step in store.steps) ?ready[step.id]];
    if (tour.isEmpty) return;
    _tour = tour;
    _index = 0;
    FocusManager.instance.primaryFocus?.unfocus();
    _view.startShowCase([for (final target in tour) target.showcaseKey]);
  }

  void _next() {
    if (_index >= _tour.length) return;
    store.markSeen([_tour[_index].widget.id]);
    if (_index < _tour.length - 1) _index++;
    _view.next();
  }

  void _skip() {
    store.markSeen([for (final target in _tour) target.widget.id]);
    _close();
  }

  void _skipAll() {
    store.skipAll();
    _close();
  }

  bool _handleBack() {
    if (_tour.isEmpty) return false;
    _skip();
    return true;
  }

  void _close() {
    _view.dismiss();
    _onTourEnd();
  }

  void _onTourEnd() {
    _tour = const [];
    // Targets that appeared while this tour was running are next.
    _schedule();
  }

  void _dispose() {
    _disposed = true;
    _timer?.cancel();
    _view.unregister();
  }
}

/// Marks [child] as the widget that the tutorial step [id] points at.
class TutorialTarget extends StatefulWidget {
  final String id;

  /// False for all but one of the repeated widgets of a list.
  final bool enabled;
  final Widget child;
  const TutorialTarget({
    super.key,
    required this.id,
    this.enabled = true,
    required this.child,
  });

  @override
  State<TutorialTarget> createState() => _TutorialTargetState();
}

class _TutorialTargetState extends State<TutorialTarget> {
  final showcaseKey = GlobalKey();
  TutorialController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs again when this page is uncovered, e.g. after a dialog closes.
    ModalRoute.of(context);
    _register();
  }

  @override
  void didUpdateWidget(TutorialTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id || oldWidget.enabled != widget.enabled) {
      _register();
    }
  }

  void _register() {
    _controller ??= TutorialHost.maybeOf(context);
    if (widget.enabled) {
      _controller?._add(this);
    } else {
      _controller?._remove(this);
    }
  }

  @override
  void dispose() {
    _controller?._remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null || !widget.enabled) return widget.child;
    final step = controller.store.steps.firstWhere((s) => s.id == widget.id);
    return Showcase.withWidget(
      key: showcaseKey,
      targetPadding: const EdgeInsets.all(4),
      container: _TutorialCard(controller: controller, step: step),
      // Tapping the highlighted widget must count the step as seen too.
      onTargetClick: controller._next,
      disposeOnTap: false,
      child: widget.child,
    );
  }
}

class _TutorialCard extends StatelessWidget {
  final TutorialController controller;
  final TutorialStep step;
  const _TutorialCard({required this.controller, required this.step});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = controller._tour.length;
    final last = controller._index >= count - 1;
    return SizedBox(
      width: math.min(320, MediaQuery.sizeOf(context).width - 32),
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      step.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (count > 1)
                    Text(
                      '${controller._index + 1}/$count',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(step.text, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 8),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                children: [
                  TextButton(
                    onPressed: controller._skipAll,
                    child: const Text('Tümünü kapat'),
                  ),
                  if (!last)
                    TextButton(
                      onPressed: controller._skip,
                      child: const Text('Atla'),
                    ),
                  FilledButton(
                    onPressed: controller._next,
                    child: Text(last ? 'Anladım' : 'İleri'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
