import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/design.dart';
import 'package:puzzle_game/v2/records.dart';
import 'package:puzzle_rules/puzzle_rules.dart';

Future<IslandModel> showRanking(
  WidgetTester tester, {
  required Size size,
  required Game game,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final model = IslandModel(audioEnabled: false);
  final config = GameConfig(game: game);
  model.records = [
    for (var i = 0; i < roles.length; i++)
      {
        'player': roles[i],
        'config': config.toJson(),
        'metrics': {'moves': 72 + i, 'errors': i},
        'durationMs': 42000 + i * 1000,
        'eligible': true,
        'rules': rulesVersion,
        'assisted': false,
        'outcome': 'won',
      },
  ];
  model.total = model.weekly = [
    for (var i = 0; i < roles.length; i++)
      {'player': roles[i], 'points': 0, 'rank': 1},
  ];
  await tester.pumpWidget(
    MaterialApp(
      theme: islandTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          padding: const EdgeInsets.symmetric(vertical: 24),
        ),
        child: child!,
      ),
      home: RecordsPage(model: model, initialConfig: config),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(model.dispose);
  return model;
}

void main() {
  for (final game in [Game.sudoku, Game.stackMatch]) {
    testWidgets('${game.name} ranking shows all six rows at 1280x740', (
      tester,
    ) async {
      await showRanking(tester, size: const Size(1280, 740), game: game);
      expect(tester.takeException(), isNull);
      final list = find.byType(ListView).first;
      final viewport = tester.getRect(list);
      for (final role in roles) {
        final row = find.byKey(ValueKey('ranking-row-$role'));
        final bounds = tester.getRect(row);
        expect(bounds.top, greaterThanOrEqualTo(viewport.top));
        expect(bounds.bottom, lessThanOrEqualTo(viewport.bottom), reason: role);
      }
      expect(
        tester.widget<ListView>(list).controller!.position.maxScrollExtent,
        0,
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('short landscape with large text can scroll to the sixth row', (
    tester,
  ) async {
    await showRanking(
      tester,
      size: const Size(960, 432),
      game: Game.stackMatch,
      textScale: 1.4,
    );
    expect(tester.takeException(), isNull);
    final list = find.byType(ListView).first;
    final controller = tester.widget<ListView>(list).controller!;
    expect(controller.position.maxScrollExtent, greaterThan(0));
    await tester.drag(list, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final last = find.text(nameOf(roles.last));
    expect(last.hitTestable(), findsOneWidget);
    final viewport = tester.getRect(list);
    final bounds = tester.getRect(
      find.byKey(ValueKey('ranking-row-${roles.last}')),
    );
    expect(bounds.top, greaterThanOrEqualTo(viewport.top));
    expect(bounds.bottom, lessThanOrEqualTo(viewport.bottom));
    await tester.tap(find.byKey(const ValueKey('ranking-game-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('记忆翻牌').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<Game>>(
            find.byKey(const ValueKey('ranking-game-picker')),
          )
          .value,
      Game.memory,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
