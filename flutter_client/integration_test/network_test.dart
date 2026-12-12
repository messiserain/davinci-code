// 다른 PC에서 접속한 것처럼 네트워크 사정을 나쁘게 만들어 보는 통합 시험.
// 시험 안에 작은 중계기를 두고, 클라이언트는 이 PC의 네트워크 주소로 중계기에 접속한다.
// 중계기는 받은 것을 늦게, 잘게 쪼개서 전하고, 중간에 연결을 끊거나(cut) 아무것도 전하지 않는다(hole).
// 마지막으로 잠깐 서버까지 가는 길이 막혀(outage) 다시 연결이 몇 번 실패한 뒤에 돌아오는지도 본다.
import 'dart:io';
import 'dart:math';

import 'package:davinci_client/app_state.dart';
import 'package:davinci_client/net/net_link.dart';
import 'package:davinci_client/ui/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'helpers.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('늦고 쪼개지고 끊기는 네트워크에서 2인 한 판', (tester) async {
    final relay = Relay(port);
    await tester.runAsync(relay.start);
    final host = await tester.runAsync(lanAddress) ?? '127.0.0.1';
    debugPrint('중계기 $host:${relay.port} → 서버 127.0.0.1:$port (지연 ${relay.delayMs}±${relay.jitterMs}ms, 1~7바이트로 쪼갬)');

    final app = AppState(NetLink.connect);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotRoot,
        child: AppShell(app: app),
      ),
    );
    await tester.enterText(find.byType(TextField).at(0), host);
    await tester.enterText(find.byType(TextField).at(1), '${relay.port}');
    await tester.enterText(find.byType(TextField).at(2), '재윤');
    await tester.tap(find.text('접속'));
    await waitFor(tester, () => app.screen == Screen.lobby, '로비로 이동', seconds: 15);

    await tester.tap(find.text('방 만들기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2인'));
    await tester.tap(find.text('없음'));
    await tester.tap(find.text('만들기'));
    await waitFor(tester, () => app.screen == Screen.room, '방 화면');
    await waitFor(
      tester,
      () => app.room!.members.length == 2 && app.room!.members.any((m) => m.id != app.myId && m.ready),
      '봇 입장·준비',
      seconds: 30,
    );
    await tester.tap(find.text('게임 시작'));
    await waitFor(tester, () => app.game != null, '게임 시작', seconds: 15);
    final myId = app.myId;

    final rnd = Random(5);
    var moves = 0;
    Future<void> play(bool Function() until) async {
      final end = DateTime.now().add(const Duration(minutes: 3));
      while (!until() && app.result == null && DateTime.now().isBefore(end)) {
        await rest(tester, 150);
        if (await playStep(tester, app, rnd)) moves++;
      }
    }

    // 1. 몇 수 둔 뒤 연결이 갑자기 끊김 (랜선이 빠지거나 와이파이가 바뀐 경우)
    await play(() => moves >= 3);
    relay.cut();
    await waitFor(tester, () => app.reconnecting, '끊긴 것을 알아챔', seconds: 5);
    await shot(tester, 'net_1_reconnecting');
    await waitFor(tester, () => !app.reconnecting && app.game != null, '다시 연결', seconds: 20);
    expect(app.myId, myId, reason: '같은 자리로 돌아옴');
    expect(app.game!.seat(myId)!.tiles.every((t) => t.known), isTrue, reason: '내 타일 숫자가 다시 보임');
    expect(app.chat.any((c) => c.text == '다시 연결됐어요.'), isTrue);
    await shot(tester, 'net_2_reconnected');
    debugPrint('끊김 → 다시 연결: ${app.retryCount}번 만에 성공');

    // 2. 연결은 살아 있는 것처럼 보이는데 아무것도 오가지 않음 (공유기가 멈추거나 노트북이 잠든 경우)
    if (app.result == null) {
      await play(() => moves >= 6);
      final heldAt = DateTime.now();
      relay.hole();
      await waitFor(tester, () => app.reconnecting, '응답 없음을 알아챔', seconds: 50);
      final noticed = DateTime.now().difference(heldAt).inSeconds;
      await waitFor(tester, () => !app.reconnecting && app.game != null, '다시 연결', seconds: 20);
      expect(app.myId, myId, reason: '같은 자리로 돌아옴');
      debugPrint('응답 없음 → $noticed초 만에 알아채고 다시 연결');
    }

    // 3. 끊긴 뒤 몇 초 동안 서버까지 가는 길이 막힘: 다시 접속해도 답이 없어서 몇 번 더 해 봐야 함
    if (app.result == null) {
      await play(() => moves >= 9);
    }
    if (app.result == null) {
      relay.outage(const Duration(seconds: 7));
      await waitFor(tester, () => app.reconnecting, '끊긴 것을 알아챔', seconds: 5);
      await waitFor(tester, () => !app.reconnecting && app.game != null, '길이 뚫린 뒤 다시 연결', seconds: 40);
      expect(app.myId, myId, reason: '같은 자리로 돌아옴');
      expect(app.retryCount, greaterThanOrEqualTo(2), reason: '답이 없는 연결을 버리고 다시 접속함');
      debugPrint('길 막힘 → ${app.retryCount}번째에 다시 연결');
    }

    // 4. 나머지를 끝까지
    await play(() => false);
    expect(app.result, isNotNull, reason: '게임이 끝나 결과가 나옴');
    expect(app.result!.length, 2);
    await rest(tester, 400);
    await shot(tester, 'net_3_result');
    debugPrint('중계기를 거쳐 둔 수: $moves, 전한 조각: ${relay.pieces}');
    app.disconnect();
    await tester.runAsync(relay.stop);
  });
}

/// 내 차례면 한 수 두고 서버 답을 기다린다. 둔 수가 있으면 true.
Future<bool> playStep(WidgetTester tester, AppState app, Random rnd) async {
  final g = app.game;
  if (g == null || app.reconnecting || !app.myTurn) return false;
  switch (g.phase) {
    case 'DRAW':
      await tester.tap(find.byKey(ValueKey(g.blackLeft > 0 ? 'pile-B' : 'pile-W')));
    case 'JOKER':
      await tester.tap(find.byKey(const ValueKey('joker-slot-0')));
    case 'CONTINUE':
      await tester.tap(find.byKey(const ValueKey('stop')));
    case 'REVEAL_SELF':
      final mine = g.seat(app.myId)!.tiles;
      await tester.tap(find.byKey(ValueKey('tile-${app.myId}-${mine.indexWhere((t) => !t.revealed)}')));
    case 'GUESS':
      final target = g.seats.firstWhere((s) => s.id != app.myId && s.alive && s.hiddenCount > 0);
      await tester.tap(find.byKey(ValueKey('tile-${target.id}-${target.tiles.indexWhere((t) => !t.revealed)}')));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey('num-${rnd.nextInt(12)}')));
    default:
      return false;
  }
  final before = '${g.phase}${g.turnId}${g.blackLeft}${g.whiteLeft}';
  await waitFor(
    tester,
    () {
      final n = app.game;
      return app.result != null ||
          app.reconnecting ||
          n == null ||
          '${n.phase}${n.turnId}${n.blackLeft}${n.whiteLeft}' != before;
    },
    '서버 응답',
    seconds: 15,
    quiet: true,
  );
  return true;
}

/// 이 PC의 네트워크 주소 (와이파이·랜). 없으면 null
Future<String?> lanAddress() async {
  for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final a in ni.addresses) {
      if (!a.isLoopback && !a.isLinkLocal) return a.address;
    }
  }
  return null;
}

/// 클라이언트와 서버 사이의 중계기. 순서는 지키면서 늦게, 잘게 쪼개서 전한다.
class Relay {
  final int target;
  final int delayMs;
  final int jitterMs;
  final _rnd = Random(7);
  final _pairs = <_Pair>[];
  late ServerSocket _server;
  int pieces = 0;
  DateTime _muteUntil = DateTime(2000);

  Relay(this.target, {this.delayMs = 80, this.jitterMs = 60});

  int get port => _server.port;

  Future<void> start() async {
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    _server.listen((client) async {
      final server = await Socket.connect(InternetAddress.loopbackIPv4, target);
      client.setOption(SocketOption.tcpNoDelay, true);
      server.setOption(SocketOption.tcpNoDelay, true);
      final pair = _Pair(client, server);
      if (DateTime.now().isBefore(_muteUntil)) pair.hole = true; // 길이 막힌 동안은 받기만 하고 전하지 않음
      _pairs.add(pair);
      _pipe(pair, client, server, toServer: true);
      _pipe(pair, server, client, toServer: false);
    });
  }

  void _pipe(_Pair pair, Socket from, Socket to, {required bool toServer}) {
    var chain = Future<void>.value();
    from.listen(
      (data) {
        if (pair.hole) return;
        final wait = delayMs + _rnd.nextInt(jitterMs * 2 + 1) - jitterMs;
        chain = chain
            .then((_) async {
              await Future<void>.delayed(Duration(milliseconds: max(0, wait)));
              var i = 0;
              while (i < data.length) {
                if (pair.hole || pair.dead) return;
                final n = min(1 + _rnd.nextInt(7), data.length - i);
                to.add(data.sublist(i, i + n));
                await to.flush();
                pieces++;
                i += n;
              }
            })
            .catchError((_) {});
      },
      onDone: () => _end(pair, toServer),
      onError: (_) => _end(pair, toServer),
      cancelOnError: true,
    );
  }

  /// 한쪽이 닫혔을 때. 응답 없음(hole) 상태면 서버 쪽은 열어 둔다: 서버가 스스로 알아채야 한다.
  void _end(_Pair pair, bool fromClient) {
    if (pair.hole && fromClient) {
      pair.client.destroy();
      return;
    }
    pair.dead = true;
    pair.client.destroy();
    pair.server.destroy();
  }

  /// 지금 연결을 모두 갑자기 끊는다.
  void cut() {
    for (final p in _pairs) {
      p.dead = true;
      p.client.destroy();
      p.server.destroy();
    }
    _pairs.clear();
  }

  /// 지금 연결은 열어 둔 채 아무것도 전하지 않는다. 새 연결은 그대로 전한다.
  void hole() {
    for (final p in _pairs) {
      p.hole = true;
    }
    _pairs.clear();
  }

  /// 지금 연결을 끊고, [d] 동안 새로 들어온 연결은 아무것도 전하지 않는다.
  void outage(Duration d) {
    _muteUntil = DateTime.now().add(d);
    cut();
  }

  Future<void> stop() async {
    cut();
    await _server.close();
  }
}

class _Pair {
  final Socket client;
  final Socket server;
  bool hole = false;
  bool dead = false;
  _Pair(this.client, this.server);
}
