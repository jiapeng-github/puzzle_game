import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:puzzle_game/v2/app.dart';
import 'package:puzzle_game/v2/play.dart';
import 'package:puzzle_game/v2/stack_match.dart';
import 'package:puzzle_game/v2/storage.dart';
import 'package:puzzle_rules/puzzle_rules.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  for (var tier = 0; tier < 3; tier++) {
    testWidgets('lobby advances through tier $tier stages', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final opened = (await tester.runAsync(
        () => GameStore.open(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        ),
      ))!;
      final store = _FailOnceStore(opened.db);
      Future<void> waitFor(bool Function() ready) async {
        for (var i = 0; i < 100; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
          if (ready()) {
            await tester.pump(const Duration(milliseconds: 500));
            return;
          }
        }
        expect(ready(), true);
      }

      await tester.pumpWidget(PuzzleApp(store: store, audioEnabled: false));
      await waitFor(() => find.text('趣玩小岛').evaluate().isNotEmpty);
      await tester.scrollUntilVisible(
        find.text('开始叠叠消'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('开始叠叠消'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byKey(ValueKey('stack-tier-$tier')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('stack-start')));
      await waitFor(() => find.byType(StackMatchBoard).evaluate().isNotEmpty);
      for (var level = 1; level <= 4; level++) {
        final board = tester.widget<StackMatchBoard>(
          find.byType(StackMatchBoard),
        );
        final c = board.c;
        expect(c.state.config.level, level);
        final solution = stackMatchLevel(c.state.config).solution;
        await tester.runAsync(() async {
          for (final id in solution.take(solution.length - 1)) {
            await c.command('pick', {'id': id});
          }
        });
        await tester.pump();
        await tester.tap(
          find.byKey(ValueKey('stack-board-tile-${solution.last}')),
        );
        await waitFor(() => find.text('下一关').evaluate().isNotEmpty);
        expect(c.error, isNull);
        expect(c.saved, true);
        expect(c.state.outcome, 'won');
        expect(find.text('下一关'), findsOneWidget);
        if (tier == 1 && level == 2) {
          store.failProgress = true;
          await tester.tap(find.text('下一关'));
          await waitFor(
            () => find.textContaining('读取关卡进度失败').evaluate().isNotEmpty,
          );
          expect(c.saved, true);
          expect(find.text('下一关').hitTestable(), findsOneWidget);
        }
        await tester.tap(find.text('下一关'));
        await waitFor(() => find.byType(StackMatchBoard).evaluate().isNotEmpty);
        expect(
          tester
              .widget<PlayPage>(find.byType(PlayPage))
              .session
              .state
              .config
              .level,
          level + 1,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(store.close);
    });
  }
}

class _FailOnceStore extends GameStore {
  _FailOnceStore(super.db);
  bool failProgress = false;

  @override
  Future<StackMatchProgress> stackProgress(String role) async {
    if (failProgress) {
      failProgress = false;
      throw StateError('test progress read failure');
    }
    return super.stackProgress(role);
  }
}
