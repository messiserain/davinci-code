// 미리보기: 서버 없이 화면을 확인하는 예시 데이터.
// 실제 서버가 보내는 것과 같은 프로토콜 메시지를 만들어 AppState.onLine에 넣는다.
// 그래서 화면이 메시지의 어떤 값을 쓰는지 그대로 확인할 수 있다.
import '../app_state.dart';
import '../protocol/proto.dart';

const me = 1;
const _names = {1: '재윤', 2: '제윤', 3: '민수', 4: '하늘'};

/// 예시 캐릭터 (미리보기에서 내 캐릭터를 바꾸면 여기도 바뀐다)
final Map<int, int> demoAvatars = {1: 0, 2: 9, 3: 20, 4: 1};

String _rec(List<Object> v) => v.join(us);
String _list(List<String> recs) => recs.join(rs);

String _welcome() => encode(Cmd.welcome, [me, _names[me], demoAvatars[me]]);

/// USERS: ID, 닉네임, 있는곳(0 로비 / 방 번호), 캐릭터
String _users({int room = 1}) => encode(Cmd.users, [
  _list([
    for (final id in _names.keys) _rec([id, _names[id]!, id == 4 && room == 1 ? 0 : room, demoAvatars[id]!]),
  ]),
]);

String _room(int max, List<int> ids, {List<int> ready = const [], int time = 30}) => encode(Cmd.room, [
  1,
  ids.first,
  max,
  time,
  _list([
    for (final id in ids) _rec([id, _names[id]!, ready.contains(id) ? 1 : 0]),
  ]),
  '초보만 오세요',
]);

String _gameStart(List<int> ids) => encode(Cmd.gameStart, [
  _list([
    for (final id in ids) _rec([id, _names[id]!]),
  ]),
]);

/// STATE: 단계, 차례ID, 검정더미, 흰더미, 남은초, 뽑은타일, 자리목록(ID,생존,타일들)
String _state(
  String phase,
  int turn,
  int black,
  int white,
  int secs,
  String drawn,
  Map<int, String> seats, {
  Set<int> out = const {},
}) => encode(Cmd.state, [
  phase,
  turn,
  black,
  white,
  secs,
  drawn,
  _list([
    for (final e in seats.entries) _rec([e.key, out.contains(e.key) ? 0 : 1, e.value]),
  ]),
]);

/// 미리보기 장면들. 이름 → 넣을 메시지 목록 (부를 때마다 새로 만들어서 바꾼 캐릭터가 반영된다)
Map<String, List<String>> get scenes => {
  '로비': [
    _welcome(),
    _users(room: 0),
    encode(Cmd.lobby, [
      _list([
        _rec([1, 2, 4, 'WAIT', 0, '초보만 오세요']),
        _rec([2, 4, 4, 'PLAY', 1, '고수방']),
        _rec([3, 1, 3, 'WAIT', 0, '3인 한 판 해요']),
      ]),
    ]),
    encode(Cmd.sys, ['하늘님이 들어왔어요.']),
    encode(Cmd.chat, [4, '하늘', '안녕하세요! 같이 하실 분?']),
    encode(Cmd.chat, [me, '재윤', '저요 ㅎㅎ']),
  ],
  '대기실 (4인 방)': [
    _welcome(),
    _users(),
    _room(4, [1, 2, 3], ready: [2]),
    encode(Cmd.sys, ['제윤님이 방에 들어왔어요.']),
    encode(Cmd.sys, ['민수님이 방에 들어왔어요.']),
    encode(Cmd.chat, [2, '제윤', '준비했어요!']),
    encode(Cmd.chat, [3, '민수', '한 명만 더 오면 4인전이네요']),
  ],
  '2인 게임': [
    _welcome(),
    _users(),
    _room(2, [1, 2], ready: [2]),
    _gameStart([1, 2]),
    encode(Cmd.guessed, [2, 1, 3, 8, 'OK']),
    encode(Cmd.placed, [2, 1, 0]),
    encode(Cmd.turn, [1]),
    _state('GUESS', 1, 6, 6, 24, 'W4', {1: 'B1-W3-B6-W8*-B10', 2: 'W0*-B?-W?-B5*-W?-B?'}),
    encode(Cmd.chat, [2, '제윤', '8을 어떻게 알았지…']),
    encode(Cmd.chat, [me, '재윤', '감이에요 ㅎㅎ']),
  ],
  '3인 게임': [
    _welcome(),
    _users(),
    _room(3, [1, 2, 3], ready: [2, 3]),
    _gameStart([1, 2, 3]),
    encode(Cmd.guessed, [1, 2, 1, 4, 'OK']),
    _state('CONTINUE', 1, 5, 5, 18, 'B3', {1: 'B0-W2-B7*-W9', 2: 'B?-W4*-W?-B8*-B?', 3: 'W1*-B?-W?-B?'}),
    encode(Cmd.chat, [3, '민수', '연속으로 맞히는 거 아니죠?']),
    encode(Cmd.chat, [2, '제윤', '긴장되네요']),
  ],
  '4인 게임': [
    _welcome(),
    _users(),
    _room(4, [1, 2, 3, 4], ready: [2, 3, 4]),
    _gameStart([1, 2, 3, 4]),
    encode(Cmd.guessed, [2, 4, 2, 10, 'OK']),
    encode(Cmd.turn, [3]),
    _state('GUESS', 3, 5, 5, 21, 'B?', {1: 'W1-B4-W6', 2: 'B0*-W?-B?', 3: 'B?-W5*-B9*-W?', 4: 'W?-B?-W10*'}),
    encode(Cmd.chat, [4, '하늘', '벌써 하나 열렸어요 ㅠㅠ']),
    encode(Cmd.chat, [3, '민수', '이번엔 제윤님 차례 노립니다']),
  ],
  '결과 (3인)': [
    _welcome(),
    _users(),
    _room(3, [1, 2, 3], ready: [2, 3]),
    _gameStart([1, 2, 3]),
    encode(Cmd.elim, [3]),
    encode(Cmd.elim, [2]),
    _state(
      'OVER',
      1,
      2,
      3,
      0,
      '',
      {1: 'B0*-W2*-B7*-W9*-B11*', 2: 'B1*-W4*-W5*-B8*-B9*-W11*', 3: 'W1*-B3*-W6*-B6*-W7*'},
      out: {2, 3},
    ),
    encode(Cmd.gameOver, [
      _list([
        _rec([1, 1, '재윤']),
        _rec([2, 2, '제윤']),
        _rec([3, 3, '민수']),
      ]),
    ]),
  ],
};

/// 미리보기용 연결: 채팅·귓속말·캐릭터 바꾸기는 서버가 돌려줄 메시지를 대신 만들어 주고,
/// 다른 요청은 서버로 보낼 메시지를 채팅창에 보여 주기만 한다.
class DemoLink implements Link {
  final void Function(String line) onLine;
  final void Function(String text) note;
  DemoLink(this.onLine, this.note);

  @override
  void send(String line) {
    final m = Msg.parse(line);
    switch (m.cmd) {
      case Cmd.hello:
        demoAvatars[me] = m.i(1).clamp(0, avatarCount - 1);
        for (final l in scenes['로비']!) {
          onLine(l);
        }
      case Cmd.chat:
        onLine(encode(Cmd.chat, [me, _names[me], m.s(0)]));
      case Cmd.whisper:
        onLine(encode(Cmd.whisper, [me, _names[me], m.s(0), m.s(1)]));
      case Cmd.avatar:
        note(pretty(line));
        demoAvatars[me] = m.i(0).clamp(0, avatarCount - 1);
        onLine(_users());
      default:
        note(pretty(line)); // 서버가 있다면 이 메시지가 간다
    }
  }

  @override
  void close() {}
}
