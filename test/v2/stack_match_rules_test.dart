import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_rules/puzzle_rules.dart';

RuleState _fresh({int difficulty = 1, int level = 1, bool tutorial = false}) =>
    Rules.create(
      GameConfig(
        game: Game.stackMatch,
        difficulty: difficulty,
        level: level,
        mode: tutorial ? 'tutorial' : 'standard',
      ),
      42,
    );

RuleState _change(RuleState state, void Function(Json) edit) {
  final data = copyJson(state.data);
  edit(data);
  return RuleState(state.config, data, state.rng, state.revision);
}

Transition _apply(RuleState state, String command, [Json args = const {}]) =>
    Rules.apply(state, command, args, revision: state.revision);

RuleState _position(
  List<int> kinds, {
  List<int> tray = const [],
  List<int> reserve = const [],
  Map<int, List<int>> blockers = const {},
  int undos = 0,
  int stashes = 0,
}) {
  return _change(_fresh(), (data) {
    data.addAll({
      'tiles': [
        for (var id = 0; id < kinds.length; id++)
          {
            'id': id,
            'kind': kinds[id],
            'x': id.toDouble(),
            'y': 0.0,
            'layer': 0,
            'blockers': blockers[id] ?? <int>[],
          },
      ],
      'remaining': [
        for (var id = 0; id < kinds.length; id++)
          if (!tray.contains(id) && !reserve.contains(id)) id,
      ],
      'tray': tray,
      'reserve': reserve,
      'total': kinds.length,
      'removed': 0,
      'undos': undos,
      'stashes': stashes,
      'solution': <int>[],
    });
  });
}

void main() {
  test(
    'all fifteen fixed levels have valid geometry and a nontrivial no-tool solution',
    () {
      for (var difficulty = 0; difficulty < 3; difficulty++) {
        for (var number = 1; number <= 5; number++) {
          var state = _fresh(difficulty: difficulty, level: number);
          final level = stackMatchLevel(state.config);
          final profile = stackMatchProfile(state.config);
          expect(level.tiles.length, profile.total);
          expect(
            level.tiles.map((t) => t['id']).toSet().length,
            level.tiles.length,
          );
          expect(level.solution.toSet().length, level.tiles.length);
          expect(
            level.tiles.map((t) => t['layer']).toSet().length,
            difficulty + 2,
          );
          final kindCounts = <int, int>{};
          var blocked = 0;
          for (final tile in level.tiles) {
            final kind = tile['kind'] as int;
            kindCounts[kind] = (kindCounts[kind] ?? 0) + 1;
            for (final other in level.tiles) {
              if (other['id'] == tile['id']) continue;
              final overlaps =
                  ((other['x'] as num) - (tile['x'] as num)).abs() < 1 &&
                  ((other['y'] as num) - (tile['y'] as num)).abs() < 1;
              if (other['layer'] == tile['layer']) expect(overlaps, isFalse);
              final shouldBlock =
                  overlaps && (other['layer'] as int) > (tile['layer'] as int);
              expect(
                (tile['blockers'] as List).contains(other['id']),
                shouldBlock,
              );
            }
            blocked += (tile['blockers'] as List).isNotEmpty ? 1 : 0;
          }
          expect(blocked, greaterThan(level.tiles.length ~/ 3));
          expect(kindCounts.length, profile.kinds);
          expect(kindCounts.values.every((count) => count % 3 == 0), isTrue);
          var maxTray = 0;
          for (final id in level.solution) {
            expect(stackMatchAvailable(state), contains(id));
            final result = _apply(state, 'pick', {'id': id});
            expect(result.accepted, isTrue);
            state = result.state;
            maxTray = (state.data['tray'] as List).length > maxTray
                ? (state.data['tray'] as List).length
                : maxTray;
            expect(state.data['awaitingRescue'], isFalse);
          }
          expect(
            maxTray,
            number + 1,
            reason:
                'Each stage increases interleaving along the verified route.',
          );
          expect(state.outcome, 'won');
          expect(state.assisted, isFalse);
          expect(state.data['removed'], level.tiles.length);
          expect(state.data['moves'], level.tiles.length);
        }
      }
    },
  );

  test(
    'tutorial has twelve tiles and the fixed layout ignores session seed',
    () {
      var state = _fresh(tutorial: true);
      expect(state.data['total'], 12);
      expect(Rules.create(state.config, 9876).data, state.data);
      for (final id in stackMatchLevel(state.config).solution) {
        state = _apply(state, 'pick', {'id': id}).state;
      }
      expect(state.outcome, 'won');
    },
  );

  test(
    'existing config JSON is unchanged and historical level snapshots restore',
    () {
      final old = GameConfig(game: Game.memory).toJson();
      expect(old.keys.toSet(), {
        'game',
        'difficulty',
        'pairs',
        'humanColor',
        'mode',
        'theme',
        'players',
      });
      expect(GameConfig.fromJson(old).toJson(), old);
      final data = copyJson(_fresh().toJson());
      (data['config'] as Map)['levelVersion'] = 'stack-v0';
      final restored = RuleState.fromJson(data);
      expect(restored.config.levelVersion, 'stack-v0');
      expect(() => Rules.create(restored.config, 1), throwsArgumentError);
      expect(
        _apply(restored, 'pick', {
          'id': stackMatchAvailable(restored).first,
        }).accepted,
        isTrue,
      );
    },
  );

  test('covered, duplicate and stale taps do not mutate state', () {
    var state = _fresh();
    final covered = (state.data['tiles'] as List).firstWhere(
      (tile) => (tile['blockers'] as List).isNotEmpty,
    )['id'];
    expect(_apply(state, 'pick', {'id': covered}).accepted, isFalse);
    final id = stackMatchAvailable(state).first;
    final before = state;
    state = _apply(state, 'pick', {'id': id}).state;
    expect(_apply(state, 'pick', {'id': id}).accepted, isFalse);
    expect(
      Rules.apply(state, 'pick', {
        'id': stackMatchAvailable(state).first,
      }, revision: before.revision).accepted,
      isFalse,
    );
    expect(before.data['moves'], 0);
    expect(() => (state.data['tray'] as List).clear(), throwsUnsupportedError);
  });

  test('the seventh tile resolves its triple before checking a full tray', () {
    final state = _position(
      [0, 0, 1, 1, 2, 2, 0, 1, 2],
      tray: [0, 1, 2, 3, 4, 5],
    );
    final result = _apply(state, 'pick', {'id': 6});
    expect(result.accepted, isTrue);
    expect(result.event, 'eliminate');
    expect(result.state.data['tray'], [2, 3, 4, 5]);
    expect(result.state.data['removed'], 3);
    expect(result.state.data['awaitingRescue'], isFalse);
    expect(result.state.terminal, isFalse);
  });

  test(
    'full tray persists rescue and blocks picks, returns and hints until rescued',
    () {
      var state = _position(
        [0, 0, 1, 1, 2, 2, 3, 3, 3, 0, 1, 2],
        tray: [0, 1, 2, 3, 4, 5],
      );
      state = _apply(state, 'pick', {'id': 6}).state;
      expect(state.data['awaitingRescue'], isTrue);
      expect(state.terminal, isFalse);
      state = RuleState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Json,
      );
      expect(state.data['awaitingRescue'], isTrue);
      expect(stackMatchAvailable(state), isEmpty);
      for (final cmd in ['pick', 'returnTile', 'hint', 'shuffle']) {
        expect(_apply(state, cmd, {'id': 7}).accepted, isFalse);
      }
      state = _apply(state, 'undo').state;
      expect(state.data['tray'], [0, 1, 2, 3, 4, 5]);
      expect(state.data['remaining'], contains(6));
      expect(state.data['awaitingRescue'], isFalse);
      expect(state.data['undos'], 1);
      expect(state.data['moves'], 1);
      expect(state.assisted, isTrue);
    },
  );

  test(
    'full tray loses without available rescue, or by choosing to end rescue',
    () {
      RuleState before({int undos = 0, int stashes = 0}) => _position(
        [0, 0, 1, 1, 2, 2, 3, 3, 3],
        tray: [0, 1, 2, 3, 4, 5],
        undos: undos,
        stashes: stashes,
      );
      final lost = _apply(before(undos: 3, stashes: 1), 'pick', {
        'id': 6,
      }).state;
      expect(lost.outcome, 'lost');
      expect(lost.data['awaitingRescue'], isFalse);
      expect(_apply(lost, 'undo').accepted, isFalse);
      final full = _apply(before(), 'pick', {'id': 6}).state;
      final ended = _apply(full, 'endRescue').state;
      expect(ended.outcome, 'lost');
      expect(ended.data['awaitingRescue'], isFalse);
      final abandoned = _apply(full, 'abandon').state;
      expect(abandoned.outcome, 'abandoned');
      expect(abandoned.data['awaitingRescue'], isFalse);
    },
  );

  test(
    'undo restores a just-cleared triple but never refunds actions or tool uses',
    () {
      var state = _position([0, 0, 0, 1, 1, 1]);
      for (final id in [0, 1, 2]) {
        state = _apply(state, 'pick', {'id': id}).state;
      }
      expect(state.data['removed'], 3);
      state = _apply(state, 'undo').state;
      expect(state.data['removed'], 0);
      expect(state.data['tray'], [0, 1]);
      expect(state.data['remaining'], contains(2));
      expect(state.data['moves'], 3);
      expect(state.data['undos'], 1);
      expect(state.assisted, isTrue);
      state = _apply(state, 'undo').state;
      state = _apply(state, 'undo').state;
      expect(state.data['tray'], isEmpty);
      expect(state.data['undos'], 3);
      expect(state.data['moves'], 3);
      expect(_apply(state, 'undo').accepted, isFalse);
    },
  );

  test('stash moves leftmost three; undo does not return the stash charge', () {
    var state = _position([0, 1, 0, 2, 1, 2, 0, 1, 2], tray: [0, 2, 1, 4]);
    state = _apply(state, 'stash').state;
    expect(state.data['reserve'], [0, 2, 1]);
    expect(state.data['tray'], [4]);
    expect(state.data['stashes'], 1);
    expect(state.data['moves'], 0);
    expect(_apply(state, 'stash').accepted, isFalse);
    state = _apply(state, 'undo').state;
    expect(state.data['tray'], [0, 2, 1, 4]);
    expect(state.data['reserve'], isEmpty);
    expect(state.data['stashes'], 1);
    expect(state.data['undos'], 1);
    expect(state.assisted, isTrue);
    expect(_apply(state, 'stash').accepted, isFalse);
  });

  test('reserve must be returned and cleared before winning', () {
    final state = _position([0, 0, 0], tray: [0, 1], reserve: [2]);
    expect(state.terminal, isFalse);
    final result = _apply(state, 'returnTile', {'id': 2});
    expect(result.state.outcome, 'won');
    expect(result.state.data['reserve'], isEmpty);
    expect(result.state.data['removed'], 3);
    expect(result.state.data['moves'], 1);
    expect(result.event, 'eliminate');
    expect(_apply(result.state, 'undo').accepted, isFalse);
  });

  test(
    'undoing a rescue stash re-enters rescue without refunding the stash',
    () {
      var state = _position(
        [0, 0, 1, 1, 2, 2, 3, 3, 3, 0, 1, 2],
        tray: [0, 1, 2, 3, 4, 5],
      );
      state = _apply(state, 'pick', {'id': 6}).state;
      state = _apply(state, 'stash').state;
      expect(state.data['tray'], [3, 4, 5, 6]);
      expect(state.data['reserve'], [0, 1, 2]);
      expect(state.data['awaitingRescue'], isFalse);
      state = _apply(state, 'undo').state;
      expect((state.data['tray'] as List).length, 7);
      expect(state.data['reserve'], isEmpty);
      expect(state.data['stashes'], 1);
      expect(state.data['awaitingRescue'], isTrue);
      expect(stackMatchCanStash(state), isFalse);
      expect(_apply(state, 'pick', {'id': 7}).accepted, isFalse);
      state = _apply(state, 'undo').state;
      expect((state.data['tray'] as List).length, 6);
      expect(state.data['awaitingRescue'], isFalse);
      expect(state.data['moves'], 1);
    },
  );

  test(
    'return undo restores the reserve and match, keeping cumulative actions',
    () {
      var state = _position(
        [0, 0, 0, 1, 1, 1],
        tray: [0, 1],
        reserve: [2],
        stashes: 1,
      );
      state = _apply(state, 'returnTile', {'id': 2}).state;
      expect(state.data['removed'], 3);
      expect(state.data['reserve'], isEmpty);
      state = _apply(state, 'undo').state;
      expect(state.data['removed'], 0);
      expect(state.data['tray'], [0, 1]);
      expect(state.data['reserve'], [2]);
      expect(state.data['moves'], 1);
      expect(state.data['stashes'], 1);
    },
  );

  test(
    'hints are removed without erasing legacy assistance or hint counts',
    () {
      final initial = _change(_fresh(), (d) {
        d.remove('shuffles');
        d['hints'] = 2;
        d['assisted'] = true;
      });
      final legacy = RuleState.fromJson(
        jsonDecode(jsonEncode(initial.toJson())) as Json,
      );
      expect(legacy.data.containsKey('shuffles'), isFalse);
      final rejected = _apply(legacy, 'hint');
      expect(rejected.accepted, isFalse);
      expect(identical(rejected.state, legacy), isTrue);
      final shuffled = _apply(legacy, 'shuffle');
      expect(shuffled.accepted, isTrue);
      expect(shuffled.state.data['shuffles'], 1);
      expect(shuffled.state.data['hints'], 2);
      expect(shuffled.state.assisted, isTrue);
    },
  );

  test(
    'each level can shuffle without changing geometry, counts or starting time',
    () {
      for (var difficulty = 0; difficulty < 3; difficulty++) {
        for (var level = 1; level <= 5; level++) {
          final initial = _fresh(difficulty: difficulty, level: level);
          final result = _apply(initial, 'shuffle');
          expect(result.accepted, isTrue, reason: '$difficulty/$level');
          var state = result.state;
          final oldTiles = (initial.data['tiles'] as List).cast<Map>();
          final newTiles = (state.data['tiles'] as List).cast<Map>();
          expect(
            newTiles.map((t) => t['kind']).toList(),
            isNot(oldTiles.map((t) => t['kind']).toList()),
          );
          final oldKinds = oldTiles.map((t) => t['kind'] as int).toList()
            ..sort();
          final newKinds = newTiles.map((t) => t['kind'] as int).toList()
            ..sort();
          expect(newKinds, oldKinds);
          for (var i = 0; i < oldTiles.length; i++) {
            expect(
              {...newTiles[i]}..remove('kind'),
              {...oldTiles[i]}..remove('kind'),
            );
          }
          expect(state.data['remaining'], initial.data['remaining']);
          expect(state.data['tray'], isEmpty);
          expect(state.data['reserve'], isEmpty);
          expect(state.data['removed'], 0);
          expect(state.data['moves'], 0);
          expect(state.data['shuffles'], 1);
          expect(state.started, isFalse);
          expect(state.assisted, isTrue);
          expect(result.event, 'turn');
          for (final id in ints(state.data['solution'])) {
            final next = _apply(state, 'pick', {'id': id});
            expect(next.accepted, isTrue);
            state = next.state;
            expect(state.data['awaitingRescue'], isFalse);
          }
          expect(state.outcome, 'won');
        }
      }
    },
  );

  test(
    'shuffle keeps current tray and reserve patterns and verifies their continuation',
    () {
      final initial = _position(
        [0, 0, 1, 1, 2, 2, 0, 1, 2],
        tray: [0, 1, 2],
        reserve: [3, 4, 5],
      );
      final result = _apply(initial, 'shuffle');
      expect(result.accepted, isTrue);
      var state = result.state;
      expect(state.data['tray'], [0, 1, 2]);
      expect(state.data['reserve'], [3, 4, 5]);
      for (final id in [0, 1, 2, 3, 4, 5]) {
        expect(state.data['tiles'][id], initial.data['tiles'][id]);
      }
      state = RuleState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Json,
      );
      for (final id in ints(state.data['solution'])) {
        final command = (state.data['reserve'] as List).contains(id)
            ? 'returnTile'
            : 'pick';
        final next = _apply(state, command, {'id': id});
        expect(next.accepted, isTrue);
        state = next.state;
        expect(state.data['awaitingRescue'], isFalse);
      }
      expect(state.outcome, 'won');
    },
  );

  test(
    'shuffle repairs a blocked dead end without taking cards or consuming moves',
    () {
      final blocked = _position(
        [0, 0, 1, 1, 2, 2, 0, 1, 2, 3, 3, 3],
        tray: [0, 1, 2, 3, 4, 5],
        blockers: {
          6: [9],
          7: [9],
          8: [9],
          10: [9],
          11: [9],
        },
      );
      expect(stackMatchSolve(blocked).status, StackMatchSolveStatus.unsolvable);
      final result = _apply(blocked, 'shuffle');
      expect(result.accepted, isTrue);
      expect(result.state.data['tray'], blocked.data['tray']);
      expect(result.state.data['remaining'], blocked.data['remaining']);
      expect(result.state.data['moves'], 0);
      expect(
        stackMatchSolve(result.state).status,
        StackMatchSolveStatus.solved,
      );
    },
  );

  test(
    'shuffle rejects unhelpable full singles, exhausted charges and one-pattern pools without mutation',
    () {
      final singles = _position(
        [0, 1, 2, 3, 4, 5, 0, 1, 2, 3, 4, 5, 0, 1, 2, 3, 4, 5],
        tray: [0, 1, 2, 3, 4, 5],
      );
      final rejected = _apply(singles, 'shuffle');
      expect(rejected.accepted, isFalse);
      expect(rejected.event, 'stackShuffleUnsolvable');
      expect(identical(rejected.state, singles), isTrue);
      expect(rejected.state.data['shuffles'], 0);
      expect(rejected.state.assisted, isFalse);
      expect(
        _apply(_position([0, 0, 0]), 'shuffle').event,
        'stackShuffleUnavailable',
      );
      var state = _fresh(difficulty: 2);
      for (var i = 0; i < 3; i++) {
        final result = _apply(state, 'shuffle');
        expect(result.accepted, isTrue);
        state = result.state;
      }
      expect(state.data['shuffles'], 3);
      expect(stackMatchCanShuffle(state), isFalse);
      final exhausted = _apply(state, 'shuffle');
      expect(exhausted.accepted, isFalse);
      expect(exhausted.event, 'stackShuffleUnavailable');
      expect(identical(exhausted.state, state), isTrue);
    },
  );

  test(
    'undo restores shuffled patterns and original solution without refunding charges',
    () {
      var before = _fresh();
      before = _apply(before, 'pick', {
        'id': stackMatchAvailable(before).first,
      }).state;
      final shuffled = _apply(before, 'shuffle').state;
      expect(shuffled.data['shuffles'], 1);
      final restored = _apply(shuffled, 'undo').state;
      expect(restored.data['tiles'], before.data['tiles']);
      expect(restored.data['solution'], before.data['solution']);
      expect(restored.data['remaining'], before.data['remaining']);
      expect(restored.data['tray'], before.data['tray']);
      expect(restored.data['moves'], 1);
      expect(restored.data['undos'], 1);
      expect(restored.data['shuffles'], 1);
      expect(restored.assisted, isTrue);
      // The older positional snapshot has no tileKinds, and must still work.
      final original = _apply(restored, 'undo').state;
      expect(original.data['tray'], isEmpty);
      expect(original.data['remaining'], _fresh().data['remaining']);
      expect(original.data['moves'], 1);
      expect(original.data['shuffles'], 1);
    },
  );

  test(
    'shuffle is deterministic across snapshot restore and rejects stale replies',
    () {
      final state = _fresh(difficulty: 2, level: 4);
      final restored = RuleState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Json,
      );
      final first = _apply(state, 'shuffle');
      final second = _apply(restored, 'shuffle');
      expect(first.state.toJson(), second.state.toJson());
      final stale = Rules.apply(
        first.state,
        'shuffle',
        {},
        revision: state.revision,
      );
      expect(stale.accepted, isFalse);
      expect(identical(stale.state, first.state), isTrue);
    },
  );

  test('solver distinguishes proved dead ends and exhausted budgets', () {
    final blocked = _position(
      [0, 0, 1, 1, 2, 2, 0, 1, 2, 3, 3, 3],
      tray: [0, 1, 2, 3, 4, 5],
      blockers: {
        6: [9],
        7: [9],
        8: [9],
        10: [9],
        11: [9],
      },
    );
    expect(stackMatchSolve(blocked).status, StackMatchSolveStatus.unsolvable);
    final limited = stackMatchSolve(_fresh(), maxNodes: 1);
    expect(limited.status, StackMatchSolveStatus.budgetExceeded);
    expect(limited.visitedNodes, lessThanOrEqualTo(1));
  });

  test(
    'solver follows the actual detour and reconstructed snapshots, not a stale answer',
    () {
      var state = _fresh(difficulty: 0, level: 2);
      final witnessFirst = (state.data['solution'] as List).first;
      final alternative = stackMatchAvailable(
        state,
      ).firstWhere((id) => id != witnessFirst);
      state = _apply(state, 'pick', {'id': alternative}).state;
      state = RuleState.fromJson(
        jsonDecode(jsonEncode(state.toJson())) as Json,
      );
      final solved = stackMatchSolve(state, maxNodes: 200000);
      expect(solved.status, StackMatchSolveStatus.solved);
      for (final move in solved.moves) {
        final transition = _apply(state, move.command, {'id': move.id});
        expect(transition.accepted, isTrue);
        state = transition.state;
        expect(state.data['awaitingRescue'], isFalse);
      }
      expect(state.outcome, 'won');
    },
  );
}
