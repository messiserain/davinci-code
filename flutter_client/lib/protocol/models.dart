// 서버가 보낸 메시지를 화면에서 쓰기 좋은 모양으로 바꾼 것들.
import 'proto.dart';

/// 타일 하나. 표기: B5(내 숨은 타일), W11*(공개됨), B?(남의 숨은 타일 - 색만 앎), BJ·WJ*(조커)
class TileView {
  final bool black;
  final int? number; // 모르면 null, 조커도 null
  final bool revealed;
  final bool joker; // 조커인 줄 알 때만 true

  const TileView(this.black, this.number, this.revealed, {this.joker = false});

  factory TileView.parse(String code) {
    final black = code.startsWith('B');
    final revealed = code.endsWith('*');
    final digits = code.replaceAll(RegExp(r'[^0-9]'), '');
    return TileView(black, digits.isEmpty ? null : int.parse(digits), revealed, joker: code.contains('J'));
  }

  /// 숫자나 조커인 것을 아는지
  bool get known => number != null || joker;

  String get colorName => black ? '검정' : '흰색';
}

/// STATE의 자리 하나: 플레이어 ID, 살아 있는지, 타일 줄(왼쪽부터 작은 수)
class SeatState {
  final int id;
  final bool alive;
  final List<TileView> tiles;

  const SeatState(this.id, this.alive, this.tiles);

  int get hiddenCount => tiles.where((t) => !t.revealed).length;
}

/// STATE: 받는 사람마다 따로 만든 게임 상태
class GameView {
  final String phase; // DRAW, GUESS, CONTINUE, REVEAL_SELF, OVER
  final int turnId;
  final int blackLeft;
  final int whiteLeft;
  final int seconds; // 이 단계 남은 시간, 0이면 무제한
  final TileView? drawn;
  final List<SeatState> seats;

  const GameView(this.phase, this.turnId, this.blackLeft, this.whiteLeft, this.seconds, this.drawn, this.seats);

  factory GameView.parse(Msg m) {
    final seats = <SeatState>[];
    for (final r in m.list(6)) {
      final tiles = r.length > 2 && r[2].isNotEmpty ? r[2].split('-').map(TileView.parse).toList() : <TileView>[];
      seats.add(SeatState(int.tryParse(r[0]) ?? 0, r.length > 1 && r[1] == '1', tiles));
    }
    final drawn = m.s(5);
    return GameView(m.s(0), m.i(1), m.i(2), m.i(3), m.i(4), drawn.isEmpty ? null : TileView.parse(drawn), seats);
  }

  SeatState? seat(int id) {
    for (final s in seats) {
      if (s.id == id) return s;
    }
    return null;
  }

  bool get over => phase == 'OVER';
}

class Member {
  final int id;
  final String name;
  final bool ready;
  final bool away; // 게임 중에 연결이 끊겨 돌아오기를 기다리는 중
  const Member(this.id, this.name, this.ready, {this.away = false});
}

/// ROOM: 방번호, 방장ID, 최대인원, 제한시간, 참가자목록(ID,닉네임,준비,끊김), 제목, 조커, 관전자목록(ID,닉네임)
class RoomInfo {
  final int id;
  final int hostId;
  final int max;
  final int timeLimit;
  final List<Member> members;
  final String title;
  final bool jokers;
  final List<Member> watchers;

  const RoomInfo(
    this.id,
    this.hostId,
    this.max,
    this.timeLimit,
    this.members,
    this.title, {
    this.jokers = false,
    this.watchers = const [],
  });

  factory RoomInfo.parse(Msg m) {
    final members = m
        .list(4)
        .map((r) => Member(int.tryParse(r[0]) ?? 0, r[1], r.length > 2 && r[2] == '1', away: r.length > 3 && r[3] == '1'))
        .toList();
    final watchers = m.list(7).map((r) => Member(int.tryParse(r[0]) ?? 0, r.length > 1 ? r[1] : '', false)).toList();
    return RoomInfo(m.i(0), m.i(1), m.i(2), m.i(3), members, m.s(5), jokers: m.s(6) == '1', watchers: watchers);
  }

  bool isWatcher(int id) => watchers.any((w) => w.id == id);

  Member? member(int id) {
    for (final x in members) {
      if (x.id == id) return x;
    }
    return null;
  }
}

/// LOBBY의 방 하나: 방번호, 현재인원, 최대인원, 상태(WAIT/PLAY), 잠김, 제목, 조커
class LobbyRoom {
  final int id;
  final int count;
  final int max;
  final bool playing;
  final bool locked;
  final String title;
  final bool jokers;

  const LobbyRoom(this.id, this.count, this.max, this.playing, this.locked, this.title, [this.jokers = false]);

  factory LobbyRoom.parse(List<String> r) => LobbyRoom(
    int.parse(r[0]),
    int.parse(r[1]),
    int.parse(r[2]),
    r[3] == 'PLAY',
    r[4] == '1',
    r[5],
    r.length > 6 && r[6] == '1',
  );
}

/// USERS의 접속자 한 명: ID, 닉네임, 있는 곳(0이면 로비, 아니면 방 번호), 캐릭터 번호
class UserEntry {
  final int id;
  final String name;
  final int roomId;
  final int avatar;
  const UserEntry(this.id, this.name, this.roomId, [this.avatar = 0]);

  factory UserEntry.parse(List<String> r) => UserEntry(
    int.tryParse(r[0]) ?? 0,
    r.length > 1 ? r[1] : '',
    r.length > 2 ? int.tryParse(r[2]) ?? 0 : 0,
    r.length > 3 ? int.tryParse(r[3]) ?? 0 : 0,
  );
}

class Rank {
  final int rank;
  final int id;
  final String name;
  const Rank(this.rank, this.id, this.name);
}

/// RANKING의 한 줄: 순위, 닉네임, 승, 패
class RankRow {
  final int rank;
  final String name;
  final int wins;
  final int losses;
  const RankRow(this.rank, this.name, this.wins, this.losses);

  factory RankRow.parse(List<String> r) => RankRow(
    int.tryParse(r[0]) ?? 0,
    r.length > 1 ? r[1] : '',
    r.length > 2 ? int.tryParse(r[2]) ?? 0 : 0,
    r.length > 3 ? int.tryParse(r[3]) ?? 0 : 0,
  );

  /// 승률(%)
  int get rate => wins + losses == 0 ? 0 : (wins * 100 / (wins + losses)).round();
}

enum LineKind { chat, whisper, sys, error, outgoing }

/// 채팅창 한 줄
class ChatLine {
  final LineKind kind;
  final int senderId;
  final String name;
  final String text;
  final String to; // 귓속말 받는 사람
  final bool mine;

  const ChatLine(this.kind, this.text, {this.senderId = 0, this.name = '', this.to = '', this.mine = false});
}
