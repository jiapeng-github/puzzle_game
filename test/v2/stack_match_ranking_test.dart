import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/design.dart';
import 'package:puzzle_game/v2/records.dart';
import 'package:puzzle_rules/puzzle_rules.dart';

Json stackRecord(
  String player,
  int duration,
  int moves, {
  int difficulty = 1,
  int level = 1,
  String levelVersion = stackMatchLevelVersion,
  bool assisted = false,
  String outcome = 'won',
  String mode = 'standard',
  String rules = rulesVersion,
}) => {
  'player': player,
  'config': GameConfig(
    game: Game.stackMatch,
    difficulty: difficulty,
    level: level,
    levelVersion: levelVersion,
    mode: mode,
  ).toJson(),
  'metrics': {'moves': moves, 'removed': 72, 'total': 72},
  'durationMs': duration,
  'eligible': true,
  'rules': rules,
  'assisted': assisted,
  'outcome': outcome,
};

void main() {
  testWidgets('result link opens the selected level and assistance records', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final model = IslandModel(audioEnabled: false);
    model.records = [
      stackRecord('boy', 30000, 72, level: 3, assisted: true),
      stackRecord('girl', 1000, 72, level: 1),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: islandTheme(),
        home: RecordsPage(
          model: model,
          initialConfig: GameConfig(game: Game.stackMatch, level: 3),
          initialAssisted: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('00:30.00 · 72次取牌'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '第3关'))
          .selected,
      true,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '辅助对局'))
          .selected,
      true,
    );
    expect(
      tester
          .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '萌宠叠叠消'))
          .selected,
      true,
    );
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });

  test(
    'stack ranking picks one real best run per player, then ranks time and moves',
    () {
      final config = GameConfig(game: Game.stackMatch);
      final rows = gameRanking([
        stackRecord('boy', 42000, 75),
        stackRecord('boy', 45000, 72),
        stackRecord('girl', 42000, 75),
        stackRecord('mom', 42000, 76),
        stackRecord('dad', 43000, 72),
      ], config);
      expect(rows.take(4).map((r) => r['player']), [
        'boy',
        'girl',
        'mom',
        'dad',
      ]);
      expect(rows.take(4).map((r) => r['rank']), [1, 1, 3, 4]);
      expect(rows.first['durationMs'], 42000);
      expect(rows.first['metrics']['moves'], 75);
      expect(
        rows.skip(4).every((r) => r['missing'] == true && r['rank'] == null),
        true,
      );
    },
  );

  test(
    'stack ranking separates difficulty, level, version, rules and assistance',
    () {
      final config = GameConfig(game: Game.stackMatch);
      final records = [
        stackRecord('boy', 30000, 72),
        stackRecord('girl', 1000, 72, assisted: true),
        stackRecord('dad', 1000, 36, difficulty: 0),
        stackRecord('mom', 1000, 72, level: 2),
        stackRecord('grandpa', 1000, 72, levelVersion: 'stack-v1'),
        stackRecord('grandma', 1000, 72, rules: 'rules-v1.0'),
        stackRecord('grandma', 1, 12, mode: 'tutorial'),
        stackRecord('grandma', 1, 12, outcome: 'lost'),
      ];
      final independent = gameRanking(records, config);
      expect(independent.first['player'], 'boy');
      expect(independent.skip(1).every((r) => r['missing'] == true), true);
      final assisted = gameRanking(records, config, assisted: true);
      expect(assisted.first['player'], 'girl');
      expect(assisted.skip(1).every((r) => r['missing'] == true), true);
      expect(
        gameRanking(
          records,
          GameConfig(game: Game.stackMatch, level: 2),
        ).first['player'],
        'mom',
      );
    },
  );

  test(
    'invalid stack terminal counters cannot award a false independent clear',
    () {
      final config = GameConfig(
        game: Game.stackMatch,
        levelVersion: 'stack-v1',
      );
      final data = <String, dynamic>{
        'started': true,
        'assisted': false,
        'outcome': 'won',
        'moves': 72,
        'hints': 0,
        'total': 72,
        'removed': 72,
        'undos': 0,
        'stashes': 0,
        'awaitingRescue': false,
      };
      for (final change in [
        {'removed': 69},
        {'removed': 73},
        {'hints': 1},
        {'undos': 1},
        {'stashes': 1},
        {'shuffles': 1},
        {'awaitingRescue': true},
        {'total': 36},
      ]) {
        expect(
          () => Settlement(
            RuleState(config, {...data, ...change}, 1),
            1000,
            DateTime.utc(2026),
          ),
          throwsStateError,
        );
      }
      final result = Settlement(
        RuleState(config, data, 1),
        1000,
        DateTime.utc(2026),
      );
      expect(result.results.single['reward'], 30);
      expect(result.results.single['metrics'].containsKey('shuffles'), false);
    },
  );

  test(
    'shuffle counters must be integer within three and require assistance',
    () {
      final config = GameConfig(
        game: Game.stackMatch,
        levelVersion: 'stack-v1',
      );
      final data = <String, dynamic>{
        'started': true,
        'assisted': true,
        'outcome': 'won',
        'moves': 72,
        'hints': 0,
        'total': 72,
        'removed': 72,
        'undos': 0,
        'stashes': 0,
        'awaitingRescue': false,
      };
      for (final invalid in [-1, 4, 1.5, '1', null]) {
        expect(
          () => Settlement(
            RuleState(config, {...data, 'shuffles': invalid}, 1),
            1000,
            DateTime.utc(2026),
          ),
          throwsStateError,
        );
      }
      for (final count in [0, 1, 2, 3]) {
        final result = Settlement(
          RuleState(config, {...data, 'shuffles': count}, 1),
          1000,
          DateTime.utc(2026),
        );
        expect(result.results.single['metrics']['shuffles'], count);
        expect(result.results.single['reward'], 20);
      }
    },
  );
}
