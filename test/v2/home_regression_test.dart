import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/app.dart';
import 'package:puzzle_game/v2/controller.dart';
import 'package:puzzle_game/v2/design.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Noto Sans SC',
    )..addFont(rootBundle.load('assets/fonts/NotoSansSC[wght].ttf'))).load();
  });

  for (final scale in [1.0, 1.4]) {
    testWidgets('tablet resume labels stay on one line at font scale $scale', (
      tester,
    ) async {
      _screen(tester);
      final semantics = tester.ensureSemantics();
      final model = IslandModel(audioEnabled: false);
      for (final game in [Game.game2048, Game.stackMatch]) {
        model.saves[game] = Session(
          id: 'home-${game.name}',
          seed: 42,
          createdAt: DateTime.utc(2026),
          state: Rules.create(GameConfig(game: game, players: ['boy']), 42),
        );
      }
      await tester.pumpWidget(_app(HomePage(model: model), scale: scale));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final game in [Game.game2048, Game.stackMatch]) {
        final button = find.byKey(ValueKey('home-${game.name}-resume'));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        expect(button.hitTestable(), findsOneWidget);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        final label = find.descendant(of: button, matching: find.byType(Text));
        final text = tester.widget<Text>(label).data!;
        final paragraph = tester.renderObject<RenderParagraph>(label);
        expect(
          paragraph.getBoxesForSelection(
            TextSelection(baseOffset: 0, extentOffset: text.length),
          ),
          hasLength(1),
          reason: '$text should not strand its last character on another line',
        );
        expect(
          find.bySemanticsLabel('继续${gameNames[game.index]}'),
          findsOneWidget,
        );
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      semantics.dispose();
    });
  }

  testWidgets('system back cancels role selection without committing draft', (
    tester,
  ) async {
    _screen(tester);
    final model = IslandModel(audioEnabled: false);
    await tester.pumpWidget(_app(HomePage(model: model)));
    await tester.tap(find.text('切换角色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('女孩'));
    await tester.pumpAndSettle();
    expect(find.text('就选我啦（女孩）'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('今天谁来玩？'), findsNothing);
    expect(find.text('趣玩小岛'), findsOneWidget);
    expect(model.role, 'boy');
    expect(model.preferences['role'], isNull);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    model.dispose();
  });
}

Widget _app(Widget child, {double scale = 1}) => MaterialApp(
  theme: islandTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: child,
);

void _screen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
