import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/design.dart';
import 'package:puzzle_game/v2/play.dart';
import 'package:puzzle_game/v2/stack_match.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  Future<({PlayController c, GameStore store, List<int> solution})> open(
    WidgetTester tester, {
    int picks = 0,
    bool stashed = false,
    bool reduced = false,
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = (await tester.runAsync(
      () => GameStore.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      ),
    ))!;
    final model = IslandModel(store: store, audioEnabled: false);
    await tester.runAsync(model.load);
    model.preferences['reducedMotion'] = reduced;
    final config = GameConfig(game: Game.stackMatch, mode: 'tutorial');
    final solution = stackMatchLevel(config).solution;
    var state = Rules.create(config, 1);
    for (final id in solution.take(picks)) {
      state = Rules.apply(state, 'pick', {
        'id': id,
      }, revision: state.revision).state;
    }
    if (stashed) {
      state = Rules.apply(state, 'stash', {}, revision: state.revision).state;
    }
    final session = Session(
      id: 'stack-animation',
      seed: 1,
      createdAt: DateTime.utc(2026),
      state: state,
    );
    await tester.runAsync(() => store.save(session));
    await tester.pumpWidget(
      MaterialApp(
        theme: islandTheme(),
        home: PlayPage(model: model, session: session),
      ),
    );
    await tester.pump();
    final c = tester.widget<StackMatchBoard>(find.byType(StackMatchBoard)).c;
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await tester.runAsync(store.close);
    });
    return (c: c, store: store, solution: solution);
  }

  Future<void> finishIO(WidgetTester tester, PlayController c) async {
    await tester.runAsync(() async {
      for (var i = 0; i < 100 && c.busy; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    expect(c.error, isNull);
    expect(c.busy, isFalse);
    await tester.pump();
  }

  Finder board(int id) => find.byKey(ValueKey('stack-board-tile-$id'));
  Finder tray(int id) => find.byKey(ValueKey('stack-tray-card-$id'));
  final flight = find.byKey(const ValueKey('stack-pick-flight'));
  final burst = find.byKey(const ValueKey('stack-match-burst'));

  testWidgets('a pick is saved once while its single visual flies and lands', (
    tester,
  ) async {
    final h = await open(tester);
    final id = h.solution.first;
    final from = tester.getRect(board(id));
    await tester.tap(board(id));
    await tester.pump();
    await finishIO(tester, h.c);
    expect(h.c.state.data['tray'], [id]);
    expect(flight, findsOneWidget);
    expect(board(id), findsNothing);
    expect(tray(id), findsNothing); // No destination duplicate during flight.
    final saved = (await tester.runAsync(h.store.active))!;
    expect(saved[Game.stackMatch]!.state.data['tray'], [id]);
    await tester.pump(const Duration(milliseconds: 160));
    expect(h.c.state.data['moves'], 1);
    expect(tester.getRect(flight).center, isNot(from.center));
    await tester.pump(const Duration(milliseconds: 150));
    expect(flight, findsNothing);
    expect(tray(id), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.takeException(), isNull);
    expect(h.c.state.data['moves'], 1);
  });

  testWidgets('rapid taps are retained during a flight and saved in order', (
    tester,
  ) async {
    final h = await open(tester);
    for (final id in h.solution.take(3)) {
      await tester.tap(board(id));
      await tester.pump();
    }
    await finishIO(tester, h.c);
    await tester.pump(const Duration(seconds: 1));
    await finishIO(tester, h.c);
    expect(h.c.state.data['moves'], 3);
    var expected = Rules.create(h.c.state.config, 1);
    for (final id in h.solution.take(3)) {
      expected = Rules.apply(expected, 'pick', {
        'id': id,
      }, revision: expected.revision).state;
    }
    expect(h.c.state.data['tray'], expected.data['tray']);
    final saved = (await tester.runAsync(h.store.active))!;
    expect(saved[Game.stackMatch]!.state.revision, h.c.state.revision);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a triple lands together, disappears together, then survivors close the gap',
    (tester) async {
      final h = await open(tester, picks: 4);
      final before = ints(h.c.state.data['tray']);
      final id = h.solution[4];
      final matching = [h.solution[0], h.solution[2], id];
      await tester.tap(board(id));
      await tester.pump();
      await finishIO(tester, h.c);
      expect(h.c.state.data['removed'], 3);
      expect(h.c.state.data['tray'], hasLength(2));
      expect(find.text('消除 0/12'), findsOneWidget);
      for (final old in before) {
        expect(tray(old), findsOneWidget);
      }
      await tester.pump(const Duration(milliseconds: 310));
      expect(flight, findsNothing);
      for (final same in matching) {
        expect(tray(same), findsOneWidget);
      }
      final survivor = ints(h.c.state.data['tray']).first;
      final oldX = tester.getRect(tray(survivor)).left;
      await tester.pump(const Duration(milliseconds: 170));
      expect(burst, findsOneWidget);
      for (final same in matching) {
        expect(tray(same), findsOneWidget);
      }
      await tester.pump(const Duration(milliseconds: 140));
      for (final same in matching) {
        expect(tray(same), findsNothing);
      }
      expect(tester.getRect(tray(survivor)).left, lessThan(oldX));
      await tester.pump(const Duration(milliseconds: 120));
      expect(burst, findsNothing);
      expect(find.text('消除 3/12'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(h.c.state.data['moves'], 5);
    },
  );

  testWidgets(
    'the final triple finishes before the saved result replaces the board',
    (tester) async {
      final h = await open(tester, picks: 11);
      final finalTriple = [...ints(h.c.state.data['tray']), h.solution.last];
      await tester.tap(board(h.solution.last));
      await tester.pump();
      await finishIO(tester, h.c);
      expect(h.c.state.outcome, 'won');
      expect(h.c.saved, isTrue);
      expect(find.byType(StackMatchResult), findsNothing);
      await tester.pump(const Duration(milliseconds: 310));
      for (final id in finalTriple) {
        expect(tray(id), findsOneWidget);
      }
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.byType(StackMatchResult), findsOneWidget);
      expect(find.byType(StackMatchBoard), findsNothing);
      expect(tester.takeException(), isNull);
      expect((await tester.runAsync(h.store.records))!, hasLength(1));
    },
  );

  testWidgets(
    'returning a reserve card uses the same single-card flight on a short screen',
    (tester) async {
      final h = await open(
        tester,
        picks: 4,
        stashed: true,
        size: const Size(960, 432),
      );
      final id = ints(h.c.state.data['reserve']).first;
      await tester.tap(find.byKey(const ValueKey('stack-reserve-slot-0')));
      await tester.pump();
      await finishIO(tester, h.c);
      expect(flight, findsOneWidget);
      expect(h.c.state.data['reserve'], hasLength(2));
      expect(tray(id), findsNothing);
      await tester.pump(const Duration(milliseconds: 380));
      expect(tray(id), findsOneWidget);
      expect(flight, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pausing cancels the presentation without rolling back or replaying the saved pick',
    (tester) async {
      final h = await open(tester);
      await tester.tap(board(h.solution.first));
      await tester.pump();
      await finishIO(tester, h.c);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.runAsync(h.c.pause);
      await tester.pump();
      expect(flight, findsNothing);
      expect(find.byType(StackMatchBoard), findsNothing);
      await tester.runAsync(h.c.resume);
      await tester.pump(const Duration(milliseconds: 800));
      expect(flight, findsNothing);
      expect(tray(h.solution.first), findsOneWidget);
      expect(h.c.state.data['moves'], 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('resizing a flight lands at the saved slot in the new layout', (
    tester,
  ) async {
    final h = await open(tester);
    await tester.tap(board(h.solution.first));
    await tester.pump();
    await finishIO(tester, h.c);
    await tester.pump(const Duration(milliseconds: 120));
    tester.view.physicalSize = const Size(960, 432);
    await tester.pump();
    await tester.pump();
    expect(flight, findsNothing);
    expect(tray(h.solution.first), findsOneWidget);
    final rect = tester.getRect(tray(h.solution.first));
    expect(rect.right, lessThanOrEqualTo(960));
    expect(rect.bottom, lessThanOrEqualTo(432));
    expect(h.c.state.data['moves'], 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion updates the triple without travel or particles', (
    tester,
  ) async {
    final h = await open(tester, picks: 4, reduced: true);
    await tester.tap(board(h.solution[4]));
    await tester.pump();
    await finishIO(tester, h.c);
    expect(flight, findsNothing);
    expect(burst, findsNothing);
    expect(h.c.state.data['removed'], 3);
    for (final id in ints(h.c.state.data['tray'])) {
      expect(tray(id), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
