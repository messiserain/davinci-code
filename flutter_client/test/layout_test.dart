// 2·3·4인 화면이 여러 창 크기에서 넘치지 않고 그려지는지 (넘치면 Flutter가 오류를 내서 시험이 실패한다)
import 'package:davinci_client/app_state.dart';
import 'package:davinci_client/demo/demo_data.dart';
import 'package:davinci_client/protocol/proto.dart';
import 'package:davinci_client/ui/app_shell.dart';
import 'package:davinci_client/ui/table/tile_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sizes = [Size(1280, 800), Size(1100, 700), Size(1600, 950)];
  for (final size in sizes) {
    for (final scene in scenes.keys) {
      testWidgets('$scene (${size.width.toInt()}x${size.height.toInt()})', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        late final AppState app;
        app = AppState((h, p, onLine, onClosed) async => DemoLink(onLine, (t) => app.note(t)));
        app.attach(DemoLink(app.onLine, (t) => app.note(t)));
        for (final line in scenes[scene]!) {
          app.onLine(line);
        }
        final errors = <FlutterErrorDetails>[];
        final old = FlutterError.onError;
        FlutterError.onError = errors.add; // 넘침 오류를 모아서 어느 위젯인지 자세히 보여 준다
        await tester.pumpWidget(AppShell(app: app));
        await tester.pump(const Duration(milliseconds: 300));
        FlutterError.onError = old;
        for (final e in errors) {
          debugPrint(e.toString());
        }
        expect(errors, isEmpty);
        if (scene.contains('게임')) {
          final n = int.parse(scene[0]);
          final tiles = tester.widgetList<TileWidget>(find.byType(TileWidget)).length;
          expect(tiles, greaterThan(n * 3)); // 사람마다 타일 줄이 그려짐
        }
        await tester.pumpWidget(const SizedBox());
        app.dispose(); // 남은 시간 타이머 정리
      });
    }
    testWidgets('2인, 둘 다 타일 12개 (${size.width.toInt()}x${size.height.toInt()})', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late final AppState app;
      app = AppState((h, p, onLine, onClosed) async => DemoLink(onLine, (t) => app.note(t)));
      app.attach(DemoLink(app.onLine, (t) => app.note(t)));
      app.onLine(encode(Cmd.welcome, [1, '재윤', 0]));
      app.onLine(encode(Cmd.room, [1, 1, 2, 30, [['1', '재윤', '0'].join(us), ['2', '제윤', '1'].join(us)].join(rs), '방']));
      app.onLine(encode(Cmd.gameStart, [[['1', '재윤'].join(us), ['2', '제윤'].join(us)].join(rs)]));
      final mine = [for (var n = 0; n < 12; n++) n.isEven ? 'B$n' : 'W$n*'].join('-');
      final theirs = [for (var n = 0; n < 12; n++) n.isEven ? 'W?' : 'B$n*'].join('-');
      app.onLine(encode(Cmd.state, ['GUESS', 1, 0, 0, 20, '', [['1', '1', mine].join(us), ['2', '1', theirs].join(us)].join(rs)]));
      final errors = <FlutterErrorDetails>[];
      final old = FlutterError.onError;
      FlutterError.onError = errors.add;
      await tester.pumpWidget(AppShell(app: app));
      await tester.pump(const Duration(milliseconds: 300));
      FlutterError.onError = old;
      for (final e in errors) {
        debugPrint(e.toString());
      }
      expect(errors, isEmpty);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    });
    testWidgets('접속 화면과 캐릭터 선택 창 (${size.width.toInt()}x${size.height.toInt()})', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      late final AppState app;
      app = AppState((h, p, onLine, onClosed) async => DemoLink(onLine, (t) => app.note(t)));
      final errors = <FlutterErrorDetails>[];
      final old = FlutterError.onError;
      FlutterError.onError = errors.add;
      await tester.pumpWidget(AppShell(app: app));
      await tester.tap(find.byKey(const ValueKey('connect-character')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('동물'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('pick-21')));
      await tester.tap(find.byKey(const ValueKey('pick-ok')));
      await tester.pumpAndSettle();
      FlutterError.onError = old;
      for (final e in errors) {
        debugPrint(e.toString());
      }
      expect(errors, isEmpty);
      expect(app.myAvatar, 21); // 접속 전에는 내 선택만 바뀐다
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    });
  }
}
