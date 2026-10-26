import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/sound.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_audio.dart';

class _Model extends IslandModel {
  bool failRefresh = false;
  _Model({required super.store, required super.sound});
  @override
  Future<void> refresh() async {
    if (failRefresh) throw StateError('test refresh failure');
    await super.refresh();
  }
}

class _Clock implements ActiveClock {
  int elapsed = 0;
  bool running = false;
  void advance(int ms) {
    if (running) elapsed += ms;
  }

  @override
  int get elapsedMilliseconds => elapsed;
  @override
  bool get isRunning => running;
  @override
  void start() => running = true;
  @override
  void stop() => running = false;
}

void main() {
  sqfliteFfiInit();
  late GameStore store;
  late _Model model;
  late FakeChannel music, effect;
  late List<String> audio;

  setUp(() async {
    store = await GameStore.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    audio = [];
    music = FakeChannel('music', audio);
    effect = FakeChannel('effect', audio);
    model = _Model(
      store: store,
      sound: Sound(music: music, effect: effect),
    );
    await model.load();
  });
  tearDown(() async {
    model.dispose();
    await model.sound.idle;
    await store.close();
  });

  Future<PlayController> create(_Clock clock, {bool tutorial = false}) async {
    final config = GameConfig(
      game: Game.stackMatch,
      difficulty: 2,
      mode: tutorial ? 'tutorial' : 'standard',
    );
    final session = Session(
      id: 'stack-controller',
      seed: 1,
      createdAt: DateTime.utc(2026),
      state: Rules.create(config, 1),
    );
    await store.save(session);
    model.sound.game(Game.stackMatch);
    return PlayController(model, session, clock: clock);
  }

  Future<void> fillTray(PlayController c, _Clock clock) async {
    for (var i = 0; i < 7; i++) {
      final tiles = {
        for (final tile in c.state.data['tiles'] as List)
          tile['id'] as int: tile['kind'] as int,
      };
      final counts = <int, int>{};
      for (final id in c.state.data['tray'] as List) {
        final kind = tiles[id]!;
        counts[kind] = (counts[kind] ?? 0) + 1;
      }
      final id = stackMatchAvailable(
        c.state,
      ).firstWhere((id) => (counts[tiles[id]] ?? 0) < 2);
      clock.advance(100);
      await c.command('pick', {'id': id});
    }
    expect(c.awaitingRescue, isTrue);
  }

  test(
    'full tray freezes time/audio; saved rescue cannot resume board or clock',
    () async {
      final clock = _Clock();
      final c = await create(clock);
      await fillTray(c, clock);
      await model.sound.idle;
      expect(clock.isRunning, isFalse);
      expect(c.canInput, isFalse);
      expect(music.playing, isNull);
      expect(effect.playing, isNull);
      final duration = c.session.durationMs;
      final revision = c.state.revision;
      await c.command('pick', {
        'id': (c.state.data['remaining'] as List).first,
      });
      await c.command('shuffle');
      expect(c.state.revision, revision);
      expect(c.state.data['shuffles'], 0);
      clock.advance(9000);
      await c.pause();
      expect(c.session.durationMs, duration);
      final restored = (await store.active())[Game.stackMatch]!;
      expect(restored.state.data['awaitingRescue'], isTrue);
      c.dispose();
      final resumedClock = _Clock();
      final resumed = PlayController(
        model,
        restored,
        resumed: true,
        clock: resumedClock,
      );
      await resumed.resume();
      await model.sound.idle;
      expect(resumedClock.isRunning, isFalse);
      expect(resumed.awaitingRescue, isTrue);
      expect(music.playing, isNull);
      await resumed.command('undo');
      await model.sound.idle;
      expect(resumed.awaitingRescue, isFalse);
      expect(resumed.canInput, isTrue);
      expect(resumedClock.isRunning, isTrue);
      expect(music.playing, 'audio/music/stack_match_music.mp3');
      expect(resumed.state.assisted, isTrue);
      expect(resumed.state.data['moves'], 7);
      resumed.dispose();
    },
  );

  test(
    'ending rescue persists one zero point loss and keeps music stopped',
    () async {
      final c = await create(_Clock());
      await fillTray(c, c.clock as _Clock);
      await c.command('endRescue');
      await model.sound.idle;
      expect(c.saved, isTrue);
      expect(c.state.outcome, 'lost');
      expect(c.receipt!['results'][0]['reward'], 0);
      expect(music.playing, isNull);
      expect(effect.playing, isNull);
      await c.settle();
      expect(await store.records(), hasLength(1));
      c.dispose();
    },
  );

  test(
    'abandon publishes a saved receipt before attempting any new session',
    () async {
      final c = await create(_Clock());
      await c.command('pick', {'id': stackMatchAvailable(c.state).first});
      await c.abandon();
      expect(c.state.outcome, 'abandoned');
      expect(c.saved, isTrue);
      expect(c.receipt!['results'][0]['reward'], 0);
      expect(c.error, isNull);
      expect(await store.active(), isEmpty);
      expect(await store.records(), hasLength(1));
      await c.abandon();
      expect(await store.records(), hasLength(1));
      c.dispose();
    },
  );

  test(
    'a refresh failure after settlement keeps the committed award and allows exit',
    () async {
      final c = await create(_Clock());
      model.failRefresh = true;
      for (final id in stackMatchLevel(c.state.config).solution) {
        await c.command('pick', {'id': id});
      }
      expect(c.saved, isTrue);
      expect(c.state.outcome, 'won');
      expect(c.error, isNull);
      expect(c.notice, contains('记录已保存'));
      expect(c.receipt!['results'][0]['reward'], 40);
      await c.settle();
      expect(await store.records(), hasLength(1));
      expect((await store.familyRanking()).first['points'], 40);
      c.dispose();
    },
  );

  test(
    'shuffle before first pick remains untimed and paused work is discarded',
    () async {
      final clock = _Clock();
      final c = await create(clock, tutorial: true);
      final original = c.state.toJson();
      final pending = c.command('shuffle');
      await c.pause();
      await pending;
      expect(c.state.toJson(), original);
      expect(c.state.data['shuffles'], 0);
      expect(c.state.revision, 0);
      expect(c.thinking, isFalse);
      await c.resume();
      await c.command('shuffle');
      expect(c.state.data['shuffles'], 1);
      expect(c.state.assisted, isTrue);
      expect(c.state.started, isFalse);
      expect(clock.isRunning, isFalse);
      expect(c.state.data['tiles'], isNot(original['data']['tiles']));
      expect(c.state.data['remaining'], original['data']['remaining']);
      expect(c.state.data['tray'], original['data']['tray']);
      expect(c.state.data['reserve'], original['data']['reserve']);
      await c.command('shuffle');
      await c.command('shuffle');
      expect(c.state.data['shuffles'], 3);
      final exhausted = c.state.toJson();
      await c.command('shuffle');
      expect(c.state.toJson(), exhausted);
      expect(c.notice, isNotNull);
      c.dispose();
    },
  );
}
