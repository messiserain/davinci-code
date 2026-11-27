import 'package:davinci_client/app_state.dart';
import 'package:davinci_client/net/java_utf.dart';
import 'package:davinci_client/protocol/models.dart';
import 'package:davinci_client/protocol/proto.dart';
import 'package:davinci_client/ui/characters.dart';
import 'package:davinci_client/ui/table/table_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// 목록 값 만들기: 항목 안은 US, 항목끼리는 RS
String rec(List<Object> v) => v.join(us);
String lst(List<String> r) => r.join(rs);

class FakeLink implements Link {
  final sent = <String>[];
  @override
  void send(String line) => sent.add(line);
  @override
  void close() {}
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
