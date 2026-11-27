// 실제 서버에 붙어서 끝까지 한 판 해 보는 통합 시험 (화면을 진짜로 누른다).
//
// 준비: 서버와 봇을 먼저 띄운다.
//   java -cp bin davinci.server.GameServer 30123
//   java -cp bin davinci.Bots 30123 2          (PLAYERS-1명)
// 실행:
//   flutter test integration_test/game_test.dart -d windows --dart-define=PORT=30123 --dart-define=PLAYERS=3
//   (--dart-define=SHOTS=폴더 를 주면 중간중간 화면을 PNG로 저장한다)
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:davinci_client/app_state.dart';
import 'package:davinci_client/net/net_link.dart';
import 'package:davinci_client/ui/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const port = int.fromEnvironment('PORT', defaultValue: 30123);
const players = int.fromEnvironment('PLAYERS', defaultValue: 3);
const shotDir = String.fromEnvironment('SHOTS');

final _root = GlobalKey();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('$players인 한 판을 화면으로 끝까지', (tester) async {
    final app = AppState(NetLink.connect);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _root,
        child: AppShell(app: app),
      ),
    );

    // 접속 전에 캐릭터 고르기 (HELLO에 같이 간다)
    const first = 2 + players; // 인원마다 다른 캐릭터
    await tester.tap(find.byKey(const ValueKey('connect-character')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-$first')));
    await tester.pump();
    await shot(tester, '${players}p_0_pick_character');
    await tester.tap(find.byKey(const ValueKey('pick-ok')));
    await tester.pumpAndSettle();
    expect(app.myAvatar, first);

    // 접속
    await tester.enterText(find.byType(TextField).at(1), '$port');
    await tester.enterText(find.byType(TextField).at(2), '재윤');
    await tester.tap(find.text('접속'));
    await waitFor(tester, () => app.screen == Screen.lobby, '로비로 이동');
    await waitFor(tester, () => app.users.any((u) => u.id == app.myId && u.avatar == first), '서버가 내 캐릭터를 받음');

    // 방 만들기 (인원 고르기, 제한시간 없음)
    await tester.tap(find.text('방 만들기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('$players인'));
    await tester.tap(find.text('없음'));
    await tester.pump();
    await tester.tap(find.text('만들기'));
    await waitFor(tester, () => app.screen == Screen.room, '방 화면');
    await shot(tester, '${players}p_1_waiting_alone');

    // 봇이 들어와서 준비하면 시작
    await waitFor(
      tester,
      () =>
          app.room!.members.length == players && app.room!.members.where((m) => m.id != app.myId).every((m) => m.ready),
      '봇 $players-1명 입장·준비',
      seconds: 30,
    );
    await shot(tester, '${players}p_2_waiting_ready');
    await tester.tap(find.text('게임 시작'));
    await waitFor(tester, () => app.game != null, '게임 시작');
    expect(app.game!.seats.length, players);
    expect(app.game!.seat(app.myId)!.tiles.length, players >= 4 ? 3 : 4, reason: '인원별 시작 타일 수');
    await shot(tester, '${players}p_3_start');

    // 게임 중에 내 프로필 카드를 눌러 캐릭터 바꾸기 → 서버가 모두에게 USERS
    const second = 14;
    await tester.tap(find.byKey(ValueKey('seat-${app.myId}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pick-$second')));
    await tester.tap(find.byKey(const ValueKey('pick-ok')));
    await tester.pumpAndSettle();
    await waitFor(tester, () => app.users.any((u) => u.id == app.myId && u.avatar == second), '캐릭터 바꾸기 → USERS');

    final rnd = Random(3);
    var pickedShot = false;
    final end = DateTime.now().add(const Duration(minutes: 4));
    while (app.result == null && DateTime.now().isBefore(end)) {
      await rest(tester, 150);
      final g = app.game;
      if (g == null || !app.myTurn) continue;
      switch (g.phase) {
        case 'DRAW':
          await tester.tap(find.byKey(ValueKey(g.blackLeft > 0 ? 'pile-B' : 'pile-W')));
        case 'CONTINUE':
          await tester.tap(find.byKey(const ValueKey('stop')));
        case 'REVEAL_SELF':
          final mine = g.seat(app.myId)!.tiles;
          await tester.tap(find.byKey(ValueKey('tile-${app.myId}-${mine.indexWhere((t) => !t.revealed)}')));
        case 'GUESS':
          final target = g.seats.firstWhere((s) => s.id != app.myId && s.alive && s.hiddenCount > 0);
          final index = target.tiles.indexWhere((t) => !t.revealed);
          await tester.tap(find.byKey(ValueKey('tile-${target.id}-$index')));
          await tester.pump();
          if (!pickedShot) {
            await shot(tester, '${players}p_4_pick_tile');
            pickedShot = true;
          }
          await tester.tap(find.byKey(ValueKey('num-${rnd.nextInt(12)}')));
      }
      // 보낸 뒤 서버 답이 와서 단계가 바뀔 때까지 기다린다
      final before = '${g.phase}${g.turnId}${g.blackLeft}${g.whiteLeft}';
      await waitFor(
        tester,
        () {
          final n = app.game;
          return app.result != null ||
              n == null ||
              '${n.phase}${n.turnId}${n.blackLeft}${n.whiteLeft}' != before ||
              app.log.length > 200;
        },
        '서버 응답',
        seconds: 15,
        quiet: true,
      );
    }
    expect(app.result, isNotNull, reason: '게임이 끝나 결과가 나옴');
    expect(app.result!.length, players);
    await rest(tester, 400);
    await shot(tester, '${players}p_5_result');

    await tester.tap(find.text('확인 (대기실로)'));
    await rest(tester, 300);
    expect(app.game, isNull);
    await tester.tap(find.text('방 나가기'));
    await waitFor(tester, () => app.screen == Screen.lobby, '방 나가기 → 로비');
    app.disconnect();
  });
}

/// 진짜 시간이 흐르게 기다리면서 화면을 다시 그린다 (네트워크 메시지가 들어올 시간)
Future<void> rest(WidgetTester tester, int ms) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  await tester.pump();
}

Future<void> waitFor(
  WidgetTester tester,
  bool Function() ok,
  String what, {
  int seconds = 10,
  bool quiet = false,
}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) {
      if (quiet) return;
      fail('시간 안에 안 됨: $what');
    }
    await rest(tester, 100);
  }
  await tester.pump();
}

Future<void> shot(WidgetTester tester, String name) async {
  if (shotDir.isEmpty) return;
  await tester.pump();
  await tester.runAsync(() async {
    final boundary = _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.25);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$shotDir/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}
