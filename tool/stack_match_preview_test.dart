// Manual visual review: flutter test tool/stack_match_preview_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/design.dart';
import 'package:puzzle_game/v2/play.dart';
import 'package:puzzle_game/v2/stack_match.dart';
import 'package:puzzle_game/v2/stack_match_art.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('capture implemented stack-match screens with bundled fonts', (
    tester,
  ) async {
    sqfliteFfiInit();
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      for (final font in {
        'Noto Sans SC': 'assets/fonts/NotoSansSC[wght].ttf',
        'Rubik': 'assets/fonts/Rubik[wght].ttf',
        'Plus Jakarta Sans': 'assets/fonts/PlusJakartaSans[wght].ttf',
        'sans-serif': 'assets/fonts/NotoSansSC[wght].ttf',
        'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
      }.entries) {
        await (FontLoader(
          font.key,
        )..addFont(rootBundle.load(font.value))).load();
      }
      await Directory('docs/stack-match/flutter').create(recursive: true);
    });

    Future<void> capture(
      String name, {
      RuleState? state,
      Widget? page,
      int? animatePick,
      Size size = const Size(1280, 800),
      double scale = 1,
    }) async {
      tester.view.physicalSize = size;
      final store = (await tester.runAsync(
        () => GameStore.open(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        ),
      ))!;
      final model = IslandModel(store: store, audioEnabled: false);
      await tester.runAsync(model.load);
      final session = state == null
          ? null
          : Session(
              id: name,
              seed: 1,
              createdAt: DateTime.utc(2026, 10, 25),
              endedAt: state.terminal ? DateTime.utc(2026, 10, 25, 0, 3) : null,
              durationMs: state.started ? 180000 : 0,
              state: state,
            );
      if (session != null) await tester.runAsync(() => store.save(session));
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: islandTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(scale),
                padding: const EdgeInsets.only(top: 24, bottom: 24),
              ),
              child: child!,
            ),
            home:
                page ??
                (session == null
                    ? const StackMatchSetupPage(role: 'boy')
                    : PlayPage(model: model, session: session)),
          ),
        ),
      );
      await tester.runAsync(() async {
        for (final asset in ['family', 'animals']) {
          await precacheImage(
            AssetImage('assets/images/stitch/$asset.png'),
            key.currentContext!,
          );
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'docs/stack-match/flutter/$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      if (animatePick != null) {
        final c = tester
            .widget<StackMatchBoard>(find.byType(StackMatchBoard))
            .c;
        await tester.tap(find.byKey(ValueKey('stack-board-tile-$animatePick')));
        await tester.pump();
        await tester.runAsync(() async {
          for (var i = 0; i < 100 && c.busy; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        expect(c.error, isNull);
        await tester.pump();
        var elapsed = 0;
        for (final ms in [35, 170, 315, 460, 540, 625, 740]) {
          await tester.pump(Duration(milliseconds: ms - elapsed));
          elapsed = ms;
          expect(tester.takeException(), isNull);
          await tester.runAsync(() async {
            final boundary =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await boundary.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File(
              'docs/stack-match/flutter/$name-$ms.png',
            ).writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }
      }
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      await tester.runAsync(store.close);
    }

    final config = GameConfig(game: Game.stackMatch, difficulty: 1);
    final initial = Rules.create(config, 1);
    var rescue = Rules.create(
      GameConfig(game: Game.stackMatch, difficulty: 2),
      1,
    );
    for (var i = 0; i < 7; i++) {
      final tiles = {
        for (final tile in rescue.data['tiles'] as List)
          tile['id']: tile['kind'],
      };
      final counts = <int, int>{};
      for (final id in rescue.data['tray'] as List) {
        final kind = tiles[id] as int;
        counts[kind] = (counts[kind] ?? 0) + 1;
      }
      final id = stackMatchAvailable(
        rescue,
      ).firstWhere((id) => (counts[tiles[id]] ?? 0) < 2);
      rescue = Rules.apply(rescue, 'pick', {
        'id': id,
      }, revision: rescue.revision).state;
    }
    expect(rescue.data['awaitingRescue'], isTrue);
    final stashed = Rules.apply(
      rescue,
      'stash',
      {},
      revision: rescue.revision,
    ).state;
    final shuffled = Rules.apply(
      stashed,
      'shuffle',
      {},
      revision: stashed.revision,
    );
    expect(shuffled.accepted, isTrue);
    expect(shuffled.state.data['reserve'], hasLength(3));
    expect(shuffled.state.data['tray'], hasLength(4));
    var won = initial;
    for (final id in stackMatchLevel(config).solution) {
      won = Rules.apply(won, 'pick', {'id': id}, revision: won.revision).state;
    }
    expect(won.outcome, 'won');
    final tutorial = GameConfig(game: Game.stackMatch, mode: 'tutorial');
    final tutorialSolution = stackMatchLevel(tutorial).solution;
    var beforeTriple = Rules.create(tutorial, 1);
    for (final id in tutorialSolution.take(4)) {
      beforeTriple = Rules.apply(beforeTriple, 'pick', {
        'id': id,
      }, revision: beforeTriple.revision).state;
    }
    await capture(
      'motion',
      state: beforeTriple,
      animatePick: tutorialSolution[4],
    );
    await capture('setup');
    await capture(
      'setup-progress',
      page: StackMatchSetupPage(
        role: 'boy',
        progress: StackMatchProgress({
          1: {1, 2},
        }),
      ),
    );
    await capture('play', state: initial);
    await capture('play-shuffled', state: shuffled.state);
    await capture('rescue', state: rescue);
    await capture('result', state: won);
    await capture(
      'setup-small-large-text',
      size: const Size(960, 432),
      scale: 1.4,
    );
    await capture(
      'setup-progress-small-large-text',
      page: StackMatchSetupPage(
        role: 'boy',
        progress: StackMatchProgress({
          1: {1, 2},
        }),
      ),
      size: const Size(960, 432),
      scale: 1.4,
    );
    await capture(
      'play-stage5-small-large-text',
      state: Rules.create(
        GameConfig(game: Game.stackMatch, difficulty: 2, level: 5),
        1,
      ),
      size: const Size(960, 432),
      scale: 1.4,
    );
    await capture(
      'play-small-large-text',
      state: Rules.create(GameConfig(game: Game.stackMatch, difficulty: 2), 1),
      size: const Size(960, 432),
      scale: 1.4,
    );
    await capture(
      'play-shuffled-small-large-text',
      state: shuffled.state,
      size: const Size(960, 432),
      scale: 1.4,
    );
    await capture(
      'rescue-small-large-text',
      state: rescue,
      size: const Size(960, 432),
      scale: 1.4,
    );
    await capture(
      'card-patterns',
      size: const Size(960, 720),
      page: Scaffold(
        backgroundColor: const Color(0xfffffcf5),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: GridView.count(
            crossAxisCount: 3,
            childAspectRatio: 1.5,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            children: [
              for (var kind = 0; kind < 9; kind++)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: const Color(0xff24324b),
                      width: 2,
                    ),
                  ),
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Expanded(child: StackMatchAnimalArt(kind: kind)),
                      Text(
                        const [
                          '狐狸',
                          '熊猫',
                          '兔子',
                          '猫咪',
                          '小鸭',
                          '青蛙',
                          '猫头鹰',
                          '小狗',
                          '小熊',
                        ][kind],
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await capture(
      'result-small-large-text',
      state: won,
      size: const Size(960, 432),
      scale: 1.4,
    );
  });
}
