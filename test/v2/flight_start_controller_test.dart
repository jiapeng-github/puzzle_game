import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  Future<PlayController> start(List<String?> players) async {
    final session = Session(
      id: 'flight-start',
      seed: 42,
      createdAt: DateTime.utc(2026, 11, 27),
      state: Rules.create(
        GameConfig(game: Game.flying, mode: 'adventure', players: players),
        42,
      ),
    );
    await store.save(session);
    return PlayController(model, session);
  }

  test(
    'adventure waits for the human in seat one without any automatic opening roll',
    () async {
      final controller = await start(['girl', null, null, null]);
      addTearDown(controller.dispose);
      // Longer than the normal 550 ms computer-action delay.
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(controller.state.data['turn'], 0);
      expect(controller.state.data['rolls'], 0);
      expect(controller.state.data['dice'], 0);
      expect(
        controller.state.data['planes'],
        List.generate(4, (_) => List.filled(4, -1)),
      );
      expect(controller.state.started, isFalse);
      expect(controller.session.durationMs, 0);
      expect(controller.canInput, isTrue);
      final persisted = (await store.active())[Game.flying]!;
      expect(persisted.state.toJson(), controller.state.toJson());
    },
  );

  test(
    'a configured computer in seat one still takes the first adventure turn',
    () async {
      final controller = await start([null, 'boy', null, null]);
      addTearDown(controller.dispose);
      expect(controller.state.data['turn'], 0);
      expect(controller.state.data['rolls'], 0);
      for (
        var wait = 0;
        wait < 100 && controller.state.data['rolls'] == 0;
        wait++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await controller.pause();
      expect(controller.state.data['rolls'], 1);
      final roll = (controller.state.data['flightEvents'] as List).firstWhere(
        (event) => event['kind'] == 'roll',
      );
      expect(roll['seat'], 0);
      expect(controller.state.started, isTrue);
    },
  );

  test(
    'resuming an adventure save preserves a later human turn and earlier moves',
    () async {
      final initial = Rules.create(
        GameConfig(
          game: Game.flying,
          mode: 'adventure',
          players: ['girl', null, 'dad', null],
        ),
        4,
      );
      final data = copyJson(initial.data)
        ..addAll({'turn': 2, 'rolls': 11, 'rollId': 11, 'started': true});
      data['planes'][2][0] = 17;
      final state = RuleState(initial.config, data, initial.rng, 16);
      final session = Session(
        id: 'flight-restored',
        seed: 4,
        createdAt: DateTime.utc(2026, 11, 26),
        state: state,
      );
      await store.save(session);
      final loaded = (await store.active())[Game.flying]!;
      final controller = PlayController(model, loaded, resumed: true);
      addTearDown(controller.dispose);
      await controller.resume();
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(controller.state.toJson(), state.toJson());
      expect(controller.state.data['turn'], 2);
      expect(controller.state.data['rolls'], 11);
      expect(controller.state.data['planes'][2][0], 17);
      expect(controller.canInput, isTrue);
    },
  );
}
