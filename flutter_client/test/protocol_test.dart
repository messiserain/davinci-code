import 'dart:typed_data';

import 'package:davinci_client/app_state.dart';
import 'package:davinci_client/net/java_utf.dart';
import 'package:davinci_client/protocol/models.dart';
import 'package:davinci_client/protocol/proto.dart';
import 'package:davinci_client/sound.dart';
import 'package:davinci_client/ui/characters.dart';
import 'package:davinci_client/ui/table/deduction.dart';
import 'package:davinci_client/ui/table/table_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// 목록 값 만들기: 항목 안은 US, 항목끼리는 RS
String rec(List<Object> v) => v.join(us);
String lst(List<String> r) => r.join(rs);

class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}

class FakeSound implements SoundOut {
  final played = <String>[];
  @override
  void play(String name) => played.add(name);
}

class FakeLink implements Link {
  final sent = <String>[];
  bool closed = false;
  @override
  void send(String line) => sent.add(line);
  @override
  void close() => closed = true;
}

void main() {
  group('writeUTF / readUTF 형식 (자바와 같은 바이트)', () {
    test('한글은 3바이트, 앞에 길이 2바이트', () {
      expect(writeUtf('가'), [0x00, 0x03, 0xEA, 0xB0, 0x80]);
    });
    test('이모지는 UTF-16 두 조각을 각각 3바이트로 (자바 modified UTF-8)', () {
      expect(writeUtf('😀'), [0x00, 0x06, 0xED, 0xA0, 0xBD, 0xED, 0xB8, 0x80]);
    });
    test('글자 코드 0은 C0 80', () {
      expect(writeUtf('\u0000'), [0x00, 0x02, 0xC0, 0x80]);
    });
    test('되돌리면 원래 글자', () {
      const s = 'CHAT\t1\t재윤\t안녕하세요 😀 ABC';
      final b = writeUtf(s);
      expect(decodeUtf(b.sublist(2)), s);
    });
    test('조각나서 오거나 두 메시지가 붙어 와도 하나씩 꺼냄', () {
      final r = UtfReader();
      final all = [...writeUtf('HELLO\t재윤'), ...writeUtf('CHAT\t안녕')];
      // 첫 메시지는 길이 2바이트 + 몸통 12바이트 = 14바이트
      expect(r.add(all.sublist(0, 3)), isEmpty);
      expect(r.add(all.sublist(3, 19)), ['HELLO\t재윤']);
      expect(r.add(all.sublist(19)), ['CHAT\t안녕']);
    });
  });

  group('메시지 읽기', () {
    test('끝의 빈 값도 남김', () {
      final m = Msg.parse('ENTER\t1\t');
      expect(m.cmd, 'ENTER');
      expect(m.fields, ['1', '']);
      expect(m.i(0), 1);
      expect(m.i(5, -1), -1);
    });
    test('STATE를 게임 상태로', () {
      final line = encode(Cmd.state, [
        'GUESS',
        3,
        7,
        8,
        25,
        'W8',
        lst([
          rec([3, 1, 'B0-W3*-B7']),
          rec([5, 1, 'W?-B?-B5*']),
        ]),
      ]);
      final g = GameView.parse(Msg.parse(line));
      expect(g.phase, 'GUESS');
      expect(g.blackLeft + g.whiteLeft, 15);
      expect(g.drawn!.number, 8);
      expect(g.seat(3)!.tiles[1].revealed, true);
      expect(g.seat(5)!.tiles[0].number, null);
      expect(g.seat(5)!.hiddenCount, 2);
    });
    test('제어 문자는 공백으로 (구분자와 안 섞이게)', () {
      expect(clean('안녕\t하세요\n', 20), '안녕 하세요');
    });
  });

  group('추리 노트 (올 수 있는 숫자)', () {
    // 나(1)는 B1 W3 B6 W8* B10, 뽑은 타일 W4. 상대(2)는 W0* B? W? B5* W? B?
    GameView game({String drawn = 'W4', String mine = 'B1-W3-B6-W8*-B10', String other = 'W0*-B?-W?-B5*-W?-B?'}) =>
        GameView.parse(Msg.parse(encode(Cmd.state, ['GUESS', 1, 5, 5, 0, drawn, lst([rec([1, 1, mine]), rec([2, 1, other])])])));

    test('양옆의 공개된 숫자 사이에서, 이미 본 숫자는 빼고', () {
      // W0과 B5 사이의 검정, 그 사이에 숨은 타일이 하나 더 있으니 B4까지. B1은 내 타일
      expect(candidatesFor(game(), 2, 1)!.numbers, [2, 3, 4]);
      // W0과 B5 사이의 흰색, 왼쪽에 숨은 타일이 하나 있으니 W1부터. W3·W4는 내 것, W0은 공개
      expect(candidatesFor(game(), 2, 2)!.numbers, [1, 2]);
    });
    test('오른쪽에 아는 타일이 없으면 줄 끝까지 남은 칸으로 판단', () {
      // B5 뒤의 흰색, 오른쪽에 숨은 타일 하나가 더 크므로 W11은 안 됨. W8은 내 타일
      expect(candidatesFor(game(), 2, 4)!.numbers, [5, 6, 7, 9, 10]);
      expect(candidatesFor(game(), 2, 5)!.numbers, [7, 8, 9, 11]); // B6·B10은 내 타일
    });
    test('조커 게임이면 사이에 조커가 있을 수 있어 범위가 넓고, 조커도 후보', () {
      final c = candidatesFor(game(), 2, 2, jokers: true)!;
      expect(c.numbers, [1, 2]);
      expect([c.joker, c.summary], [true, '1, 2 또는 조커']);
      final seenJoker = candidatesFor(game(mine: 'B1-WJ-W3-B6-B10', other: 'W0*-B?-W?-B5*'), 2, 2, jokers: true)!;
      expect(seenJoker.joker, false); // 흰 조커는 내 손에 있다
      expect(candidatesFor(game(), 2, 2)!.joker, false); // 조커 없는 방
    });
    test('숫자를 아는 타일과 없는 자리는 null', () {
      expect(candidatesFor(game(), 2, 0), isNull); // 공개된 W0
      expect(candidatesFor(game(), 1, 0), isNull); // 내 타일
      expect(candidatesFor(game(), 2, 9), isNull);
      expect(candidatesFor(game(), 7, 0), isNull);
    });
  });

  group('자리 배치 (나는 항상 아래, 나머지는 차례 순서로 반시계)', () {
    final ps = [for (var i = 1; i <= 4; i++) Member(i, 'p$i', false)];
    test('2인: 아래·위', () {
      expect(sidesFor(2), [Side.bottom, Side.top]);
    });
    test('3인: 아래·오른쪽·위', () {
      expect(sidesFor(3), [Side.bottom, Side.right, Side.top]);
    });
    test('4인: 내가 3번이면 4번이 오른쪽, 1번이 위, 2번이 왼쪽', () {
      final seats = buildSeats(ps, 3, 4);
      expect(seats.map((s) => s.member!.id), [3, 4, 1, 2]);
      expect(seats.map((s) => s.side), [Side.bottom, Side.right, Side.top, Side.left]);
    });
    test('대기실은 최대 인원만큼 자리를 만들고 빈자리를 남김', () {
      final seats = buildSeats(ps.sublist(0, 2), 1, 4);
      expect(seats.where((s) => s.member == null).length, 2);
    });
  });

  group('AppState', () {
    test('받은 메시지에 따라 화면과 상태가 바뀜', () async {
      final link = FakeLink();
      final app = AppState((h, p, onLine, onClosed) async => link);
      await app.connect('127.0.0.1', 30000, '재윤');
      expect(link.sent.single, 'HELLO\t재윤\t0'); // 닉네임, 캐릭터
      app.onLine('WELCOME\t1\t재윤\t0');
      expect(app.screen, Screen.lobby);
      app.onLine(
        encode(Cmd.room, [
          1,
          1,
          2,
          30,
          lst([
            rec([1, '재윤', 0]),
            rec([2, '제윤', 1]),
          ]),
          '방',
        ]),
      );
      expect(app.screen, Screen.room);
      app.onLine(
        encode(Cmd.gameStart, [
          lst([
            rec([1, '재윤']),
            rec([2, '제윤']),
          ]),
        ]),
      );
      app.onLine(
        encode(Cmd.state, [
          'GUESS',
          1,
          7,
          8,
          0,
          'W8',
          lst([
            rec([1, 1, 'B0-W3']),
            rec([2, 1, 'W?-B?']),
          ]),
        ]),
      );
      expect(app.myTurn, true);
      app.selectTarget(2, 1);
      app.guess(5);
      expect(link.sent.last, 'GUESS\t2\t1\t5');
      app.onLine(encode(Cmd.guessed, [1, 2, 1, 5, 'NO']));
      expect(app.targetId, null);
      expect(app.log.last, contains('틀림'));
      expect(app.colorIndexOf(1), -1); // 내 말은 초록
      expect(app.colorIndexOf(2), 0); // 첫 상대는 주황
    });
    test('캐릭터: 접속 전에 고르면 HELLO에, 접속 뒤에 바꾸면 AVATAR로', () async {
      final link = FakeLink();
      final app = AppState((h, p, onLine, onClosed) async => link);
      app.changeAvatar(5); // 접속 전: 보내지 않고 고르기만
      expect(link.sent, isEmpty);
      await app.connect('127.0.0.1', 30000, '재윤');
      expect(link.sent.last, 'HELLO\t재윤\t5');
      app.onLine('WELCOME\t1\t재윤\t5');
      app.changeAvatar(12);
      expect(link.sent.last, 'AVATAR\t12');
      app.changeAvatar(avatarCount); // 없는 번호는 무시
      expect(link.sent.last, 'AVATAR\t12');
      app.onLine(encode(Cmd.users, [lst([rec([1, '재윤', 0, 12]), rec([2, '제윤', 3, 20])])]));
      expect(app.users.last.avatar, 20);
      expect(app.avatarOf(2), 20);
      app.onLine(encode(Cmd.users, [lst([rec([1, '재윤', 0, 12])])])); // 제윤이 나가도
      expect(app.avatarOf(2), 20); // 결과 창에 쓸 수 있게 기억
    });
    test('캐릭터 목록 개수 = 프로토콜의 캐릭터 수', () {
      expect(characters.length, avatarCount);
      for (var i = 0; i < characters.length; i++) {
        expect(characters[i].id, i);
      }
    });
    test('조커와 관전: 표기 읽기와 보내는 메시지', () async {
      final bj = TileView.parse('BJ'), wj = TileView.parse('WJ*'), hidden = TileView.parse('B?');
      expect([bj.joker, bj.revealed, bj.known], [true, false, true]);
      expect([wj.joker, wj.revealed, wj.black], [true, true, false]);
      expect([hidden.joker, hidden.known], [false, false]);
      final room = RoomInfo.parse(
        Msg.parse(encode(Cmd.room, [1, 2, 4, 30, lst([rec([2, '제윤', 0])]), '방', 1, lst([rec([1, '재윤'])])])),
      );
      expect(room.jokers, true);
      expect(room.isWatcher(1), true);
      expect(room.member(1), isNull); // 관전자는 참가자가 아니다

      final link = FakeLink();
      final app = AppState((h, p, onLine, onClosed) async => link);
      await app.connect('127.0.0.1', 30000, '재윤');
      app.onLine(encode(Cmd.welcome, [1, '재윤', 0]));
      app.createRoom(3, 0, '', '조커방', true);
      expect(link.sent.last, encode(Cmd.create, [3, 0, '', '조커방', 1]));
      app.watchRoom(7);
      expect(link.sent.last, encode(Cmd.watch, [7, '']));
      app.placeJoker(2);
      expect(link.sent.last, encode(Cmd.joker, [2]));
      app.selectTarget(2, 0);
      app.guess(AppState.jokerGuess);
      expect(link.sent.last, encode(Cmd.guess, [2, 0, 'J']));
      app.onLine(encode(Cmd.room, [1, 2, 4, 30, lst([rec([2, '제윤', 0])]), '방', 1, lst([rec([1, '재윤'])])]));
      expect(app.watching, true);
      app.onLine(encode(Cmd.guessed, [2, 3, 0, 'J', 'OK']));
      expect(app.log.last, contains('조커'));
    });
    test('랭킹과 관전하다 참가: 보내는 메시지와 받은 랭킹', () async {
      final link = FakeLink();
      final app = AppState((h, p, onLine, onClosed) async => link);
      await app.connect('127.0.0.1', 30000, '재윤');
      app.onLine(encode(Cmd.welcome, [1, '재윤', 0]));
      app.openRanking();
      expect(link.sent.last, 'RANK');
      expect([app.rankingOpen, app.ranking], [true, null]); // 받기 전에는 '받아 오는 중'
      app.onLine(encode(Cmd.ranking, [lst([rec([1, '하늘', 3, 1]), rec([2, '재윤', 1, 2])])]));
      expect(app.ranking!.map((r) => '${r.rank}${r.name}${r.wins}${r.losses}${r.rate}').toList(), ['1하늘3175', '2재윤1233']);
      app.onLine(encode(Cmd.ranking, ['']));
      expect(app.ranking, isEmpty); // 기록이 없으면 빈 목록

      // 대기 중인 방을 관전: 자리가 있으면 참가할 수 있다
      final waiting = encode(Cmd.room, [3, 2, 3, 0, lst([rec([2, '제윤', 0])]), '방', 0, lst([rec([1, '재윤'])])]);
      app.onLine(waiting);
      expect([app.watching, app.canJoin, app.rankingOpen], [true, true, false]); // 방에 들어가면 랭킹 창은 닫힘
      app.joinGame();
      expect(link.sent.last, 'JOIN');
      final full = encode(Cmd.room, [3, 2, 1, 0, lst([rec([2, '제윤', 0])]), '방', 0, lst([rec([1, '재윤'])])]);
      app.onLine(full);
      expect(app.canJoin, false); // 꽉 찬 방
      app.onLine(encode(Cmd.room, [3, 2, 3, 0, lst([rec([2, '제윤', 0]), rec([1, '재윤', 0])]), '방', 0, '']));
      expect([app.watching, app.canJoin], [false, false]); // 참가하면 관전자가 아님
    });
    test('끊기면 재접속키로 다시 연결하고, 같은 ID면 방과 게임을 이어 감', () async {
      final links = <FakeLink>[];
      late void Function(String) closed;
      final app = AppState((h, p, onLine, onClosed) async {
        closed = onClosed;
        links.add(FakeLink());
        return links.last;
      })..retryDelay = Duration.zero;
      await app.connect('192.168.0.5', 30000, '재윤');
      app.onLine('WELCOME\t1\t재윤\t0\tabcdef0123456789');
      app.onLine(encode(Cmd.room, [1, 1, 2, 0, lst([rec([1, '재윤', 0, 0]), rec([2, '제윤', 1, 1])]), '방', 0, '']));
      expect(app.room!.member(2)!.away, true); // 상대가 끊겨 기다리는 중
      app.onLine(encode(Cmd.gameStart, [lst([rec([1, '재윤']), rec([2, '제윤'])])]));
      app.onLine(encode(Cmd.state, ['DRAW', 1, 7, 8, 0, '', lst([rec([1, 1, 'B0-W3']), rec([2, 1, 'W?-B?'])])]));
      app.onLine(encode(Cmd.chat, [2, '제윤', '안녕']));
      final logBefore = app.log.length;
      closed('서버와 연결이 끊어졌어요.');
      expect(app.reconnecting, true);
      expect(app.screen, Screen.room); // 화면은 그대로 두고
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(links.length, 2);
      expect(links.last.sent.single, 'HELLO\t재윤\t0\tabcdef0123456789'); // 재접속키를 붙여 다시 등록
      app.onLine('WELCOME\t1\t재윤\t0\tabcdef0123456789');
      expect(app.reconnecting, false);
      expect(app.chat.any((c) => c.text == '안녕'), true); // 대화는 남아 있음
      app.onLine(encode(Cmd.room, [1, 1, 2, 0, lst([rec([1, '재윤', 0, 0]), rec([2, '제윤', 1, 0])]), '방', 0, '']));
      app.onLine(encode(Cmd.gameStart, [lst([rec([1, '재윤']), rec([2, '제윤'])])]));
      expect(app.log.length, logBefore); // 같은 게임이라 추리 기록을 지우지 않음
      expect(app.screen, Screen.room);
      app.dispose();
    });
    test('다시 접속했는데 서버가 답하지 않으면 그 연결을 닫고 다시 해 봄', () async {
      final links = <FakeLink>[];
      late void Function(String) closed;
      final app = AppState((h, p, onLine, onClosed) async {
        closed = onClosed;
        links.add(FakeLink());
        return links.last;
      })
        ..retryDelay = Duration.zero
        ..answerLimit = const Duration(milliseconds: 30);
      await app.connect('127.0.0.1', 30000, '재윤');
      app.onLine('WELCOME\t1\t재윤\t0\tk1');
      closed('끊김');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect([links.length, links[1].closed], [2, false]); // 다시 접속해 HELLO를 보냄
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(links[1].closed, true); // WELCOME이 오지 않아 닫고
      expect(links.length, greaterThanOrEqualTo(3)); // 새로 접속
      expect(links.last.sent.single, 'HELLO\t재윤\t0\tk1');
      app.onLine('WELCOME\t1\t재윤\t0\tk1');
      expect(app.reconnecting, false);
      app.dispose();
    });
    test('다시 연결했는데 ID가 다르면(게임이 끝남) 대기실로, 거절되면 접속 화면으로', () async {
      late void Function(String) closed;
      var fail = false;
      final app = AppState((h, p, onLine, onClosed) async {
        if (fail) throw const SocketExceptionLike();
        closed = onClosed;
        return FakeLink();
      })..retryDelay = Duration.zero;
      await app.connect('127.0.0.1', 30000, '재윤');
      app.onLine('WELCOME\t1\t재윤\t0\tk1');
      app.onLine(encode(Cmd.room, [1, 1, 2, 0, lst([rec([1, '재윤', 0])]), '방', 0, '']));
      closed('끊김');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      app.onLine('WELCOME\t7\t재윤\t0\tk2');
      expect([app.screen, app.room, app.myId], [Screen.lobby, null, 7]);
      closed('끊김');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      app.onLine(encode(Cmd.error, ['NAME_TAKEN', '이미 접속 중인 닉네임이에요.']));
      expect([app.screen, app.reconnecting, app.connectError], [Screen.connect, false, '이미 접속 중인 닉네임이에요.']);
      fail = true; // 서버가 꺼져 있으면 1분 동안 다시 해 보다가 그만둔다 (여기서는 그만두기 버튼)
      await app.connect('127.0.0.1', 30000, '재윤');
      expect(app.connectError, isNotNull);
      app.dispose();
    });
    test('효과음: 게임 소식마다 소리를 내고, 끄면 내지 않음', () async {
      final sound = FakeSound();
      final app = AppState((h, p, onLine, onClosed) async => FakeLink(), sound: sound);
      await app.connect('127.0.0.1', 30000, '재윤');
      app.onLine('WELCOME\t1\t재윤\t0\tk');
      app.onLine(encode(Cmd.room, [1, 1, 2, 0, lst([rec([1, '재윤', 0]), rec([2, '제윤', 1])]), '방', 0, '']));
      app.onLine(encode(Cmd.gameStart, [lst([rec([1, '재윤']), rec([2, '제윤'])])]));
      app.onLine(encode(Cmd.state, ['DRAW', 1, 8, 8, 0, '', lst([rec([1, 1, 'B0-W3']), rec([2, 1, 'W?-B?'])])]));
      app.onLine(encode(Cmd.turn, [1]));
      app.onLine(encode(Cmd.state, ['GUESS', 1, 7, 8, 0, 'B5', lst([rec([1, 1, 'B0-W3']), rec([2, 1, 'W?-B?'])])]));
      app.onLine(encode(Cmd.guessed, [1, 2, 1, 4, 'OK']));
      expect([app.fxPlayer, app.fxIndex], [2, 1]); // 맞힌 타일이 반짝임
      app.onLine(encode(Cmd.guessed, [1, 2, 0, 3, 'NO']));
      app.onLine(encode(Cmd.placed, [1, 2, 1]));
      app.onLine(encode(Cmd.chat, [2, '제윤', 'ㅋㅋ']));
      app.onLine(encode(Cmd.chat, [1, '재윤', '내 말']));
      app.onLine(encode(Cmd.gameOver, [lst([rec([1, 1, '재윤']), rec([2, 2, '제윤'])])]));
      expect(sound.played, [Sfx.start, Sfx.turn, Sfx.draw, Sfx.correct, Sfx.wrong, Sfx.place, Sfx.chat, Sfx.win]);
      app.toggleSound();
      app.onLine(encode(Cmd.chat, [2, '제윤', '조용']));
      expect(sound.played.length, 8);
      app.dispose();
    });
    test('효과음 파일: 코드로 만든 소리는 올바른 WAV (22050Hz 16비트 모노)', () {
      for (final name in Sfx.all) {
        final b = synth(name);
        final d = ByteData.sublistView(b);
        expect(String.fromCharCodes(b.sublist(0, 4)), 'RIFF');
        expect(String.fromCharCodes(b.sublist(8, 12)), 'WAVE');
        expect(d.getUint32(24, Endian.little), 22050);
        expect(d.getUint32(40, Endian.little), b.length - 44);
        expect(b.length, greaterThan(44 + 22050 * 2 * 0.02)); // 20ms 넘게
      }
      expect(Sfx.file(Sfx.turn), 'assets/sounds/turn.wav'); // 직접 만든 소리를 넣을 자리
    });
    test('접속 실패 이유를 오류 번호로 알려 줌', () {
      expect(connectHelp('SocketException: 거부 (OS Error: 거부, errno = 1225)'), contains('서버가 켜져 있지 않아요'));
      expect(connectHelp('SocketException: Connection timed out (OS Error: x, errno = 10060)'), contains('방화벽'));
      expect(connectHelp("SocketException: Failed host lookup: 'abc' (errno = 11001)"), contains('주소를 찾을 수 없어요'));
      expect(connectHelp('무언가'), contains('주소와 포트를 확인'));
    });
    test('"/w 이름 내용"은 귓속말로', () async {
      final link = FakeLink();
      final app = AppState((h, p, onLine, onClosed) async => link);
      await app.connect('127.0.0.1', 30000, '재윤');
      app.sendChat('/w 제윤 몰래 할 말');
      expect(link.sent.last, 'WHISPER\t제윤\t몰래 할 말');
      app.sendChat('그냥 채팅');
      expect(link.sent.last, 'CHAT\t그냥 채팅');
    });
  });
}
