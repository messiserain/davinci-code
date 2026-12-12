// 실제 서버에 붙어서 끝까지 한 판 해 보는 통합 시험.
import 'dart:math';

import 'package:davinci_client/app_state.dart';
import 'package:davinci_client/net/net_link.dart';
import 'package:davinci_client/sound.dart';
import 'package:davinci_client/ui/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

const players = int.fromEnvironment('PLAYERS', defaultValue: 3);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('$players인 한 판을 화면으로 끝까지', (tester) async {
    final sound = WindowsSound();
    await tester.runAsync(sound.load);
    expect(sound.ready, isTrue, reason: '실행 파일의 소리 채널에 효과음을 넘겨 둠');
    final app = AppState(NetLink.connect, sound: sound);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotRoot,
        child: AppShell(app: app),
      ),
    );

    // 접속 전에 캐릭터 고르기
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

    // 방 만들기
    await tester.tap(find.text('방 만들기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('$players인'));
    await tester.tap(find.text('없음'));
    await tester.tap(find.text('넣기')); // 조커 넣기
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
    var sawJoker = false;
    final end = DateTime.now().add(const Duration(minutes: 4));
    while (app.result == null && DateTime.now().isBefore(end)) {
      await rest(tester, 150);
      final g = app.game;
      if (g == null || !app.myTurn) continue;
      switch (g.phase) {
        case 'DRAW':
          await tester.tap(find.byKey(ValueKey(g.blackLeft > 0 ? 'pile-B' : 'pile-W')));
        case 'JOKER':
          sawJoker = true;
          await shot(tester, '${players}p_4b_place_joker');
          await tester.tap(find.byKey(const ValueKey('joker-slot-0')));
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
    debugPrint('조커를 뽑아서 놓아 봄: $sawJoker');

    // 봇들이 남아 있는 그 방을 관전해 보고 나오기
    await waitFor(tester, () => app.rooms.isNotEmpty, '방 목록');
    await tester.tap(find.textContaining('재윤님의 방'));
    await rest(tester, 500); // 두 번 누르기를 기다렸다가 한 번 누르기로 고른다
    await tester.tap(find.byKey(const ValueKey('watch')));
    await waitFor(tester, () => app.watching, '관전 시작');
    expect(app.room!.member(app.myId), isNull, reason: '관전자는 참가자가 아님');
    await shot(tester, '${players}p_6_watching');

    // 봇들은 준비만 하고 시작하지 않으니 자리가 하나 빈 채로 기다린다 → 관전하다가 참가
    expect(app.canJoin, isTrue, reason: '대기 중이고 자리가 남음');
    await tester.tap(find.byKey(const ValueKey('join')));
    await waitFor(tester, () => !app.watching && app.room?.member(app.myId) != null, '관전 → 참가');
    await shot(tester, '${players}p_6b_joined');
    await tester.tap(find.text('방 나가기'));
    await waitFor(tester, () => app.screen == Screen.lobby, '방 나가기 → 로비');

    // 랭킹: 방금 끝난 판이 서버 전적 파일에 들어갔는지
    await tester.tap(find.byKey(const ValueKey('ranking')));
    await waitFor(tester, () => app.ranking != null, '랭킹 받기');
    final mine = app.ranking!.where((r) => r.name == app.myName).firstOrNull;
    expect(mine, isNotNull, reason: '내 전적이 랭킹에 있음');
    expect(mine!.wins + mine.losses, greaterThanOrEqualTo(1));
    debugPrint('랭킹 ${app.ranking!.length}명, 내 전적 ${mine.wins}승 ${mine.losses}패');
    await shot(tester, '${players}p_7_ranking');
    await tester.tap(find.byKey(const ValueKey('ranking-close')));
    await tester.pump();
    expect(app.rankingOpen, isFalse);
    app.disconnect();
  });
}
