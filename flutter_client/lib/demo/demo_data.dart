// 미리보기: 서버 없이 화면을 확인하는 예시 데이터.
import '../app_state.dart';
import '../protocol/proto.dart';

const me = 1;
const _names = {1: '재윤', 2: '제윤', 3: '민수', 4: '하늘', 5: '지아'};

/// 예시 캐릭터
final Map<int, int> demoAvatars = {1: 0, 2: 9, 3: 20, 4: 1, 5: 12};

String _rec(List<Object> v) => v.join(us);
String _list(List<String> recs) => recs.join(rs);

String _welcome() => encode(Cmd.welcome, [me, _names[me], demoAvatars[me]]);

/// USERS: ID, 닉네임, 있는곳(0 로비 / 방 번호), 캐릭터
String _users({int room = 1}) => encode(Cmd.users, [
  _list([
    for (final id in _names.keys) _rec([id, _names[id]!, id == 4 && room == 1 ? 0 : room, demoAvatars[id]!]),
  ]),
]);

String _room(
  int max,
  List<int> ids, {
  List<int> ready = const [],
  int time = 30,
  bool jokers = false,
  List<int> watchers = const [],
}) => encode(Cmd.room, [
  1,
  ids.first,
  max,
  time,
  _list([
    for (final id in ids) _rec([id, _names[id]!, ready.contains(id) ? 1 : 0]),
  ]),
  '초보만 오세요',
  jokers ? 1 : 0,
  _list([
    for (final id in watchers) _rec([id, _names[id]!]),
  ]),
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

/// 로비 장면 메시지
List<String> _lobby() => [
  _welcome(),
  _users(room: 0),
  encode(Cmd.lobby, [
    _list([
      _rec([1, 2, 4, 'WAIT', 0, '초보만 오세요']),
      _rec([2, 4, 4, 'PLAY', 1, '고수방', 1]),
      _rec([3, 1, 3, 'WAIT', 0, '3인 한 판 해요']),
    ]),
  ]),
  encode(Cmd.sys, ['하늘님이 들어왔어요.']),
  encode(Cmd.chat, [4, '하늘', '안녕하세요! 같이 하실 분?']),
  encode(Cmd.chat, [me, '재윤', '저요 ㅎㅎ']),
];

/// 예시 랭킹: 순위, 닉네임, 승, 패
String _ranking() => encode(Cmd.ranking, [
  _list([
    _rec([1, '하늘', 7, 2]),
    _rec([2, '재윤', 5, 3]),
    _rec([3, '제윤', 4, 4]),
    _rec([4, '민수', 2, 3]),
    _rec([4, 'player7', 2, 3]),
    _rec([6, '지아', 1, 5]),
  ]),
]);

/// 미리보기 장면들. 이름 → 넣을 메시지 목록. '랭킹'은 로비를 띄운 뒤 랭킹 창을 연다.
Map<String, List<String>> get scenes => {
  '로비': _lobby(),
  '랭킹': _lobby(),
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
  '다시 연결 중': [
    _welcome(),
    _users(),
    _room(2, [1, 2], ready: [2]),
    _gameStart([1, 2]),
    _state('DRAW', 1, 6, 7, 0, '', {1: 'B1-W3-B6-W8*-B10', 2: 'W0*-B?-W?-B5*-W?-B?'}),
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
  '조커 놓기 (2인)': [
    _welcome(),
    _users(),
    _room(2, [1, 2], ready: [2], jokers: true),
    _gameStart([1, 2]),
    encode(Cmd.guessed, [1, 2, 2, 'J', 'OK']),
    encode(Cmd.placed, [1, 4, 0]),
    encode(Cmd.turn, [2]),
    encode(Cmd.guessed, [2, 1, 3, 8, 'OK']),
    encode(Cmd.placed, [2, 1, 0]),
    encode(Cmd.turn, [1]),
    _state('JOKER', 1, 5, 6, 25, 'BJ', {1: 'B1-W3-B6-W8*-B10', 2: 'W0*-B?-WJ*-B?-W?'}),
    encode(Cmd.chat, [2, '제윤', '조커 뽑으셨죠? 표정이 다 보여요']),
  ],
  '4인 관전': [
    _welcome(),
    _users(),
    _room(4, [2, 3, 4, 5], ready: [3, 4, 5], jokers: true, watchers: [1]),
    _gameStart([2, 3, 4, 5]),
    encode(Cmd.guessed, [2, 4, 2, 10, 'OK']),
    encode(Cmd.turn, [3]),
    _state('GUESS', 3, 4, 5, 18, 'W?', {2: 'B0*-W?-B?', 3: 'B?-W5*-B9*-W?', 4: 'W?-B?-W10*', 5: 'B?-WJ*-W?-B?'}),
    encode(Cmd.sys, ['재윤님이 관전하러 왔어요.']),
    encode(Cmd.chat, [5, '지아', '구경 오셨네요! 응원해 주세요']),
  ],
  '관전 (대기 중)': [
    _welcome(),
    _users(),
    _room(4, [2, 3, 4], ready: [3], watchers: [1]),
    encode(Cmd.sys, ['재윤님이 관전하러 왔어요.']),
    encode(Cmd.chat, [2, '제윤', '한 자리 남았어요! 참가하실래요?']),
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

/// 미리보기용 연결: 채팅·귓속말·캐릭터 바꾸기는 서버 대신 답을 만들어 준다.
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
        for (final l in _lobby()) {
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
      case Cmd.ping:
        onLine(encode(Cmd.pong));
      case Cmd.rank:
        note(pretty(line));
        onLine(_ranking());
      case Cmd.join:
        note(pretty(line));
        onLine(_room(4, [2, 3, 4, me], ready: [3]));
        onLine(encode(Cmd.sys, ['재윤님이 관전을 마치고 참가했어요.']));
      default:
        note(pretty(line)); // 서버가 있다면 이 메시지가 간다
    }
  }

  @override
  void close() {}
}
