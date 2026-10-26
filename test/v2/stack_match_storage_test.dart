import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Session stackFinished(
  String id, {
  String role = 'boy',
  int difficulty = 1,
  int level = 1,
  String levelVersion = 'stack-v1',
  bool assisted = false,
  String outcome = 'won',
  bool tutorial = false,
  int? hints,
  int? shuffles,
  DateTime? endedAt,
}) {
  final config = GameConfig(
    game: Game.stackMatch,
    players: [role],
    difficulty: difficulty,
    level: level,
    levelVersion: levelVersion,
    mode: tutorial ? 'tutorial' : 'standard',
  );
  final total = stackMatchProfile(config).total;
  return Session(
    id: id,
    seed: 42,
    createdAt: DateTime.utc(2026, 10, 25),
    endedAt: endedAt ?? DateTime.utc(2026, 10, 25, 12),
    durationMs: 45000,
    state: RuleState(
      config,
      {
        'started': true,
        'assisted': assisted,
        'outcome': outcome,
        'reason': outcome == 'won' ? 'cleared' : 'trayFull',
        'total': total,
        'removed': outcome == 'won' ? total : 12,
        'moves': total,
        'hints': hints ?? (assisted ? 1 : 0),
        'shuffles': ?shuffles,
        'undos': 0,
        'stashes': 0,
        'awaitingRescue': false,
      },
      42,
      100,
    ),
  );
}

void main() {
  sqfliteFfiInit();
  late GameStore store;
  setUp(() async {
    store = await GameStore.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
  });
  tearDown(() => store.close());

  Future<Json> settle(Session session) async {
    await store.save(session);
    return store.settle(session);
  }

  test(
    'shuffle snapshot and result preserve separate shuffle and old hint counts',
    () async {
      final config = GameConfig(game: Game.stackMatch, difficulty: 0);
      final initial = Rules.create(config, 42);
      final shuffled = Rules.apply(
        initial,
        'shuffle',
        {},
        revision: initial.revision,
      );
      expect(shuffled.accepted, true);
      expect(shuffled.state.data['shuffles'], 1);
      expect(shuffled.state.data['hints'], 0);
      expect(shuffled.state.assisted, true);
      final session = Session(
        id: 'shuffled-save',
        seed: 42,
        createdAt: DateTime.utc(2026, 10, 26),
        state: shuffled.state,
        durationMs: 12000,
      );
      await store.save(session);
      final restored = (await store.active())[Game.stackMatch]!;
      expect(jsonEncode(restored.toJson()), jsonEncode(session.toJson()));
      restored.state = Rules.apply(
        restored.state,
        'abandon',
        {},
        revision: restored.state.revision,
      ).state;
      restored.endedAt = DateTime.utc(2026, 10, 26, 0, 1);
      await store.save(restored);
      final receipt = await store.settle(restored);
      expect(receipt['results'].single['metrics']['shuffles'], 1);
      expect(receipt['results'].single['metrics']['hints'], 0);
      expect(receipt['results'].single['assisted'], true);
      expect(receipt['results'].single['reward'], 0);
      expect(await store.settle(restored), receipt);
    },
  );

  test(
    'shuffle-assisted completion receives base reward and keeps old hint history',
    () async {
      final receipt = await settle(
        stackFinished('shuffled-win', assisted: true, shuffles: 2, hints: 1),
      );
      final result = receipt['results'].single;
      expect(result['metrics']['shuffles'], 2);
      expect(result['metrics']['hints'], 1);
      expect(result['reward'], 20);
      expect(result['breakdown'], {'关卡首次通关': 20});
      expect((await store.records()).single['metrics']['shuffles'], 2);
    },
  );

  test(
    'legacy terminal without shuffle keeps exact digest and adjusted receipt on retry',
    () async {
      await settle(stackFinished('legacy-assisted', assisted: true));
      final session = stackFinished('legacy-independent');
      await settle(session);
      // Explicit pre-shuffle payload: do not derive it from current Settlement.
      final legacyResult = <String, dynamic>{
        'seat': 0,
        'player': 'boy',
        'outcome': 'won',
        'reason': 'cleared',
        'metrics': {
          'moves': 72,
          'hints': 0,
          'total': 72,
          'removed': 72,
          'undos': 0,
          'stashes': 0,
        },
        'rawScore': null,
        'assisted': false,
        'eligible': true,
        'reward': 30,
        'breakdown': {'关卡首次通关': 20, '首次独立通关': 10},
      };
      final legacyInput = <String, dynamic>{
        'rules': rulesVersion,
        'policy': rewardVersion,
        'config': session.state.config.toJson(),
        'revision': 100,
        'durationMs': 45000,
        'endedAt': session.endedAt!.toUtc().toIso8601String(),
        'started': true,
        'results': [legacyResult],
      };
      final legacyReceipt = <String, dynamic>{
        ...legacyInput,
        'results': [
          {
            ...legacyResult,
            'reward': 10,
            'breakdown': {'首次独立通关': 10},
            'potentialReward': 30,
            'alreadyClaimed': ['关卡首次通关'],
          },
        ],
      };
      await store.db.update(
        'game_sessions_v2',
        {
          'result_digest': jsonEncode(legacyInput),
          'receipt_json': jsonEncode(legacyReceipt),
        },
        where: 'session_id=?',
        whereArgs: [session.id],
      );
      final restored = Session.fromJson(
        jsonDecode(jsonEncode(session.toJson())),
      );
      expect(restored.state.data.containsKey('shuffles'), false);
      expect(
        jsonEncode(
          Settlement(
            restored.state,
            restored.durationMs,
            restored.endedAt!,
          ).toJson(),
        ),
        jsonEncode(legacyInput),
      );
      expect(await store.settle(restored), legacyReceipt);
      expect((await store.familyRanking()).first['points'], 30);
      expect(await store.db.query('reward_entries_v2'), hasLength(2));
      expect(await store.db.query('level_reward_claims_v2'), hasLength(2));
    },
  );

  test(
    'first clear pays once; assisted then independent only pays bonus',
    () async {
      final first = await settle(stackFinished('assisted', assisted: true));
      expect(first['results'].single['reward'], 20);
      expect(first['results'].single['breakdown'], {'关卡首次通关': 20});

      final independent = stackFinished('independent');
      final bonus = await settle(independent);
      expect(bonus['results'].single['reward'], 10);
      expect(bonus['results'].single['potentialReward'], 30);
      expect(bonus['results'].single['breakdown'], {'首次独立通关': 10});
      expect(bonus['results'].single['alreadyClaimed'], ['关卡首次通关']);
      expect(await store.settle(independent), bonus);

      final replay = stackFinished('replay');
      final duplicate = await settle(replay);
      expect(duplicate['results'].single['reward'], 0);
      expect(duplicate['results'].single['breakdown'], isEmpty);
      expect(duplicate['results'].single['alreadyClaimed'], hasLength(2));
      expect(await store.settle(replay), duplicate);
      expect(await store.records(), hasLength(3));
      expect(await store.db.query('level_reward_claims_v2'), hasLength(2));
      expect((await store.familyRanking()).first['points'], 30);

      replay.durationMs++;
      await expectLater(store.settle(replay), throwsStateError);
    },
  );

  test(
    'claim identity separates family member, difficulty, level and version',
    () async {
      for (final session in [
        stackFinished('first'),
        stackFinished('other-role', role: 'girl'),
        stackFinished('other-difficulty', difficulty: 0),
        stackFinished('other-level', level: 2),
        stackFinished('other-version', levelVersion: 'stack-v2'),
      ]) {
        final receipt = await settle(session);
        expect(receipt['results'].single['reward'], greaterThan(0));
      }
      expect(await store.db.query('level_reward_claims_v2'), hasLength(10));
      final ranking = await store.familyRanking();
      expect(ranking.firstWhere((r) => r['player'] == 'boy')['points'], 110);
      expect(ranking.firstWhere((r) => r['player'] == 'girl')['points'], 30);
    },
  );

  test(
    'tutorial, loss and abandonment never claim rewards or enter records ranking',
    () async {
      for (final session in [
        stackFinished('tutorial', tutorial: true),
        stackFinished('loss', outcome: 'lost'),
        stackFinished('abandon', outcome: 'abandoned'),
      ]) {
        final result = (await settle(session))['results'].single;
        expect(result['reward'], 0);
        expect(result['eligible'], false);
      }
      expect(await store.db.query('level_reward_claims_v2'), isEmpty);
      expect(await store.records(), hasLength(3));
      final actual = (await settle(
        stackFinished('real-clear'),
      ))['results'].single;
      expect(actual['reward'], 30);
    },
  );

  test(
    'failed ledger write rolls back claims, receipt and result before retry',
    () async {
      final session = stackFinished('atomic');
      await store.save(session);
      await store.db.execute(
        "CREATE TRIGGER reject_stack_reward BEFORE INSERT ON reward_entries_v2 BEGIN SELECT RAISE(ABORT,'test full disk'); END",
      );
      await expectLater(
        store.settle(session),
        throwsA(isA<DatabaseException>()),
      );
      expect(await store.db.query('level_reward_claims_v2'), isEmpty);
      expect(await store.db.query('participant_results_v2'), isEmpty);
      final active = (await store.db.query('game_sessions_v2')).single;
      expect(active['status'], 'active');
      expect(active['result_digest'], isNull);
      expect(active['receipt_json'], isNull);
      expect(await store.active(), hasLength(1));
      await store.db.execute('DROP TRIGGER reject_stack_reward');
      final receipt = await store.settle(session);
      expect(receipt['results'].single['reward'], 30);
      expect(await store.settle(session), receipt);
      expect(await store.db.query('level_reward_claims_v2'), hasLength(2));
    },
  );

  test('first-clear bonus uses the week it was actually earned', () async {
    await settle(
      stackFinished(
        'last-week',
        assisted: true,
        endedAt: DateTime.parse('2026-10-25T15:59:59Z'),
      ),
    );
    await settle(
      stackFinished(
        'next-week',
        endedAt: DateTime.parse('2026-10-25T16:00:00Z'),
      ),
    );
    expect((await store.familyRanking(week: '2026-10-19')).first['points'], 20);
    expect((await store.familyRanking(week: '2026-10-26')).first['points'], 10);
  });

  test(
    'rescue snapshot retains the tray, reserve, tools and elapsed time',
    () async {
      final config = GameConfig(game: Game.stackMatch, difficulty: 2, level: 4);
      final initial = Rules.create(config, 24);
      final data = copyJson(initial.data)
        ..addAll({
          'tray': [1, 2, 3, 4, 5, 6, 7],
          'reserve': [8, 9, 10],
          'awaitingRescue': true,
          'assisted': true,
          'stashes': 1,
        });
      final session = Session(
        id: 'rescue',
        seed: 24,
        createdAt: DateTime.utc(2026),
        state: RuleState(config, data, initial.rng, 23),
        durationMs: 45000,
      );
      await store.save(session);
      final restored = (await store.active())[Game.stackMatch]!;
      expect(jsonEncode(restored.toJson()), jsonEncode(session.toJson()));
    },
  );

  test(
    'version 4 upgrade preserves six-game saves, receipts, totals and settings',
    () async {
      final dir = await Directory.systemTemp.createTemp('puzzle-stack-v5-');
      final path = '${dir.path}/puzzle.db';
      var fixture = await GameStore.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      final oldConfigs = [
        GameConfig(game: Game.gobang, mode: 'local', players: ['boy', 'girl']),
        GameConfig(game: Game.game2048),
        GameConfig(game: Game.match3),
        GameConfig(game: Game.flying, players: ['boy', null, null, null]),
        GameConfig(game: Game.sudoku),
        GameConfig(game: Game.memory),
      ];
      final settledSessions = <Session>[];
      for (final config in oldConfigs) {
        final initial = Rules.create(config, 12);
        final finishedState = config.game == Game.game2048
            ? RuleState(
                config,
                {
                  ...copyJson(initial.data),
                  'started': true,
                  'outcome': 'lost',
                  'reason': 'noMoves',
                  'highest': 128,
                  'score': 1024,
                },
                initial.rng,
                10,
              )
            : Rules.apply(initial, 'abandon', {}, revision: 0).state;
        final finished = Session(
          id: 'finished-${config.game.name}',
          seed: 12,
          createdAt: DateTime.utc(2026),
          endedAt: DateTime.utc(2026, 1, 1, 0, 1),
          state: finishedState,
        );
        await fixture.save(finished);
        await fixture.settle(finished);
        settledSessions.add(finished);
        await fixture.save(
          Session(
            id: 'active-${config.game.name}',
            seed: 12,
            createdAt: DateTime.utc(2026),
            state: initial,
          ),
        );
      }
      await fixture.setSetting('role', 'grandma');
      final records = await fixture.records();
      final totals = await fixture.familyRanking();
      expect(totals.first['points'], 10);
      final snapshots = [
        for (final s in (await fixture.active()).values) s.toJson(),
      ];
      // Reproduce the released v4 schema, which had no claim table or receipt.
      await fixture.db.execute('DROP TABLE level_reward_claims_v2');
      await fixture.db.execute(
        'ALTER TABLE game_sessions_v2 DROP COLUMN receipt_json',
      );
      await fixture.db.setVersion(4);
      await fixture.close();

      fixture = await GameStore.open(factory: databaseFactoryFfi, path: path);
      expect(await fixture.db.getVersion(), 5);
      expect(await fixture.records(), records);
      expect(await fixture.familyRanking(), totals);
      expect([
        for (final s in (await fixture.active()).values) s.toJson(),
      ], snapshots);
      expect((await fixture.settings())['role'], 'grandma');
      expect(await fixture.db.query('level_reward_claims_v2'), isEmpty);
      final oldReceipts = await fixture.db.query(
        'game_sessions_v2',
        where: "status='settled'",
      );
      expect(oldReceipts, hasLength(6));
      expect(
        oldReceipts.every((r) => r['receipt_json'] == r['result_digest']),
        true,
      );
      for (final session in settledSessions) {
        expect(
          await fixture.settle(session),
          Settlement(
            session.state,
            session.durationMs,
            session.endedAt!,
          ).toJson(),
        );
      }
      await fixture.close();
      await dir.delete(recursive: true);
    },
  );
}
