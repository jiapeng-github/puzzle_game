import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:puzzle_rules/puzzle_rules.dart';

import 'controller.dart';
import 'design.dart';
import 'stack_match_art.dart';

const _tierNames = ['入门', '标准', '挑战'];
const _pale = Color(0xFFFFF3D9);

/// A complete setup route. Only the selected configuration leaves this page;
/// session creation and replacing an existing save remain the lobby's job.
class StackMatchSetupPage extends StatefulWidget {
  final String role;
  final StackMatchProgress progress;
  const StackMatchSetupPage({
    super.key,
    required this.role,
    this.progress = const StackMatchProgress.empty(),
  });
  @override
  State<StackMatchSetupPage> createState() => _StackMatchSetupPageState();
}

class _StackMatchSetupPageState extends State<StackMatchSetupPage> {
  int difficulty = 0, level = 1;
  @override
  void initState() {
    super.initState();
    level = widget.progress.unlockedThrough(difficulty);
  }

  String tierSize(int tier) =>
      '${stackMatchProfile(GameConfig(game: Game.stackMatch, difficulty: tier)).total}'
      '–${stackMatchProfile(GameConfig(game: Game.stackMatch, difficulty: tier, level: 5)).total}张';
  GameConfig config({bool tutorial = false}) => GameConfig(
    game: Game.stackMatch,
    difficulty: difficulty,
    level: level,
    mode: tutorial ? 'tutorial' : 'standard',
    players: [widget.role],
  );

  @override
  Widget build(BuildContext context) {
    final selected = stackMatchLevel(config());
    final profile = stackMatchProfile(config());
    return IslandPage(
      title: '萌宠叠叠消 · 关卡选择',
      centerTitle: true,
      back: () => Navigator.pop(context),
      actions: [FamilyPortrait(widget.role, size: 36)],
      child: LayoutBuilder(
        builder: (context, box) {
          final compact = box.maxHeight < 480;
          return Column(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 6,
                      child: SingleChildScrollView(
                        key: const ValueKey('stack-setup-options-viewport'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _section(
                              compact: compact,
                              title: '选择挑战规模',
                              accent: coral,
                              child: Row(
                                children: [
                                  for (var i = 0; i < 3; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    Expanded(
                                      child: _Choice(
                                        key: ValueKey('stack-tier-$i'),
                                        selected: difficulty == i,
                                        color: sun,
                                        onTap: () => setState(() {
                                          difficulty = i;
                                          level = widget.progress
                                              .unlockedThrough(i);
                                        }),
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: compact ? 3 : 15,
                                            horizontal: 3,
                                          ),
                                          child: compact
                                              ? Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Text(
                                                      _tierNames[i],
                                                      style: const TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      tierSize(i),
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ],
                                                )
                                              : Column(
                                                  children: [
                                                    Text(
                                                      _tierNames[i],
                                                      style: const TextStyle(
                                                        fontSize: 18,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '${tierSize(i)} · ${i + 2}层',
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                      ),
                                                      textAlign:
                                                          TextAlign.center,
                                                    ),
                                                  ],
                                                ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            SizedBox(height: compact ? 8 : 20),
                            _section(
                              compact: compact,
                              title: '${_tierNames[difficulty]} · 通关后解锁下一关',
                              accent: sun,
                              child: Row(
                                children: [
                                  for (var i = 1; i <= 5; i++) ...[
                                    if (i > 1) const SizedBox(width: 7),
                                    Expanded(
                                      child: _Choice(
                                        key: ValueKey('stack-level-$i'),
                                        selected: level == i,
                                        color: coral,
                                        onTap:
                                            widget.progress.isUnlocked(
                                              difficulty,
                                              i,
                                            )
                                            ? () => setState(() => level = i)
                                            : null,
                                        child: Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: compact ? 4 : 12,
                                            horizontal: 2,
                                          ),
                                          child: Column(
                                            children: [
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    '$i',
                                                    style: TextStyle(
                                                      fontSize: compact
                                                          ? 20
                                                          : 28,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Icon(
                                                    !widget.progress.isUnlocked(
                                                          difficulty,
                                                          i,
                                                        )
                                                        ? Icons
                                                              .lock_outline_rounded
                                                        : widget.progress
                                                              .isCompleted(
                                                                difficulty,
                                                                i,
                                                              )
                                                        ? Icons
                                                              .check_circle_rounded
                                                        : Icons
                                                              .play_circle_outline_rounded,
                                                    size: compact ? 14 : 18,
                                                    color:
                                                        widget.progress
                                                            .isCompleted(
                                                              difficulty,
                                                              i,
                                                            )
                                                        ? const Color(
                                                            0xFF258468,
                                                          )
                                                        : ink,
                                                  ),
                                                ],
                                              ),
                                              if (!compact)
                                                Text(
                                                  stackMatchLevel(
                                                    GameConfig(
                                                      game: Game.stackMatch,
                                                      difficulty: difficulty,
                                                      level: i,
                                                    ),
                                                  ).name,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                  ),
                                                  textAlign: TextAlign.center,
                                                ),
                                              if (!compact)
                                                Text(
                                                  !widget.progress.isUnlocked(
                                                        difficulty,
                                                        i,
                                                      )
                                                      ? '待解锁'
                                                      : widget.progress
                                                            .isCompleted(
                                                              difficulty,
                                                              i,
                                                            )
                                                      ? '已通关'
                                                      : '可挑战',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (!compact) ...[
                              const SizedBox(height: 20),
                              _section(
                                compact: false,
                                title: '快速游戏公约',
                                accent: mint,
                                child: const Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: _RuleNote(
                                        Icons.layers_outlined,
                                        '拿走未被遮挡的牌',
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: _RuleNote(
                                        Icons.auto_awesome,
                                        '三张相同自动消除',
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: _RuleNote(
                                        Icons.view_week_outlined,
                                        '七格收集槽，留好空位',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: compact ? 14 : 24),
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: ToyCard(
                              radius: 20,
                              depth: 4,
                              padding: EdgeInsets.all(compact ? 8 : 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    '第$level关 · ${selected.name}',
                                    style: TextStyle(
                                      fontSize: compact ? 13 : 18,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${profile.total}张 · ${profile.kinds}种萌宠 · ${profile.layers}层叠牌',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  const SizedBox(height: 6),
                                  Expanded(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: _pale,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: _TileField(
                                          tiles: selected.tiles,
                                          remaining: selected.tiles
                                              .map((t) => t['id'] as int)
                                              .toSet(),
                                          width: selected.width,
                                          height: selected.height,
                                          preview: true,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!compact) ...[
                                    const SizedBox(height: 14),
                                    const Text(
                                      '7格收集槽 · 三张相同自动消除',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                    const SizedBox(height: 7),
                                    SizedBox(
                                      height: 38,
                                      child: Row(
                                        children: [
                                          for (var i = 0; i < 7; i++) ...[
                                            if (i > 0) const SizedBox(width: 5),
                                            Expanded(
                                              child: _EmptySlot(number: i + 1),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          SizedBox(height: compact ? 10 : 16),
                          ToyCard(
                            color: const Color(0xFFFFF9E6),
                            radius: 18,
                            depth: 4,
                            padding: EdgeInsets.all(compact ? 8 : 14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '首次通关 +${(difficulty + 1) * 10}  ·  独立完成再 +10',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (!compact) ...[
                                  const SizedBox(height: 6),
                                  const Text(
                                    '每关每项奖励仅领一次，重玩可刷新成绩。',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: compact ? 12 : 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_tierNames[difficulty]} · 第$level关 · ${selected.tiles.length}张',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('stack-tutorial'),
                    onPressed: () =>
                        Navigator.pop(context, config(tutorial: true)),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(72, 48),
                    ),
                    child: const Text(
                      '新手教学',
                      style: TextStyle(color: ink, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ToyButton(
                    '开始叠叠消',
                    key: const ValueKey('stack-start'),
                    icon: Icons.play_arrow_rounded,
                    onPressed: () => Navigator.pop(context, config()),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _section({
    required bool compact,
    required String title,
    required Color accent,
    required Widget child,
  }) => ToyCard(
    radius: 20,
    depth: 4,
    padding: EdgeInsets.all(compact ? 6 : 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 16,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: compact ? 12 : 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 4 : 12),
        child,
      ],
    ),
  );
}

class _Choice extends StatelessWidget {
  final bool selected;
  final Color color;
  final VoidCallback? onTap;
  final Widget child;
  const _Choice({
    super.key,
    required this.selected,
    required this.color,
    required this.onTap,
    required this.child,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    enabled: onTap != null,
    child: Material(
      color: selected ? color : const Color(0xFFF3F6FC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(
          color: selected ? ink : const Color(0xFF98A4B8),
          width: selected ? 3 : 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: child,
        ),
      ),
    ),
  );
}

class _RuleNote extends StatelessWidget {
  final IconData icon;
  final String label;
  const _RuleNote(this.icon, this.label);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFFF3F6FC),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, size: 23),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

/// The rule engine owns every tile position. This view never changes overlap
/// relationships to make a layout fit; a very short viewport can pan the board.
class StackMatchBoard extends StatefulWidget {
  final PlayController c;
  final VoidCallback onRules;
  final Future<void> Function() onLeave;
  final ValueChanged<bool>? onAnimating;
  const StackMatchBoard({
    super.key,
    required this.c,
    required this.onRules,
    required this.onLeave,
    this.onAnimating,
  });
  @override
  State<StackMatchBoard> createState() => _StackMatchBoardState();
}

class _StackMatchBoardState extends State<StackMatchBoard>
    with SingleTickerProviderStateMixin {
  final _rootKey = GlobalKey();
  final _trayKey = GlobalKey();
  final _slotKeys = List.generate(7, (_) => GlobalKey());
  final Map<int, GlobalKey> _tileKeys = {};
  late final AnimationController _motionClock = AnimationController(
    vsync: this,
  );
  _PickMotion? _motion;
  bool _moving = false;
  final List<int> _pendingPicks = [];
  String? _feedback;
  Timer? _feedbackTimer;

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    _motionClock.dispose();
    super.dispose();
  }

  void _say(String message) {
    _feedbackTimer?.cancel();
    setState(() => _feedback = message);
    _feedbackTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _feedback = null);
    });
  }

  Future<void> _pick(int id, {bool reserve = false}) async {
    final c = widget.c;
    if (_moving) {
      if (!reserve &&
          !c.paused &&
          !c.state.terminal &&
          c.error == null &&
          !c.awaitingRescue &&
          stackMatchAvailable(c.state).contains(id) &&
          !_pendingPicks.contains(id)) {
        _pendingPicks.add(id);
        // A new tap lands the previous visual immediately. Writes remain
        // serialized below; the next tap is never lost while saving.
        _motionClock.stop(canceled: false);
        _motionClock.value = 1;
      }
      return;
    }
    if (!c.canInput) return;
    final tiles = c.state.data['tiles'] as List;
    final tile = tiles.firstWhere((t) => t['id'] == id) as Map;
    final root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    final source =
        _tileKeys[id]?.currentContext?.findRenderObject() as RenderBox?;
    final oldTray = ints(c.state.data['tray']);
    final sameKind = oldTray.lastIndexWhere(
      (other) =>
          (tiles.firstWhere((t) => t['id'] == other) as Map)['kind'] ==
          tile['kind'],
    );
    final targetIndex = sameKind < 0 ? oldTray.length : sameKind + 1;
    final target =
        _slotKeys[targetIndex.clamp(0, 6)].currentContext?.findRenderObject()
            as RenderBox?;
    final revision = c.state.revision;
    final from = root != null && source != null
        ? source.localToGlobal(Offset.zero, ancestor: root) & source.size
        : null;
    final to = root != null && target != null
        ? target.localToGlobal(Offset.zero, ancestor: root) & target.size
        : null;
    final inserted = [...oldTray]..insert(targetIndex, id);
    final matches = inserted
        .where(
          (other) =>
              tiles.firstWhere((t) => t['id'] == other)['kind'] == tile['kind'],
        )
        .toSet();
    final matched = matches.length == 3;
    final animate =
        _pendingPicks.isEmpty &&
        from != null &&
        to != null &&
        !c.model.reducedMotion &&
        !MediaQuery.disableAnimationsOf(context);
    setState(() {
      _moving = true;
      if (animate) {
        _motion = _PickMotion(
          id: id,
          kind: tile['kind'] as int,
          from: from,
          to: to,
          viewport: root!.size,
          removedBefore: c.state.data['removed'] as int,
          before: oldTray,
          inserted: inserted,
          matches: matched ? matches : const {},
        );
      }
    });
    // Keep the board mounted through the final triple / seventh-card landing.
    // Rules and saving still commit immediately, independently of the animation.
    widget.onAnimating?.call(animate);
    final animation = animate
        ? (_motionClock..duration = _motion!.duration).forward(from: 0)
        : null;
    try {
      await c.command(reserve ? 'returnTile' : 'pick', {'id': id});
      if (!mounted) return;
      if (c.state.revision == revision || c.paused || c.error != null) return;
      await animation?.orCancel;
      if (!mounted) return;
      _say(matched ? '三只萌宠一起回家啦！' : '继续寻找相同的萌宠');
    } on TickerCanceled {
      // Pausing or leaving removes this view; the committed move is preserved.
    } finally {
      if (mounted) {
        _motionClock.stop();
        setState(() {
          _motion = null;
          _moving = false;
        });
        widget.onAnimating?.call(false);
        if (c.canInput && _pendingPicks.isNotEmpty) {
          final available = stackMatchAvailable(c.state);
          _pendingPicks.removeWhere((id) => !available.contains(id));
          if (_pendingPicks.isNotEmpty) {
            unawaited(_pick(_pendingPicks.removeAt(0)));
          }
        } else {
          _pendingPicks.clear();
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, d = c.state.data;
    final tiles = (d['tiles'] as List).cast<Json>();
    final remaining = ints(d['remaining']).toSet();
    final tray = ints(d['tray']), reserve = ints(d['reserve']);
    final available = stackMatchAvailable(c.state).toSet();
    return LayoutBuilder(
      builder: (context, box) {
        final motion = _motion;
        if (motion != null && motion.viewport != box.biggest) {
          // A resize invalidates captured flight coordinates. Show the saved
          // position instead of landing at the old screen's slot coordinates.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && identical(_motion, motion)) {
              _motionClock.stop();
              setState(() => _motion = null);
            }
          });
        }
        final compact = box.maxHeight < 440;
        final sideWidth = math.min(compact ? 250.0 : 306.0, box.maxWidth * .31);
        final trayHeight = compact ? 62.0 : 106.0;
        return Stack(
          key: _rootKey,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: ToyCard(
                          color: _pale,
                          depth: 4,
                          radius: 22,
                          padding: EdgeInsets.all(compact ? 7 : 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!compact) ...[
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.pets_rounded,
                                      size: 16,
                                      color: coral,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        c.state.config.mode == 'tutorial'
                                            ? '新手教学 · 先拿未被遮挡的牌'
                                            : '第${c.state.config.level}关 · ${d['levelName']}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (!compact)
                                      const Text(
                                        '移开上层，解锁下面的萌宠',
                                        style: TextStyle(fontSize: 11),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                              ],
                              Expanded(
                                child: _TileField(
                                  key: const ValueKey('stack-board-viewport'),
                                  tiles: tiles,
                                  remaining: remaining,
                                  width: (d['width'] as num).toDouble(),
                                  height: (d['height'] as num).toDouble(),
                                  canInput:
                                      c.canInput ||
                                      (_moving &&
                                          !c.paused &&
                                          !c.state.terminal &&
                                          !c.awaitingRescue &&
                                          c.error == null),
                                  tileKeys: _tileKeys,
                                  reducedMotion: c.model.reducedMotion,
                                  onTap: (id) {
                                    if (available.contains(id)) {
                                      unawaited(_pick(id));
                                    } else {
                                      _say('这张牌被挡住了，先移开上面的牌');
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: compact ? 10 : 20),
                      SizedBox(
                        height: trayHeight,
                        child: _tray(tray, tiles, compact),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: compact ? 12 : 20),
                SizedBox(
                  width: sideWidth,
                  child: AnimatedBuilder(
                    animation: _motionClock,
                    builder: (context, _) =>
                        _sidebar(compact, tiles, reserve, tray),
                  ),
                ),
              ],
            ),
            if (_motion case final motion?)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: AnimatedBuilder(
                      animation: _motionClock,
                      builder: (context, child) {
                        final ms = motion.milliseconds(_motionClock.value);
                        if (ms >= _PickMotion.arriveAt) return const SizedBox();
                        final travel = Curves.easeInOutCubic.transform(
                          _phase(ms, 55, _PickMotion.arriveAt),
                        );
                        final arc = math.sin(travel * math.pi);
                        final rect = Rect.lerp(
                          motion.from,
                          motion.to,
                          travel,
                        )!.shift(Offset(0, -32 * arc));
                        final press = math.sin(_phase(ms, 0, 55) * math.pi);
                        return Stack(
                          children: [
                            Positioned.fromRect(
                              rect: rect,
                              child: Transform.rotate(
                                angle:
                                    arc *
                                    .055 *
                                    (motion.to.center.dx >=
                                            motion.from.center.dx
                                        ? 1
                                        : -1),
                                child: Transform.scale(
                                  scale: 1 - .08 * press + .05 * arc,
                                  child: _AnimalTile(
                                    key: const ValueKey('stack-pick-flight'),
                                    kind: motion.kind,
                                    highlight: true,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _tray(List<int> tray, List<Json> tiles, bool compact) =>
      AnimatedBuilder(
        animation: _motionClock,
        builder: (context, _) => _trayFrame(tray, tiles, compact),
      );

  Widget _trayFrame(List<int> actualTray, List<Json> tiles, bool compact) {
    final motion = _motion;
    final ms = motion?.milliseconds(_motionClock.value) ?? 0;
    final tray = motion == null
        ? actualTray
        : ms < _PickMotion.arriveAt
        ? motion.before
        : ms < _PickMotion.clearEnd
        ? motion.inserted
        : motion.after;
    final warning = tray.length >= 6
        ? coral
        : tray.length >= 5
        ? sun
        : mint;
    final slots = LayoutBuilder(
      builder: (context, box) {
        final slotWidth = (box.maxWidth - 6 * 7) / 7;
        final stride = slotWidth + 7;
        final visible = motion?.inserted ?? actualTray;
        final clearing = motion != null && motion.matches.isNotEmpty;
        final centerIndex = clearing
            ? motion.matches
                      .map(motion.inserted.indexOf)
                      .reduce((a, b) => a + b) /
                  3
            : 0.0;
        final clear = _phase(ms, _PickMotion.clearStart, _PickMotion.clearEnd);
        final compacting = Curves.easeOutCubic.transform(
          _phase(ms, _PickMotion.clearEnd, _PickMotion.finishAt),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++) ...[
                    if (i > 0) const SizedBox(width: 7),
                    Expanded(
                      child: SizedBox(
                        key: ValueKey('stack-tray-slot-$i'),
                        child: _EmptySlot(
                          key: _slotKeys[i],
                          number: i + 1,
                          danger: i == 6 && tray.length >= 5,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            for (final id in visible)
              if (!(motion?.id == id && ms < _PickMotion.arriveAt) &&
                  !(clearing && motion.matches.contains(id) && clear >= 1))
                Builder(
                  builder: (context) {
                    final index = visible.indexOf(id);
                    final matching = clearing && motion.matches.contains(id);
                    var x = index * stride, scale = 1.0, opacity = 1.0, y = 0.0;
                    if (motion != null) {
                      final oldIndex = motion.before.indexOf(id);
                      if (oldIndex >= 0 && ms < _PickMotion.arriveAt) {
                        final shift = Curves.easeOutCubic.transform(
                          _phase(ms, 55, _PickMotion.arriveAt),
                        );
                        x = (oldIndex + (index - oldIndex) * shift) * stride;
                      }
                      if (id == motion.id && ms < _PickMotion.clearStart) {
                        scale +=
                            .08 *
                            math.sin(
                              _phase(ms, _PickMotion.arriveAt, 350) * math.pi,
                            );
                      }
                      if (matching && clear > 0) {
                        final gather = Curves.easeInCubic.transform(clear);
                        x += (centerIndex * stride - x) * gather * .72;
                        y = -10 * math.sin(clear * math.pi);
                        scale =
                            (1 +
                                .1 * math.sin(_phase(clear, 0, .3) * math.pi)) *
                            (1 - .88 * Curves.easeInCubic.transform(clear));
                        opacity = 1 - _phase(clear, .25, 1);
                      } else if (!matching && compacting > 0) {
                        x +=
                            (motion.after.indexOf(id) - index) *
                            stride *
                            compacting;
                      }
                    }
                    return Positioned(
                      left: x,
                      top: y,
                      width: slotWidth,
                      height: box.maxHeight,
                      child: Transform.scale(
                        scale: scale,
                        child: Opacity(
                          opacity: opacity,
                          child: _AnimalTile(
                            key: ValueKey('stack-tray-card-$id'),
                            kind:
                                tiles.firstWhere((t) => t['id'] == id)['kind']
                                    as int,
                            highlight: matching && ms >= _PickMotion.arriveAt,
                          ),
                        ),
                      ),
                    );
                  },
                ),
            if (clearing &&
                ms >= _PickMotion.clearStart &&
                ms < _PickMotion.finishAt)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    key: const ValueKey('stack-match-burst'),
                    painter: _MatchBurstPainter(
                      center: Offset(
                        centerIndex * stride + slotWidth / 2,
                        box.maxHeight / 2,
                      ),
                      progress: _phase(
                        ms,
                        _PickMotion.clearStart,
                        _PickMotion.finishAt,
                      ),
                      radius: math.min(slotWidth, box.maxHeight) * .65,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
    return ToyCard(
      key: _trayKey,
      radius: 20,
      depth: 4,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 16,
        vertical: compact ? 5 : 8,
      ),
      child: compact
          ? Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        '收集槽',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${tray.length}/7',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          color: tray.length >= 6
                              ? const Color(0xFFAB341B)
                              : ink,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(child: slots),
              ],
            )
          : Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.circle, color: warning, size: 10),
                    const SizedBox(width: 6),
                    Text(
                      '收集槽 ${tray.length}/7',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      tray.length >= 6 ? '仅剩1格' : '三张相同自动消除',
                      style: TextStyle(
                        fontSize: 11,
                        color: tray.length >= 6 ? const Color(0xFFAB341B) : ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Expanded(child: slots),
              ],
            ),
    );
  }

  Widget _sidebar(
    bool compact,
    List<Json> tiles,
    List<int> reserve,
    List<int> actualTray,
  ) {
    final c = widget.c, d = c.state.data;
    final motion = _motion;
    final ms = motion?.milliseconds(_motionClock.value) ?? 0;
    final tray = motion == null
        ? actualTray
        : ms < _PickMotion.arriveAt
        ? motion.before
        : ms < _PickMotion.clearEnd
        ? motion.inserted
        : motion.after;
    final total = d['total'] as int;
    final removed = motion != null && ms < _PickMotion.clearEnd
        ? motion.removedBefore
        : d['removed'] as int;
    final input = c.canInput && !_moving;
    Widget tool(
      String label,
      IconData icon,
      Color color,
      bool allowed,
      String command,
    ) => _ActionButton(
      label,
      key: ValueKey('stack-tool-$command'),
      dense: compact,
      icon: icon,
      color: color,
      onPressed: input && allowed ? () => c.command(command) : null,
    );
    final undo = tool(
      '撤回 ${3 - (d['undos'] as int)}',
      Icons.undo_rounded,
      sun,
      stackMatchCanUndo(c.state),
      'undo',
    );
    final shuffle = tool(
      c.thinking ? '洗牌中' : '洗牌 ${3 - (d['shuffles'] as int? ?? 0)}',
      Icons.shuffle_rounded,
      sky,
      stackMatchCanShuffle(c.state),
      'shuffle',
    );
    final stash = tool(
      '暂存 ${1 - (d['stashes'] as int)}',
      Icons.move_to_inbox_outlined,
      mint,
      stackMatchCanStash(c.state),
      'stash',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ToyCard(
          radius: 20,
          depth: 4,
          padding: EdgeInsets.all(compact ? 8 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compact) ...[
                Text(
                  c.state.config.mode == 'tutorial'
                      ? '新手教学'
                      : '${_tierNames[c.state.config.difficulty]} · 第${c.state.config.level}关',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              if (!compact) ...[
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '对局目标与进度',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Icon(
                      c.state.assisted
                          ? Icons.auto_fix_high_rounded
                          : Icons.verified_outlined,
                      color: c.state.assisted ? coral : mint,
                      size: 22,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '消除 $removed/$total',
                      style: TextStyle(
                        fontSize: compact ? 12 : 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    '余 ${total - removed} 张',
                    style: TextStyle(
                      fontSize: compact ? 11 : 13,
                      color: coral,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: removed / total,
                  minHeight: compact ? 6 : 9,
                  color: mint,
                  backgroundColor: _pale,
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 7),
                Text(
                  '${c.state.assisted ? '辅助' : '独立'}对局 · 完成 ${(removed * 100 / total).round()}%',
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ],
          ),
        ),
        SizedBox(height: compact ? 9 : 18),
        ToyCard(
          radius: 20,
          depth: 4,
          padding: EdgeInsets.all(compact ? 7 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '临时暂存 · 点击归还',
                style: TextStyle(
                  fontSize: compact ? 11 : 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              SizedBox(
                height: compact ? 44 : 64,
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 7),
                      Expanded(
                        child: SizedBox(
                          key: ValueKey('stack-reserve-slot-$i'),
                          child: i < reserve.length
                              ? _AnimalTile(
                                  key: _tileKeys.putIfAbsent(
                                    reserve[i],
                                    GlobalKey.new,
                                  ),
                                  kind:
                                      tiles.firstWhere(
                                            (t) => t['id'] == reserve[i],
                                          )['kind']
                                          as int,
                                  onTap: input && tray.length < 7
                                      ? () => _pick(reserve[i], reserve: true)
                                      : null,
                                  semantics:
                                      '归还${stackMatchAnimalNames[tiles.firstWhere((t) => t['id'] == reserve[i])['kind'] as int]}',
                                )
                              : _EmptySlot(number: i + 1),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(height: 8),
                const Text('暂存区的牌也要全部消除才能通关', style: TextStyle(fontSize: 11)),
              ],
            ],
          ),
        ),
        SizedBox(height: compact ? 9 : 18),
        if (compact) ...[
          Row(
            children: [
              Expanded(child: undo),
              const SizedBox(width: 7),
              Expanded(child: shuffle),
              const SizedBox(width: 7),
              Expanded(child: stash),
            ],
          ),
        ] else ...[
          undo,
          const SizedBox(height: 10),
          shuffle,
          const SizedBox(height: 10),
          stash,
        ],
        if (!compact) ...[
          const SizedBox(height: 14),
          Expanded(
            child: ToyCard(
              radius: 18,
              depth: 4,
              padding: const EdgeInsets.all(12),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '收集槽剩余 ${7 - tray.length} 格',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      c.notice ?? _feedback ?? '留好空位，让相同的萌宠一起回家',
                      style: const TextStyle(fontSize: 11),
                    ),
                    TextButton(
                      onPressed: widget.onRules,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 44),
                        padding: EdgeInsets.zero,
                      ),
                      child: const Text(
                        '玩法与奖励',
                        style: TextStyle(fontSize: 12, color: ink),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ] else if (c.notice != null || _feedback != null) ...[
          const SizedBox(height: 6),
          Expanded(
            child: SingleChildScrollView(
              child: Text(
                c.notice ?? _feedback!,
                style: const TextStyle(fontSize: 11),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

double _phase(double value, num start, num end) =>
    ((value - start) / (end - start)).clamp(0.0, 1.0);

class _PickMotion {
  static const arriveAt = 285.0;
  static const clearStart = 395.0;
  static const clearEnd = 585.0;
  static const finishAt = 705.0;
  final Rect from, to;
  final Size viewport;
  final int id, kind, removedBefore;
  final List<int> before, inserted;
  final Set<int> matches;
  late final List<int> after = inserted
      .where((id) => !matches.contains(id))
      .toList();
  _PickMotion({
    required this.id,
    required this.kind,
    required this.from,
    required this.to,
    required this.viewport,
    required this.removedBefore,
    required this.before,
    required this.inserted,
    required this.matches,
  });
  Duration get duration =>
      Duration(milliseconds: matches.isEmpty ? 350 : finishAt.toInt());
  double milliseconds(double progress) => progress * duration.inMilliseconds;
}

class _MatchBurstPainter extends CustomPainter {
  final Offset center;
  final double progress, radius;
  const _MatchBurstPainter({
    required this.center,
    required this.progress,
    required this.radius,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final spread = Curves.easeOutCubic.transform(progress);
    final fade = 1 - Curves.easeInQuad.transform(progress);
    final ring = Paint()
      ..color = sun.withValues(alpha: fade * .75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * fade;
    canvas.drawCircle(center, radius * (.4 + spread), ring);
    const colors = [sun, coral, mint, sky];
    for (var i = 0; i < 10; i++) {
      final angle = i * math.pi * 2 / 10 - math.pi / 2;
      final point =
          center +
          Offset(math.cos(angle), math.sin(angle)) *
              radius *
              (.3 + spread * 1.25);
      final r = (i.isEven ? 5.0 : 3.5) * fade;
      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: fade);
      if (i.isOdd) {
        canvas.drawCircle(point, r, paint);
      } else {
        final star = Path();
        for (var n = 0; n < 8; n++) {
          final a = n * math.pi / 4 + angle;
          final length = n.isEven ? r : r * .35;
          final p = point + Offset(math.cos(a), math.sin(a)) * length;
          if (n == 0) {
            star.moveTo(p.dx, p.dy);
          } else {
            star.lineTo(p.dx, p.dy);
          }
        }
        canvas.drawPath(star..close(), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_MatchBurstPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      center != oldDelegate.center ||
      radius != oldDelegate.radius;
}

class _ActionButton extends StatelessWidget {
  final bool dense;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;
  const _ActionButton(
    this.label, {
    super.key,
    this.dense = false,
    required this.icon,
    required this.color,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    child: Material(
      color: onPressed == null ? const Color(0xFFF1F2F4) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: onPressed == null ? const Color(0xFF9DA7B7) : ink,
          width: 2,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onPressed,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Row(
              children: [
                if (!dense)
                  Icon(
                    icon,
                    size: 21,
                    color: onPressed == null ? const Color(0xFF8390A1) : ink,
                  ),
                if (!dense) const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    label,
                    textAlign: dense ? TextAlign.center : TextAlign.start,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: onPressed == null ? const Color(0xFF6E7A8B) : ink,
                    ),
                  ),
                ),
                if (!dense)
                  Container(
                    width: 7,
                    height: 20,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _TileField extends StatelessWidget {
  final List<Json> tiles;
  final Set<int> remaining;
  final double width, height;
  final bool preview, canInput, reducedMotion;
  final ValueChanged<int>? onTap;
  final Map<int, GlobalKey>? tileKeys;
  const _TileField({
    super.key,
    required this.tiles,
    required this.remaining,
    required this.width,
    required this.height,
    this.preview = false,
    this.canInput = true,
    this.reducedMotion = false,
    this.onTap,
    this.tileKeys,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final fit = math.min(
        (box.maxWidth - 6) / width,
        (box.maxHeight - 6) / height,
      );
      final unit = preview ? math.max(1.0, fit) : math.max(44.0, fit);
      final boardWidth = width * unit, boardHeight = height * unit;
      final needsPan = boardWidth > box.maxWidth || boardHeight > box.maxHeight;
      final activeTiles =
          tiles.where((t) => remaining.contains(t['id'])).toList()
            ..sort((a, b) => (a['layer'] as int).compareTo(b['layer'] as int));
      Widget field = SizedBox(
        width: math.max(boardWidth + 4, box.maxWidth),
        height: math.max(boardHeight + 5, box.maxHeight),
        child: Center(
          child: SizedBox(
            width: boardWidth,
            height: boardHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final tile in activeTiles)
                  Positioned(
                    key: ValueKey('stack-board-tile-${tile['id']}'),
                    left: (tile['x'] as num).toDouble() * unit,
                    top: (tile['y'] as num).toDouble() * unit,
                    width: unit,
                    height: unit,
                    child: _AnimalTile(
                      key: tileKeys?.putIfAbsent(
                        tile['id'] as int,
                        GlobalKey.new,
                      ),
                      kind: tile['kind'] as int,
                      blocked: (tile['blockers'] as List).any(
                        remaining.contains,
                      ),
                      semantics:
                          '${stackMatchAnimalNames[tile['kind'] as int]} ${(tile['blockers'] as List).any(remaining.contains) ? '被遮挡' : '可拿取'}',
                      onTap: !preview && canInput
                          ? () => onTap?.call(tile['id'] as int)
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      if (needsPan) {
        field = SingleChildScrollView(
          key: const ValueKey('stack-board-pan-y'),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: field,
          ),
        );
      }
      return ClipRect(child: field);
    },
  );
}

class _AnimalTile extends StatelessWidget {
  final int kind;
  final bool blocked, highlight;
  final VoidCallback? onTap;
  final String? semantics;
  const _AnimalTile({
    super.key,
    required this.kind,
    this.blocked = false,
    this.highlight = false,
    this.onTap,
    this.semantics,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    label: semantics ?? stackMatchAnimalNames[kind],
    button: onTap != null,
    enabled: !blocked,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: blocked ? const Color(0xFFB7B6AF) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: highlight ? coral : ink,
            width: highlight ? 3 : 2,
          ),
          boxShadow: [
            BoxShadow(
              color: blocked
                  ? const Color(0xFF72756F)
                  : highlight
                  ? coral
                  : sun,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Opacity(
                opacity: blocked ? .38 : 1,
                child: StackMatchAnimalArt(kind: kind),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _EmptySlot extends StatelessWidget {
  final int number;
  final bool danger;
  const _EmptySlot({super.key, required this.number, this.danger = false});
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: danger ? const Color(0xFFFFF0EA) : const Color(0xFFF5EFE1),
      borderRadius: BorderRadius.circular(11),
      border: Border.all(
        color: danger ? coral : const Color(0xFFC9BFAE),
        width: 1.5,
      ),
    ),
    child: Center(
      child: Text(
        '$number',
        style: TextStyle(
          fontSize: 11,
          color: danger ? coral : const Color(0xFF9A9489),
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}

class StackMatchResult extends StatelessWidget {
  final PlayController c;
  final bool preparing;
  final String? nextError;
  final Future<void> Function() onHome, onNext, onRecords;
  const StackMatchResult({
    super.key,
    required this.c,
    this.preparing = false,
    this.nextError,
    required this.onHome,
    required this.onNext,
    required this.onRecords,
  });

  @override
  Widget build(BuildContext context) {
    final s = c.state, d = s.data;
    final won = s.outcome == 'won';
    final tutorial = s.config.mode == 'tutorial';
    final receipt = c.receipt;
    final rows = receipt?['results'] as List?;
    final result = rows?.isNotEmpty == true ? rows!.first as Map : null;
    final breakdown = result?['breakdown'] as Map? ?? const {};
    final claimed = result?['alreadyClaimed'] as List? ?? const [];
    final used =
        (d['undos'] as int) +
        (d['shuffles'] as int? ?? 0) +
        (d['hints'] as int? ?? 0) +
        (d['stashes'] as int);
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxHeight < 450;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1060),
            child: ToyCard(
              key: const ValueKey('game-overlay-card'),
              radius: 24,
              padding: EdgeInsets.all(compact ? 12 : 24),
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      key: const ValueKey('game-overlay-scroll'),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (!compact) ...[
                                Expanded(
                                  flex: 4,
                                  child: SizedBox(
                                    height: 180,
                                    child: _ResultIllustration(won: won),
                                  ),
                                ),
                                const SizedBox(width: 24),
                              ],
                              Expanded(
                                flex: 6,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      won
                                          ? '叠得漂亮！'
                                          : s.outcome == 'abandoned'
                                          ? '本局已放弃'
                                          : '下次一定更棒！',
                                      style: TextStyle(
                                        fontSize: compact ? 22 : 34,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${tutorial ? '新手教学' : '${_tierNames[s.config.difficulty]} · 第${s.config.level}关'} · ${won ? '萌宠全部回家啦' : '已消除 ${d['removed']}/${d['total']} 张'}',
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                    if (won)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: Tag(
                                          s.assisted ? '辅助通关' : '独立通关',
                                          color: s.assisted ? sky : mint,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: compact ? 14 : 24),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ToyCard(
                                  color: const Color(0xFFF5F8FC),
                                  radius: 18,
                                  depth: 3,
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '本局表现',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Wrap(
                                        spacing: 18,
                                        runSpacing: 10,
                                        children: [
                                          _metric(
                                            '用时',
                                            durationLabel(c.session.durationMs),
                                          ),
                                          _metric('取牌', '${d['moves'] ?? 0}次'),
                                          _metric('道具', '$used次'),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: ToyCard(
                                  color: const Color(0xFFFFF9ED),
                                  radius: 18,
                                  depth: 3,
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        '本次家庭积分',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        c.saved
                                            ? '+${result?['reward'] ?? 0} 分'
                                            : '等待保存',
                                        style: TextStyle(
                                          fontSize: compact ? 25 : 34,
                                          fontWeight: FontWeight.w900,
                                          color: coral,
                                        ),
                                      ),
                                      for (final item in breakdown.entries)
                                        Text(
                                          '${item.key} +${item.value}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      if (tutorial)
                                        const Text(
                                          '教学关不计家庭积分',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      if (claimed.isNotEmpty)
                                        const Text(
                                          '本关部分或全部奖励已领取，成绩仍保存。',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Text(
                            c.saved
                                ? '记录已保存 · 重玩可刷新个人纪录'
                                : c.error == null
                                ? '正在保存本局纪录…'
                                : '保存失败，积分尚未计入：${c.error}',
                            style: TextStyle(
                              fontSize: 12,
                              color: c.error != null
                                  ? const Color(0xFFB02D19)
                                  : ink,
                            ),
                          ),
                          if (c.saved && c.notice != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              c.notice!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF78611A),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (nextError != null) ...[
                    Text(
                      '$nextError\n本关通关记录已保存，可重试或返回大厅继续对局。',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFB43D24)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (c.error != null) ...[
                    ToyButton('重新保存', onPressed: c.busy ? null : c.settle),
                    const SizedBox(height: 10),
                  ],
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: SizedBox(
                        width: double.infinity,
                        height: compact ? 52 : 64,
                        child: ElevatedButton.icon(
                          key: const ValueKey('stack-next-primary'),
                          onPressed: c.saved && !preparing ? onNext : null,
                          icon: const Icon(
                            Icons.arrow_forward_rounded,
                            size: 28,
                          ),
                          label: Text(
                            preparing
                                ? '正在准备…'
                                : won && !tutorial && s.config.level < 5
                                ? '下一关'
                                : '选择关卡',
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: coral,
                            foregroundColor: ink,
                            textStyle: const TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                            ),
                            elevation: 4,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: const BorderSide(color: ink, width: 3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: ToyButton(
                          '返回大厅',
                          color: Colors.white,
                          icon: Icons.home_outlined,
                          onPressed: c.saved && !preparing ? onHome : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: ToyButton(
                          '查看纪录',
                          color: Colors.white,
                          icon: Icons.history_rounded,
                          onPressed: c.saved && !preparing ? onRecords : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _metric(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      Text(
        value,
        style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
      ),
    ],
  );
}

class _ResultIllustration extends StatelessWidget {
  final bool won;
  const _ResultIllustration({required this.won});
  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 240,
      height: 150,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 24,
            top: 25,
            width: 80,
            height: 96,
            child: Transform.rotate(
              angle: -.18,
              child: const _AnimalTile(kind: 1),
            ),
          ),
          const Positioned(
            left: 82,
            top: 10,
            width: 80,
            height: 96,
            child: _AnimalTile(kind: 0),
          ),
          Positioned(
            right: 20,
            top: 30,
            width: 80,
            height: 96,
            child: Transform.rotate(
              angle: .18,
              child: const _AnimalTile(kind: 2),
            ),
          ),
          Positioned(
            bottom: 0,
            child: Icon(
              won ? Icons.emoji_events_rounded : Icons.favorite_rounded,
              size: 72,
              color: won ? sun : coral,
            ),
          ),
        ],
      ),
    ),
  );
}
