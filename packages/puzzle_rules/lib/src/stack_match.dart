part of '../puzzle_rules.dart';

const stackMatchLevelVersion = 'stack-v2';

/// Geometry and pattern variety increase within each five-stage tier.
class StackMatchProfile {
  final List<int> layerCounts;
  final int columns, kinds;
  const StackMatchProfile(this.layerCounts, this.columns, this.kinds);
  int get total => layerCounts.fold(0, (sum, count) => sum + count);
  int get layers => layerCounts.length;
}

const _stackProfiles = [
  [
    StackMatchProfile([12, 12], 4, 4),
    StackMatchProfile([15, 15], 5, 4),
    StackMatchProfile([18, 18], 6, 5),
    StackMatchProfile([21, 21], 7, 5),
    StackMatchProfile([24, 24], 8, 6),
  ],
  [
    StackMatchProfile([16, 16, 16], 6, 5),
    StackMatchProfile([18, 18, 18], 6, 6),
    StackMatchProfile([21, 21, 21], 7, 6),
    StackMatchProfile([24, 24, 24], 8, 7),
    StackMatchProfile([27, 27, 27], 9, 8),
  ],
  [
    StackMatchProfile([18, 18, 18, 18], 6, 6),
    StackMatchProfile([24, 24, 21, 21], 8, 7),
    StackMatchProfile([27, 27, 27, 27], 9, 8),
    StackMatchProfile([33, 33, 30, 30], 11, 9),
    StackMatchProfile([36, 36, 36, 36], 12, 9),
  ],
];

StackMatchProfile stackMatchProfile(GameConfig config) {
  if (config.game != Game.stackMatch) throw ArgumentError('需要叠叠消配置');
  if (!['stack-v1', stackMatchLevelVersion].contains(config.levelVersion)) {
    throw ArgumentError('此叠叠消关卡版本不支持新开局');
  }
  if (config.mode == 'tutorial') return const StackMatchProfile([8, 4], 4, 4);
  if (config.levelVersion == 'stack-v1') {
    return const [
      StackMatchProfile([18, 18], 6, 6),
      StackMatchProfile([24, 24, 24], 8, 8),
      StackMatchProfile([27, 27, 27, 27], 9, 9),
    ][config.difficulty];
  }
  return _stackProfiles[config.difficulty][config.level - 1];
}

/// Progress is supplied by committed results, independently of assistance or
/// layout version. A historical later-stage win cannot skip missing stages.
class StackMatchProgress {
  final Map<int, Set<int>> completed;
  const StackMatchProgress.empty() : completed = const {};
  StackMatchProgress(Map<int, Set<int>> completed)
    : completed = Map.unmodifiable({
        for (final entry in completed.entries)
          entry.key: Set<int>.unmodifiable(entry.value),
      });

  int unlockedThrough(int difficulty) {
    var level = 1;
    while (level < 5 && isCompleted(difficulty, level)) {
      level++;
    }
    return level;
  }

  bool isCompleted(int difficulty, int level) =>
      completed[difficulty]?.contains(level) ?? false;
  bool isUnlocked(int difficulty, int level) =>
      level >= 1 && level <= unlockedThrough(difficulty);
}

/// Tile coordinates are measured in tile widths/heights. A tile is a 1×1 box.
/// This versioned catalogue is deterministic; a session seed does not change it.
class StackMatchLevel {
  final String id, name, version;
  final List<Json> tiles;
  final List<int> solution;
  final double width, height;

  StackMatchLevel({
    required this.id,
    required this.name,
    required this.version,
    required List<Json> tiles,
    required List<int> solution,
    required this.width,
    required this.height,
  }) : tiles = List.unmodifiable(tiles.map((tile) => _freeze(tile) as Json)),
       solution = List.unmodifiable(solution);
}

const stackMatchAnimalNames = [
  '狐狸',
  '熊猫',
  '兔子',
  '猫咪',
  '小鸭',
  '青蛙',
  '猫头鹰',
  '小狗',
  '小熊',
];
const _stackLevelNames = [
  ['花园初见', '树荫寻友', '溪边聚会', '森林小径', '萌宠乐园'],
  ['草地派对', '树屋来客', '溪谷探险', '花丛捉迷藏', '森林庆典'],
  ['云端小岛', '层林秘境', '星光迷宫', '彩虹山谷', '萌宠大团圆'],
];

final _stackCatalogue = <String, StackMatchLevel>{};

StackMatchLevel stackMatchLevel(GameConfig config) {
  if (config.game != Game.stackMatch) {
    throw ArgumentError('需要叠叠消配置');
  }
  stackMatchProfile(config); // Validate before consulting the catalogue cache.
  final tutorial = config.mode == 'tutorial';
  final id = tutorial ? 'tutorial' : 'd${config.difficulty}-l${config.level}';
  return _stackCatalogue.putIfAbsent(
    '${config.levelVersion}:$id',
    () => _buildStackLevel(config, id),
  );
}

StackMatchLevel _buildStackLevel(GameConfig config, String id) {
  final tutorial = config.mode == 'tutorial';
  final difficulty = config.difficulty, variant = config.level - 1;
  final profile = stackMatchProfile(config);
  final counts = profile.layerCounts;
  final columns = profile.columns, kinds = profile.kinds;
  final total = profile.total;
  final rng = SeededRandom(310519 + difficulty * 2137 + variant * 8311);
  final tiles = <Json>[];
  for (var layer = 0; layer < counts.length; layer++) {
    // Gentle diagonal offsets expose the depth, without overlapping peers.
    // Alternate the diagonal per fixed level to vary the blocker graph.
    final xShift = (variant.isEven ? layer : counts.length - 1 - layer) * .29;
    final yShift = layer * .27;
    for (var position = 0; position < counts[layer]; position++) {
      final row = position ~/ columns;
      final column = position % columns;
      tiles.add({
        'id': tiles.length,
        'kind': 0,
        'x': column * 1.06 + xShift,
        'y': row * 1.06 + yShift,
        'layer': layer,
        'blockers': <int>[],
      });
    }
  }
  for (final tile in tiles) {
    tile['blockers'] = [
      for (final above in tiles)
        if ((above['layer'] as int) > (tile['layer'] as int) &&
            ((above['x'] as num) - (tile['x'] as num)).abs() < 1 - 1e-9 &&
            ((above['y'] as num) - (tile['y'] as num)).abs() < 1 - 1e-9)
          above['id'] as int,
    ];
  }

  // First create a legal topological removal path through the geometry.
  // Then assign patterns along that path, with progressively more interleaving.
  // This is a constructive witness, not an unverified random shuffle.
  final remaining = {for (var id = 0; id < total; id++) id};
  final solution = <int>[];
  while (remaining.isNotEmpty) {
    final available = remaining.where((id) {
      return !(tiles[id]['blockers'] as List).any(remaining.contains);
    }).toList();
    final selected = available[rng.next(available.length)];
    solution.add(selected);
    remaining.remove(selected);
  }
  final kindOrder = List.generate(kinds, (i) => i);
  rng.shuffle(kindOrder);
  final pattern = <int>[];
  if (tutorial) {
    // Four triples: first a gentle pair, then an interleaved six-slot lesson.
    pattern.addAll([0, 1, 0, 1, 0, 1, 2, 3, 2, 3, 2, 3]);
  } else if (config.levelVersion == stackMatchLevelVersion) {
    final triples = total ~/ 3;
    for (var group = 0; group < triples;) {
      final batch = math.min(
        config.level == 1
            ? 1
            : config.level <= 3
            ? 2
            : 3,
        triples - group,
      );
      final a = kindOrder[group % kinds];
      final b = kindOrder[(group + 1) % kinds];
      final c = kindOrder[(group + 2) % kinds];
      pattern.addAll(switch (batch) {
        1 => [a, a, a],
        2 => config.level == 2 ? [a, b, a, a, b, b] : [a, b, a, b, a, b],
        _ =>
          config.level == 4
              ? [a, b, c, a, b, a, b, c, c]
              : [a, b, c, a, b, c, a, b, c],
      });
      group += batch;
    }
  } else {
    final triples = total ~/ 3;
    for (var group = 0; group < triples; group += 3) {
      final a = kindOrder[group % kinds];
      final b = kindOrder[(group + 1) % kinds];
      final c = kindOrder[(group + 2) % kinds];
      pattern.addAll(
        rng.next(2) == 0
            ? [a, b, a, c, b, c, a, b, c]
            : [a, b, c, b, a, c, b, a, c],
      );
    }
  }
  for (var index = 0; index < solution.length; index++) {
    tiles[solution[index]]['kind'] = pattern[index];
  }
  return StackMatchLevel(
    id: id,
    name: tutorial ? '萌宠初见' : _stackLevelNames[difficulty][variant],
    version: config.levelVersion,
    tiles: tiles,
    solution: solution,
    width: tiles.map((t) => (t['x'] as num).toDouble() + 1).reduce(math.max),
    height: tiles.map((t) => (t['y'] as num).toDouble() + 1).reduce(math.max),
  );
}

Json _createStackMatch(GameConfig config) {
  final level = stackMatchLevel(config);
  return {
    'levelId': level.id,
    'levelName': level.name,
    'levelVersion': level.version,
    'tiles': level.tiles,
    'solution': level.solution,
    'width': level.width,
    'height': level.height,
    'remaining': [for (final tile in level.tiles) tile['id']],
    'tray': <int>[],
    'reserve': <int>[],
    'removed': 0,
    'total': level.tiles.length,
    'undos': 0,
    'stashes': 0,
    'shuffles': 0,
    'hint': -1,
    'hintSource': 'board',
    'awaitingRescue': false,
    'history': <Json>[],
  };
}

List<int> stackMatchAvailable(RuleState state) {
  if (state.config.game != Game.stackMatch ||
      state.terminal ||
      state.data['awaitingRescue'] == true) {
    return const [];
  }
  final remaining = ints(state.data['remaining']).toSet();
  return [
    for (final tile in state.data['tiles'] as List)
      if (remaining.contains(tile['id']) &&
          !(tile['blockers'] as List).any(remaining.contains))
        tile['id'] as int,
  ];
}

Json _stackPosition(Json d, {bool includePatterns = false}) => {
  for (final key in ['remaining', 'tray', 'reserve']) key: ints(d[key]),
  'removed': d['removed'],
  if (includePatterns) ...{
    'tileKinds': [for (final tile in d['tiles'] as List) tile['kind']],
    'solution': ints(d['solution']),
  },
};

bool stackMatchCanUndo(RuleState state) =>
    state.config.game == Game.stackMatch &&
    !state.terminal &&
    (state.data['undos'] as int) < 3 &&
    (state.data['history'] as List).isNotEmpty;

bool stackMatchCanStash(RuleState state) =>
    state.config.game == Game.stackMatch &&
    !state.terminal &&
    (state.data['stashes'] as int) < 1 &&
    (state.data['reserve'] as List).isEmpty &&
    (state.data['tray'] as List).length >= 3;

bool stackMatchCanShuffle(RuleState state) {
  if (state.config.game != Game.stackMatch ||
      state.terminal ||
      state.data['awaitingRescue'] == true ||
      (state.data['tray'] as List).length >= 7 ||
      (state.data['shuffles'] as int? ?? 0) >= 3) {
    return false;
  }
  final remaining = ints(state.data['remaining']).toSet();
  return (state.data['tiles'] as List)
          .where((tile) => remaining.contains(tile['id']))
          .map((tile) => tile['kind'])
          .toSet()
          .length >=
      2;
}

void _stackResolvePosition(Json d) {
  final board = d['remaining'] as List;
  final tray = d['tray'] as List, reserve = d['reserve'] as List;
  d['awaitingRescue'] = false;
  if (board.isEmpty && tray.isEmpty && reserve.isEmpty) {
    d['outcome'] = 'won';
    d['reason'] = 'cleared';
  } else if (tray.length == 7) {
    final undo = (d['undos'] as int) < 3 && (d['history'] as List).isNotEmpty;
    final stash = (d['stashes'] as int) < 1 && reserve.isEmpty;
    if (undo || stash) {
      d['awaitingRescue'] = true;
    } else {
      d['outcome'] = 'lost';
      d['reason'] = 'trayFull';
    }
  }
}

bool _stepStackMatch(
  Json d,
  String command,
  Json args,
  RuleState state,
  SeededRandom rng,
) {
  final tray = d['tray'] as List, reserve = d['reserve'] as List;
  final remaining = d['remaining'] as List, history = d['history'] as List;
  final tiles = {for (final t in d['tiles'] as List) t['id'] as int: t as Map};
  final rescue = d['awaitingRescue'] == true;
  if (command == 'endRescue') {
    if (!rescue) return false;
    d['awaitingRescue'] = false;
    d['outcome'] = 'lost';
    d['reason'] = 'trayFull';
    return true;
  }
  if (command == 'undo') {
    if (!stackMatchCanUndo(state)) return false;
    final position = history.removeLast() as Map;
    for (final key in ['remaining', 'tray', 'reserve', 'removed']) {
      d[key] = position[key];
    }
    // Old snapshots contain no pattern entry. Their positional undo continues
    // to work without injecting new fields into the restored session.
    if (position['tileKinds'] case final List kinds) {
      final boardTiles = d['tiles'] as List;
      for (var i = 0; i < boardTiles.length; i++) {
        boardTiles[i]['kind'] = kinds[i];
      }
      d['solution'] = position['solution'];
    }
    d['undos'] = (d['undos'] as int) + 1;
    d['assisted'] = true;
    d['hint'] = -1;
    d['event'] = 'turn';
    _stackResolvePosition(d);
    return true;
  }
  if (command == 'stash') {
    if (!stackMatchCanStash(state)) return false;
    history.add(_stackPosition(d));
    reserve.addAll(tray.take(3));
    tray.removeRange(0, 3);
    d['stashes'] = (d['stashes'] as int) + 1;
    d['assisted'] = true;
    d['hint'] = -1;
    d['event'] = 'turn';
    _stackResolvePosition(d);
    return true;
  }
  if (command == 'shuffle') {
    if (!stackMatchCanShuffle(state)) {
      d['rejectedEvent'] = 'stackShuffleUnavailable';
      return false;
    }
    final held = <int, int>{};
    for (final id in tray) {
      final kind = tiles[id]!['kind'] as int;
      held[kind] = (held[kind] ?? 0) + 1;
    }
    // With six distinct singles, every possible next tile fills the tray.
    // Reordering only the board cannot change this; undo/stash is required.
    if (tray.length == 6 && !held.values.contains(2)) {
      d['rejectedEvent'] = 'stackShuffleUnsolvable';
      return false;
    }
    var sawDifferent = false;
    for (var attempt = 0; attempt < 6; attempt++) {
      final proposal = _buildStackShuffle(d, rng);
      if (proposal == null) {
        d['rejectedEvent'] = 'stackShuffleUnverified';
        return false;
      }
      final changed = proposal.tiles.any(
        (tile) => tile['kind'] != tiles[tile['id']]!['kind'],
      );
      if (!changed) continue;
      sawDifferent = true;
      if (!_verifyStackShuffle(state, proposal)) continue;
      history.add(_stackPosition(d, includePatterns: true));
      d['tiles'] = proposal.tiles;
      d['solution'] = proposal.moves.map((move) => move.id).toList();
      d['shuffles'] = (d['shuffles'] as int? ?? 0) + 1;
      d['assisted'] = true;
      d['hint'] = -1;
      d['event'] = 'turn';
      return true;
    }
    d['rejectedEvent'] = sawDifferent
        ? 'stackShuffleUnverified'
        : 'stackShuffleUnchanged';
    return false;
  }
  if (rescue) return false;
  // Legacy hint counts/assistance remain in snapshots, but hints are no longer
  // an available command. They must never silently turn into a free shuffle.
  if (command == 'hint') return false;
  if (command != 'pick' && command != 'returnTile') return false;
  final id = args['id'];
  if (id is! int || !tiles.containsKey(id) || tray.length >= 7) return false;
  if (command == 'pick') {
    if (!remaining.contains(id) ||
        (tiles[id]!['blockers'] as List).any(remaining.contains)) {
      return false;
    }
  } else if (!reserve.contains(id)) {
    return false;
  }
  history.add(_stackPosition(d));
  if (command == 'pick') {
    remaining.remove(id);
  } else {
    reserve.remove(id);
  }
  final kind = tiles[id]!['kind'];
  final lastLike = tray.lastIndexWhere(
    (other) => tiles[other]!['kind'] == kind,
  );
  tray.insert(lastLike == -1 ? tray.length : lastLike + 1, id);
  final matched = tray.where((other) => tiles[other]!['kind'] == kind).toList();
  d['event'] = 'move';
  if (matched.length == 3) {
    tray.removeWhere(matched.contains);
    d['removed'] = (d['removed'] as int) + 3;
    d['event'] = 'eliminate';
  }
  d['moves'] = (d['moves'] as int) + 1;
  d['hint'] = -1;
  _stackResolvePosition(d);
  return true;
}

class _StackShuffle {
  final List<Json> tiles;
  final List<StackMatchMove> moves;
  const _StackShuffle(this.tiles, this.moves);
}

/// Constructs a complete clearing sequence before assigning any board patterns.
/// Reserve tiles are fixed; only the multiset of remaining board kinds is free.
/// First close partial triples already in the tray, then interleave complete
/// triples. Every board pickup uses a currently uncovered position, so geometry
/// cannot make the proposed pattern schedule inaccessible.
_StackShuffle? _buildStackShuffle(Json data, SeededRandom rng) {
  final tiles = (data['tiles'] as List)
      .map((tile) => Json.from(tile as Map))
      .toList();
  final byId = {for (final tile in tiles) tile['id'] as int: tile};
  final remaining = ints(data['remaining']).toSet();
  final boardCounts = <int, int>{}, held = <int, int>{};
  final reserveByKind = <int, List<int>>{};
  for (final id in remaining) {
    final kind = byId[id]!['kind'] as int;
    boardCounts[kind] = (boardCounts[kind] ?? 0) + 1;
  }
  for (final id in data['reserve'] as List) {
    final kind = byId[id]!['kind'] as int;
    (reserveByKind[kind] ??= []).add(id as int);
  }
  for (final id in data['tray'] as List) {
    final kind = byId[id]!['kind'] as int;
    held[kind] = (held[kind] ?? 0) + 1;
  }
  final kinds = {
    ...boardCounts.keys,
    ...reserveByKind.keys,
    ...held.keys,
  }.toList();
  int supply(int kind) =>
      (boardCounts[kind] ?? 0) + (reserveByKind[kind]?.length ?? 0);
  if (kinds.any(
    (kind) =>
        (supply(kind) + (held[kind] ?? 0)) % 3 != 0 || (held[kind] ?? 0) > 2,
  )) {
    return null;
  }
  var occupied = (data['tray'] as List).length;
  final moves = <StackMatchMove>[];

  bool take(int kind) {
    final oldCount = held[kind] ?? 0;
    final nextSize = oldCount == 2 ? occupied - 2 : occupied + 1;
    if (nextSize >= 7) return false;
    final reserved = reserveByKind[kind];
    if (reserved != null && reserved.isNotEmpty) {
      moves.add(StackMatchMove(reserved.removeLast(), 'reserve'));
    } else {
      if ((boardCounts[kind] ?? 0) == 0) return false;
      final available = remaining
          .where(
            (id) => !(byId[id]!['blockers'] as List).any(remaining.contains),
          )
          .toList();
      if (available.isEmpty) return false;
      // Prefer assigning a different animal when the topology allows it.
      final changed = available
          .where((id) => byId[id]!['kind'] != kind)
          .toList();
      final choices = changed.isEmpty ? available : changed;
      final id = choices[rng.next(choices.length)];
      byId[id]!['kind'] = kind;
      boardCounts[kind] = boardCounts[kind]! - 1;
      remaining.remove(id);
      moves.add(StackMatchMove(id, 'board'));
    }
    held[kind] = (oldCount + 1) % 3;
    occupied = nextSize;
    return true;
  }

  while (occupied > 0) {
    var pending = kinds.where((kind) => held[kind] == 2).toList();
    if (pending.isEmpty) {
      if (occupied >= 6) return null;
      pending = kinds.where((kind) => held[kind] == 1).toList();
    }
    if (pending.isEmpty) return null;
    final kind = pending[rng.next(pending.length)];
    final needed = 3 - held[kind]!;
    for (var n = 0; n < needed; n++) {
      if (!take(kind)) return null;
    }
  }
  while (kinds.any((kind) => supply(kind) > 0)) {
    final active = kinds.where((kind) => supply(kind) >= 3).toList();
    if (active.isEmpty) return null;
    rng.shuffle(active);
    final a = active[0];
    final List<int> pattern;
    if (active.length >= 3) {
      final b = active[1], c = active[2];
      pattern = [a, b, a, c, b, c, a, b, c];
    } else if (active.length == 2) {
      final b = active[1];
      pattern = [a, b, a, b, a, b];
    } else {
      pattern = [a, a, a];
    }
    for (final kind in pattern) {
      if (!take(kind)) return null;
    }
  }
  return occupied == 0 && remaining.isEmpty
      ? _StackShuffle(tiles, moves)
      : null;
}

bool _verifyStackShuffle(RuleState source, _StackShuffle proposal) {
  final data = copyJson(source.data);
  data['tiles'] = proposal.tiles;
  data['solution'] = proposal.moves.map((move) => move.id).toList();
  // Verification must not copy an entire old history on each simulated move.
  // It uses the same public transition and all current tray/reserve counters.
  data['history'] = <Json>[];
  var trial = RuleState(source.config, data, source.rng, source.revision);
  for (final move in proposal.moves) {
    final next = Rules.apply(trial, move.command, {
      'id': move.id,
    }, revision: trial.revision);
    if (!next.accepted || next.state.data['awaitingRescue'] == true) {
      return false;
    }
    trial = next.state;
  }
  return trial.outcome == 'won' &&
      (trial.data['remaining'] as List).isEmpty &&
      (trial.data['tray'] as List).isEmpty &&
      (trial.data['reserve'] as List).isEmpty;
}

enum StackMatchSolveStatus { solved, unsolvable, budgetExceeded }

class StackMatchMove {
  final int id;
  final String source;
  const StackMatchMove(this.id, this.source);
  String get command => source == 'reserve' ? 'returnTile' : 'pick';
}

class StackMatchSolution {
  final StackMatchSolveStatus status;
  final List<StackMatchMove> moves;
  final int visitedNodes;
  StackMatchSolution(this.status, List<StackMatchMove> moves, this.visitedNodes)
    : moves = List.unmodifiable(moves);
}

/// Searches the actual position, without using any additional tools. A stored
/// witness is only an ordering hint: every step is rechecked against the current
/// blockers and tray, so an original answer is never blindly reused after a detour.
/// A bounded search reports exhaustion separately from a proved dead end.
StackMatchSolution stackMatchSolve(RuleState state, {int maxNodes = 60000}) {
  if (state.config.game != Game.stackMatch) throw ArgumentError('需要叠叠消状态');
  if (state.outcome == 'won') {
    return StackMatchSolution(StackMatchSolveStatus.solved, [], 0);
  }
  if (state.terminal || state.data['awaitingRescue'] == true) {
    return StackMatchSolution(StackMatchSolveStatus.unsolvable, [], 0);
  }
  if (maxNodes <= 0) {
    return StackMatchSolution(StackMatchSolveStatus.budgetExceeded, [], 0);
  }
  return _StackSolver(state, maxNodes).solve();
}

class _StackSolver {
  final RuleState state;
  final int maxNodes;
  late final List<Json> tiles;
  late final Map<int, int> indexById;
  late final List<int> kinds, preferred;
  late final List<BigInt> bits, blockers, supports;
  late BigInt board, reserve;
  late List<int> counts;
  late int occupied;
  int visited = 0;
  bool exhausted = false;
  final dead = <String>{};
  final path = <StackMatchMove>[];

  _StackSolver(this.state, this.maxNodes) {
    tiles = (state.data['tiles'] as List)
        .map((t) => Json.from(t as Map))
        .toList();
    indexById = {
      for (var i = 0; i < tiles.length; i++) tiles[i]['id'] as int: i,
    };
    kinds = tiles.map((t) => t['kind'] as int).toList();
    bits = List.generate(tiles.length, (i) => BigInt.one << i);
    BigInt mask(Iterable<dynamic> ids) =>
        ids.fold(BigInt.zero, (mask, id) => mask | bits[indexById[id]!]);
    blockers = tiles.map((tile) => mask(tile['blockers'] as List)).toList();
    supports = List.generate(tiles.length, (i) => BigInt.zero);
    for (var lower = 0; lower < tiles.length; lower++) {
      for (final upper in tiles[lower]['blockers'] as List) {
        final index = indexById[upper]!;
        supports[index] |= bits[lower];
      }
    }
    board = mask(state.data['remaining'] as List);
    reserve = mask(state.data['reserve'] as List);
    counts = List.filled(kinds.reduce(math.max) + 1, 0);
    for (final id in state.data['tray'] as List) {
      counts[kinds[indexById[id]!]]++;
    }
    occupied = (state.data['tray'] as List).length;
    preferred = List.filled(tiles.length, tiles.length);
    final witness = state.data['solution'] as List? ?? [];
    for (var i = 0; i < witness.length; i++) {
      final index = indexById[witness[i]];
      if (index != null) preferred[index] = i;
    }
  }

  StackMatchSolution solve() {
    // The initial witness is fast only when it is valid for this exact state.
    final witness = _checkWitness();
    if (witness != null) {
      return StackMatchSolution(StackMatchSolveStatus.solved, witness, visited);
    }
    final solved = _search(board, reserve, counts, occupied);
    return StackMatchSolution(
      solved
          ? StackMatchSolveStatus.solved
          : exhausted
          ? StackMatchSolveStatus.budgetExceeded
          : StackMatchSolveStatus.unsolvable,
      solved ? path : [],
      visited,
    );
  }

  List<StackMatchMove>? _checkWitness() {
    var b = board, r = reserve, size = occupied;
    final c = List<int>.from(counts), result = <StackMatchMove>[];
    final order = List.generate(tiles.length, (i) => i)
      ..sort((a, b) => preferred[a].compareTo(preferred[b]));
    while (b != BigInt.zero || r != BigInt.zero) {
      if (visited >= maxNodes) {
        exhausted = true;
        return null;
      }
      visited++;
      // Return a reserve tile as soon as it can close a triple. Otherwise
      // reserve entries occupy their original place in the reference order.
      int? selected;
      for (final i in order) {
        if (r & bits[i] != BigInt.zero && c[kinds[i]] == 2) {
          selected = i;
          break;
        }
      }
      selected ??= order.cast<int?>().firstWhere((value) {
        final i = value!;
        return r & bits[i] != BigInt.zero ||
            (b & bits[i] != BigInt.zero && b & blockers[i] == BigInt.zero);
      }, orElse: () => null);
      if (selected == null) return null;
      final i = selected, kind = kinds[i];
      final nextSize = c[kind] == 2 ? size - 2 : size + 1;
      if (nextSize >= 7) return null;
      final fromReserve = r & bits[i] != BigInt.zero;
      result.add(
        StackMatchMove(
          tiles[i]['id'] as int,
          fromReserve ? 'reserve' : 'board',
        ),
      );
      if (fromReserve) {
        r ^= bits[i];
      } else {
        b ^= bits[i];
      }
      c[kind] = (c[kind] + 1) % 3;
      size = nextSize;
    }
    return size == 0 ? result : null;
  }

  bool _search(BigInt b, BigInt r, List<int> c, int size) {
    if (b == BigInt.zero && r == BigInt.zero) return size == 0;
    if (exhausted || visited >= maxNodes) {
      exhausted = true;
      return false;
    }
    visited++;
    final key = '${b.toRadixString(16)}:${r.toRadixString(16)}:${c.join()}';
    if (dead.contains(key)) return false;
    final candidates = <int>[];
    for (var i = 0; i < tiles.length; i++) {
      if (size == 6 && c[kinds[i]] != 2) continue;
      if (r & bits[i] != BigInt.zero ||
          (b & bits[i] != BigInt.zero && b & blockers[i] == BigInt.zero)) {
        candidates.add(i);
      }
    }
    candidates.sort((a, other) {
      final byMatch = c[kinds[other]].compareTo(c[kinds[a]]);
      return byMatch != 0 ? byMatch : preferred[a].compareTo(preferred[other]);
    });
    final equivalent = <String>{};
    for (final i in candidates) {
      final fromReserve = r & bits[i] != BigInt.zero, kind = kinds[i];
      // Equal-kind leaves are interchangeable. Upper tiles with different
      // remaining descendants must remain distinct search branches.
      final signature =
          '$kind:${fromReserve ? 'r' : (supports[i] & b).toRadixString(16)}';
      if (!equivalent.add(signature)) continue;
      final nextCounts = List<int>.from(c);
      nextCounts[kind] = (nextCounts[kind] + 1) % 3;
      path.add(
        StackMatchMove(
          tiles[i]['id'] as int,
          fromReserve ? 'reserve' : 'board',
        ),
      );
      if (_search(
        fromReserve ? b : b ^ bits[i],
        fromReserve ? r ^ bits[i] : r,
        nextCounts,
        c[kind] == 2 ? size - 2 : size + 1,
      )) {
        return true;
      }
      path.removeLast();
      if (exhausted) return false;
    }
    dead.add(key);
    return false;
  }
}
