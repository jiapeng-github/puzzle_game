import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/design.dart';
import 'package:puzzle_game/v2/play.dart';
import 'package:puzzle_game/v2/stack_match.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  setUpAll(() async {
    for (final font in {
      'Noto Sans SC': 'NotoSansSC',
      'Rubik': 'Rubik',
      'Plus Jakarta Sans': 'PlusJakartaSans',
    }.entries) {
      await (FontLoader(font.key)
            ..addFont(rootBundle.load('assets/fonts/${font.value}[wght].ttf')))
          .load();
    }
  });
  for (final size in [const Size(960, 432), const Size(1280, 800)]) {
    for (final scale in [1.0, 1.4]) {
      testWidgets(
        'stack setup ${size.width} scale $scale keeps choices and start visible',
        (tester) async {
          _screen(tester, size);
          await tester.pumpWidget(
            _app(const StackMatchSetupPage(role: 'boy'), scale),
          );
          expect(tester.takeException(), isNull);
          for (var i = 0; i < 3; i++) {
            await tester.tap(find.byKey(ValueKey('stack-tier-$i')));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final optionsViewport = tester.getRect(
              find.byKey(const ValueKey('stack-setup-options-viewport')),
            );
            for (var level = 1; level <= 5; level++) {
              final choice = find.byKey(ValueKey('stack-level-$level'));
              final rect = tester.getRect(choice);
              expect(rect.top, greaterThanOrEqualTo(optionsViewport.top));
              expect(rect.bottom, lessThanOrEqualTo(optionsViewport.bottom));
              expect(rect.height, greaterThanOrEqualTo(44));
              expect(choice.hitTestable(), findsOneWidget);
              final tap = tester
                  .widget<InkWell>(
                    find.descendant(of: choice, matching: find.byType(InkWell)),
                  )
                  .onTap;
              expect(tap == null, level > 1);
            }
            for (final key in [
              'stack-level-5',
              'stack-start',
              'stack-tutorial',
            ]) {
              _visible(tester, find.byKey(ValueKey(key)), size);
            }
          }
        },
      );
      testWidgets(
        'stack board ${size.width} scale $scale keeps seven slots and all tools visible',
        (tester) async {
          _screen(tester, size);
          final store = (await tester.runAsync(
            () => GameStore.open(
              factory: databaseFactoryFfi,
              path: inMemoryDatabasePath,
            ),
          ))!;
          final model = IslandModel(store: store, audioEnabled: false);
          await tester.runAsync(model.load);
          final state = Rules.create(
            GameConfig(game: Game.stackMatch, difficulty: 2, level: 5),
            42,
          );
          final session = Session(
            id: 'stack-layout',
            seed: 42,
            createdAt: DateTime.utc(2026),
            state: state,
          );
          await tester.runAsync(() => store.save(session));
          await tester.pumpWidget(
            _app(PlayPage(model: model, session: session), scale),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byKey(const ValueKey('stack-tool-hint')), findsNothing);
          expect(find.text('洗牌 3'), findsOneWidget);
          for (var i = 0; i < 7; i++) {
            _visible(tester, find.byKey(ValueKey('stack-tray-slot-$i')), size);
          }
          for (var i = 0; i < 3; i++) {
            final finder = find.byKey(ValueKey('stack-reserve-slot-$i'));
            _visible(tester, finder, size);
            expect(tester.getSize(finder).height, greaterThanOrEqualTo(44));
          }
          for (final command in ['undo', 'shuffle', 'stash']) {
            final finder = find.byKey(ValueKey('stack-tool-$command'));
            _visible(tester, finder, size);
            expect(tester.getSize(finder).height, greaterThanOrEqualTo(44));
          }
          final available = stackMatchAvailable(state);
          final boardViewport = tester.getRect(
            find.byKey(const ValueKey('stack-board-viewport')),
          );
          for (final id in available) {
            final finder = find.byKey(ValueKey('stack-board-tile-$id'));
            expect(
              tester.getSize(finder).shortestSide,
              greaterThanOrEqualTo(44),
            );
            final tileRect = tester.getRect(finder);
            expect(tileRect.left, greaterThanOrEqualTo(boardViewport.left));
            expect(tileRect.right, lessThanOrEqualTo(boardViewport.right));
            expect(tileRect.top, greaterThanOrEqualTo(boardViewport.top));
            expect(tileRect.bottom, lessThanOrEqualTo(boardViewport.bottom));
          }
          final tile = find.byKey(
            ValueKey('stack-board-tile-${available.first}'),
          );
          await tester.ensureVisible(tile);
          await tester.tap(tile);
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 400));
          });
          await tester.pumpAndSettle();
          expect(session.state.data['tray'], hasLength(1));
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          model.dispose();
          await tester.runAsync(store.close);
        },
      );
    }
  }
  testWidgets(
    'stack result failed save keeps recovery and navigation visible',
    (tester) async {
      const size = Size(960, 432);
      _screen(tester, size);
      final store = (await tester.runAsync(
        () => GameStore.open(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        ),
      ))!;
      final model = IslandModel(store: store, audioEnabled: false);
      await tester.runAsync(model.load);
      final config = GameConfig(game: Game.stackMatch, difficulty: 0);
      var state = Rules.create(config, 42);
      for (final id in stackMatchLevel(config).solution) {
        state = Rules.apply(state, 'pick', {
          'id': id,
        }, revision: state.revision).state;
      }
      expect(state.outcome, 'won');
      final session = Session(
        id: 'stack-result-failure',
        seed: 42,
        createdAt: DateTime.utc(2026),
        endedAt: DateTime.utc(2026, 1, 1, 0, 1),
        state: state,
      );
      await tester.runAsync(() => store.save(session));
      await tester.runAsync(
        () => store.db.update('game_sessions_v2', {'revision': 999}),
      );
      await tester.pumpWidget(
        _app(PlayPage(model: model, session: session), 1.4),
      );
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('等待保存'), findsOneWidget);
      expect(find.textContaining('记录已保存'), findsNothing);
      final result = find.byKey(const ValueKey('game-overlay-card'));
      for (final label in ['返回大厅', '查看纪录', '下一关', '重新保存']) {
        final finder = find.descendant(of: result, matching: find.text(label));
        _visible(tester, finder, size);
      }
      expect(find.text('重新保存').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await tester.runAsync(store.close);
    },
  );
  testWidgets('stack setup returns the selected role tier and level', (
    tester,
  ) async {
    _screen(tester, const Size(1280, 800));
    GameConfig? chosen;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              chosen = await Navigator.push<GameConfig>(
                context,
                MaterialPageRoute(
                  builder: (_) => StackMatchSetupPage(
                    role: 'girl',
                    progress: StackMatchProgress({
                      2: {1, 2, 3, 4},
                    }),
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
        1,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('stack-tier-2')));
    await tester.tap(find.byKey(const ValueKey('stack-level-5')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stack-start')));
    await tester.pumpAndSettle();
    expect(chosen?.game, Game.stackMatch);
    expect(chosen?.players, ['girl']);
    expect(chosen?.difficulty, 2);
    expect(chosen?.level, 5);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'locked stage cannot change selection and switching tier selects its frontier',
    (tester) async {
      _screen(tester, const Size(1280, 800));
      await tester.pumpWidget(
        _app(
          StackMatchSetupPage(
            role: 'boy',
            progress: StackMatchProgress({
              1: {1, 2},
              2: {1},
            }),
          ),
          1,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('stack-tier-1')));
      await tester.pump();
      expect(find.textContaining('第3关 ·'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('stack-level-5')));
      await tester.pump();
      expect(find.textContaining('第3关 ·'), findsWidgets);
      expect(find.textContaining('第5关 ·'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('stack-tier-2')));
      await tester.pump();
      expect(find.textContaining('第2关 ·'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('stack-tier-0')));
      await tester.pump();
      expect(find.textContaining('第1关 ·'), findsWidgets);
    },
  );

  testWidgets('saved win next button enters the newly unlocked stage', (
    tester,
  ) async {
    _screen(tester, const Size(1280, 800));
    final store = (await tester.runAsync(
      () => GameStore.open(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
      ),
    ))!;
    final model = IslandModel(store: store, audioEnabled: false);
    await tester.runAsync(model.load);
    final config = GameConfig(game: Game.stackMatch);
    var won = Rules.create(config, 1);
    for (final id in stackMatchLevel(config).solution) {
      won = Rules.apply(won, 'pick', {'id': id}, revision: won.revision).state;
    }
    final session = Session(
      id: 'won-next',
      seed: 1,
      createdAt: DateTime.utc(2026),
      endedAt: DateTime.utc(2026, 1, 1, 0, 1),
      state: won,
    );
    await tester.runAsync(() => store.save(session));
    await tester.pumpWidget(_app(PlayPage(model: model, session: session), 1));
    for (var i = 0; i < 60 && model.records.isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(model.stackProgressFor('boy').isUnlocked(1, 2), true);
    await tester.tap(find.text('下一关'));
    for (
      var i = 0;
      i < 60 && model.saves[Game.stackMatch]?.state.config.level != 2;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    final active = (await tester.runAsync(store.active))![Game.stackMatch]!;
    expect(active.state.config.level, 2);
    expect(active.state.config.levelVersion, stackMatchLevelVersion);
    expect(find.byType(StackMatchBoard), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
    await tester.runAsync(store.close);
  });
}

void _screen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _app(Widget home, double scale) => MaterialApp(
  theme: islandTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(scale),
      padding: const EdgeInsets.only(top: 24, bottom: 24),
    ),
    child: child!,
  ),
  home: home,
);
void _visible(WidgetTester tester, Finder finder, Size size) {
  expect(finder, findsOneWidget);
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(24));
  expect(rect.bottom, lessThanOrEqualTo(size.height - 24));
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(size.width));
}
