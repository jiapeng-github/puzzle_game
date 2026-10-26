import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'stack_match_storage_test.dart' show stackFinished;

void main() {
  sqfliteFfiInit();
  late GameStore store;
  late IslandModel model;
  setUp(() async {
    store = await GameStore.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    model = IslandModel(store: store, audioEnabled: false);
    await model.load();
  });
  tearDown(() async {
    model.dispose();
    await store.close();
  });

  Future<void> settle(Session session) async {
    await store.save(session);
    await store.settle(session);
  }

  test('each tier grows in tile count, variety and verified tray pressure', () {
    const totals = [
      [24, 30, 36, 42, 48],
      [48, 54, 63, 72, 81],
      [72, 90, 108, 126, 144],
    ];
    for (var tier = 0; tier < 3; tier++) {
      var previousKinds = 0;
      for (var level = 1; level <= 5; level++) {
        final config = GameConfig(
          game: Game.stackMatch,
          difficulty: tier,
          level: level,
        );
        final profile = stackMatchProfile(config);
        expect(profile.total, totals[tier][level - 1]);
        expect(profile.kinds, greaterThanOrEqualTo(previousKinds));
        expect(profile.layers, tier + 2);
        previousKinds = profile.kinds;
      }
    }
  });

  test(
    'creation cannot skip a locked stage and does not replace the current save',
    () async {
      final current = await model.create(GameConfig(game: Game.stackMatch));
      for (var tier = 0; tier < 3; tier++) {
        for (var level = 2; level <= 5; level++) {
          await expectLater(
            model.create(
              GameConfig(game: Game.stackMatch, difficulty: tier, level: level),
            ),
            throwsStateError,
          );
        }
      }
      expect((await store.active())[Game.stackMatch]!.id, current.id);
      expect(await store.records(), isEmpty);
    },
  );

  test(
    'all five stages unlock sequentially only after their win is committed',
    () async {
      for (var level = 1; level <= 5; level++) {
        final session = await model.create(
          GameConfig(game: Game.stackMatch, level: level),
        );
        for (final id in stackMatchLevel(session.state.config).solution) {
          session.state = Rules.apply(session.state, 'pick', {
            'id': id,
          }, revision: session.state.revision).state;
        }
        expect(session.state.outcome, 'won');
        session.endedAt = DateTime.now().toUtc();
        await store.save(session);
        expect((await store.stackProgress('boy')).unlockedThrough(1), level);
        if (level < 5) {
          await expectLater(
            model.create(GameConfig(game: Game.stackMatch, level: level + 1)),
            throwsStateError,
          );
        }
        final receipt = await store.settle(session);
        expect(
          (await store.stackProgress('boy')).unlockedThrough(1),
          level < 5 ? level + 1 : 5,
        );
        expect(await store.settle(session), receipt);
        await model.refresh();
        expect(model.stackProgressFor('boy').isCompleted(1, level), true);
      }
      expect((await store.stackProgress('boy')).completed[1], {1, 2, 3, 4, 5});
      final replay = await model.create(
        GameConfig(game: Game.stackMatch, level: 1),
      );
      expect(replay.state.config.level, 1);
    },
  );

  test(
    'assisted wins unlock, with independent progress for each role and tier',
    () async {
      await settle(
        stackFinished(
          'assisted',
          levelVersion: stackMatchLevelVersion,
          assisted: true,
          hints: 0,
          shuffles: 1,
        ),
      );
      final progress = await store.stackProgress('boy');
      expect(progress.unlockedThrough(1), 2);
      expect(progress.unlockedThrough(0), 1);
      expect(progress.unlockedThrough(2), 1);
      expect((await store.stackProgress('girl')).unlockedThrough(1), 1);
      await expectLater(
        model.create(
          GameConfig(game: Game.stackMatch, level: 2, players: ['girl']),
        ),
        throwsStateError,
      );
      final next = await model.create(
        GameConfig(game: Game.stackMatch, level: 2),
      );
      expect(next.state.config.level, 2);
    },
  );

  test('tutorial, loss and abandonment never unlock', () async {
    for (final session in [
      stackFinished(
        'tutorial',
        tutorial: true,
        levelVersion: stackMatchLevelVersion,
      ),
      stackFinished(
        'loss',
        outcome: 'lost',
        levelVersion: stackMatchLevelVersion,
      ),
      stackFinished(
        'abandoned',
        outcome: 'abandoned',
        levelVersion: stackMatchLevelVersion,
      ),
    ]) {
      await settle(session);
    }
    expect((await store.stackProgress('boy')).completed, isEmpty);
    final tutorial = await model.create(
      GameConfig(game: Game.stackMatch, mode: 'tutorial', level: 5),
    );
    expect(tutorial.state.data['total'], 12);
  });

  test(
    'failed settlement does not unlock and a successful retry unlocks once',
    () async {
      final session = stackFinished(
        'retry',
        levelVersion: stackMatchLevelVersion,
      );
      await store.save(session);
      await store.db.update('game_sessions_v2', {'revision': 999});
      await expectLater(store.settle(session), throwsStateError);
      expect((await store.stackProgress('boy')).unlockedThrough(1), 1);
      expect(await store.db.query('level_reward_claims_v2'), isEmpty);
      await store.db.update('game_sessions_v2', {
        'revision': session.state.revision,
      });
      await store.settle(session);
      await store.settle(session);
      expect((await store.stackProgress('boy')).unlockedThrough(1), 2);
      expect(await store.db.query('participant_results_v2'), hasLength(1));
    },
  );

  test(
    'legacy clears are inherited without letting old later wins skip gaps',
    () async {
      await settle(stackFinished('old3', level: 3));
      expect((await store.stackProgress('boy')).unlockedThrough(1), 1);
      await settle(stackFinished('old1'));
      expect((await store.stackProgress('boy')).unlockedThrough(1), 2);
      await settle(
        stackFinished('new2', level: 2, levelVersion: stackMatchLevelVersion),
      );
      expect((await store.stackProgress('boy')).unlockedThrough(1), 4);
      final old = GameConfig(
        game: Game.stackMatch,
        level: 5,
        levelVersion: 'stack-v1',
      );
      final session = Session(
        id: 'legacy-active',
        seed: 1,
        createdAt: DateTime.utc(2026),
        state: Rules.create(old, 1),
      );
      await store.save(session);
      final json = jsonEncode(session.toJson());
      final restored = (await store.active())[Game.stackMatch]!;
      expect(jsonEncode(restored.toJson()), json);
      expect(stackMatchAvailable(restored.state), isNotEmpty);
      expect(restored.state.data['total'], 72);
      final configJson = old.toJson()..remove('levelVersion');
      expect(GameConfig.fromJson(configJson).levelVersion, 'stack-v1');
    },
  );

  test(
    'progress survives closing the database and reopening the app',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'stack-progress-',
      );
      final path = '${directory.path}/game.db';
      var disk = await GameStore.open(factory: databaseFactoryFfi, path: path);
      try {
        final session = stackFinished(
          'disk',
          role: 'girl',
          difficulty: 2,
          levelVersion: stackMatchLevelVersion,
        );
        await disk.save(session);
        await disk.settle(session);
        await disk.close();
        disk = await GameStore.open(factory: databaseFactoryFfi, path: path);
        final reopened = IslandModel(store: disk, audioEnabled: false);
        await reopened.load();
        expect(reopened.stackProgressFor('girl').unlockedThrough(2), 2);
        expect(reopened.stackProgressFor('boy').unlockedThrough(2), 1);
        reopened.dispose();
      } finally {
        await disk.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
