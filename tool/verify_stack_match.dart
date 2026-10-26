import 'dart:io';

import 'package:puzzle_rules/puzzle_rules.dart';

/// Run with `dart tool/verify_stack_match.dart`. No Flutter engine is required.
/// Replays the entire no-tool witness for each versioned catalogue entry.
void main() {
  var verified = 0;
  for (var difficulty = 0; difficulty < 3; difficulty++) {
    for (var level = 1; level <= 5; level++) {
      final config = GameConfig(
        game: Game.stackMatch,
        difficulty: difficulty,
        level: level,
      );
      var state = Rules.create(config, 1);
      final layout = stackMatchLevel(config);
      for (final id in layout.solution) {
        final transition = Rules.apply(state, 'pick', {
          'id': id,
        }, revision: state.revision);
        if (!transition.accepted ||
            transition.state.data['awaitingRescue'] == true) {
          throw StateError('${layout.id}: witness failed at tile $id');
        }
        state = transition.state;
      }
      if (state.outcome != 'won' || state.assisted) {
        throw StateError('${layout.id}: witness did not finish independently');
      }
      final solve = stackMatchSolve(Rules.create(config, 9));
      if (solve.status != StackMatchSolveStatus.solved) {
        throw StateError('${layout.id}: solver could not verify initial state');
      }
      var shuffled = Rules.create(config, 9);
      final watch = Stopwatch()..start();
      for (var charge = 0; charge < 3; charge++) {
        final transition = Rules.apply(
          shuffled,
          'shuffle',
          {},
          revision: shuffled.revision,
        );
        if (!transition.accepted) {
          throw StateError(
            '${layout.id}: shuffle rejected: ${transition.event}',
          );
        }
        shuffled = transition.state;
      }
      final shuffleMs = watch.elapsedMilliseconds;
      if (Rules.apply(
        shuffled,
        'shuffle',
        {},
        revision: shuffled.revision,
      ).accepted) {
        throw StateError('${layout.id}: accepted a fourth shuffle');
      }
      for (final id in ints(shuffled.data['solution'])) {
        final transition = Rules.apply(shuffled, 'pick', {
          'id': id,
        }, revision: shuffled.revision);
        if (!transition.accepted ||
            transition.state.data['awaitingRescue'] == true) {
          throw StateError('${layout.id}: shuffled witness failed at tile $id');
        }
        shuffled = transition.state;
      }
      if (shuffled.outcome != 'won' ||
          shuffled.data['shuffles'] != 3 ||
          !shuffled.assisted) {
        throw StateError('${layout.id}: shuffled witness did not finish');
      }
      stdout.writeln(
        '${layout.id}: ${layout.tiles.length} tiles, '
        '${layout.width.toStringAsFixed(2)}×${layout.height.toStringAsFixed(2)}, '
        'witness and solver verified (${solve.visitedNodes} nodes); '
        '3 shuffles + full replay verified ($shuffleMs ms)',
      );
      verified++;
    }
  }
  stdout.writeln('Verified $verified fixed levels.');
}
