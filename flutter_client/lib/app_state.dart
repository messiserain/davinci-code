// 클라이언트의 상태와 동작을 한곳에 모은 것.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'protocol/models.dart';
import 'protocol/proto.dart';
import 'sound.dart';

/// 메시지를 보낼 곳. 실제 게임에서는 서버 소켓(net/net_link.dart), 미리보기에서는 예시 데이터(demo/).
abstract class Link {
  void send(String line);
  void close();
}

typedef Connector = Future<Link> Function(
  String host,
  int port,
  void Function(String line) onLine,
  void Function(String reason) onClosed,
);

enum Screen { connect, lobby, room }

/// 접속에 실패한 이유를 알아듣기 쉽게 바꾼다. Windows 오류 번호로 구분한다.
String connectHelp(Object e) {
  final s = e.toString();
  bool has(List<String> keys) => keys.any(s.contains);
  if (has(['errno = 1225', 'errno = 10061', 'refused'])) {
    return '그 주소에 서버가 켜져 있지 않아요. 서버 PC에서 start-server.bat을 실행했는지, 포트가 맞는지 확인해 주세요.';
  }
  if (has(['errno = 10060', 'timed out'])) {
    return '서버에서 답이 없어요. 주소가 맞는지, 같은 네트워크(와이파이)인지, 서버 PC의 방화벽에서 Java를 허용했는지 확인해 주세요.';
  }
  if (has(['errno = 11001', 'errno = 11004', 'host lookup'])) {
    return '주소를 찾을 수 없어요. 서버 PC에 나온 접속 주소(예: 192.168.0.5)를 넣어 주세요.';
  }
  return '서버에 접속할 수 없어요. 주소와 포트를 확인해 주세요.';
}

class AppState extends ChangeNotifier {
  AppState(this._connector, {this.sound = const SilentSound()});

  final Connector _connector;
  final SoundOut sound;
  Link? _link;
  bool soundOn = true; // 효과음

  Screen screen = Screen.connect;
  bool connecting = false;
  String? connectError;

  // 연결 확인과 다시 연결
  static const pingEvery = Duration(seconds: 10); // 이만큼마다 PING
  static const silentLimit = Duration(seconds: 30); // 이만큼 아무것도 못 받으면 끊긴 것으로 본다
  static const retryFor = Duration(seconds: 60); // 서버가 자리를 지켜 주는 시간만큼 다시 연결해 본다
  Duration retryDelay = const Duration(seconds: 2);
  Duration answerLimit = const Duration(seconds: 10); // 다시 접속한 뒤 이 안에 WELCOME이 없으면 다시 해 본다
  bool reconnecting = false; // 연결이 끊겨 다시 연결하는 중
  int retryCount = 0;
  String _host = '';
  int _port = 0;
  String _key = ''; // 재접속키 (WELCOME으로 받음)
  DateTime _lastHeard = DateTime.now();
  DateTime _retryUntil = DateTime.now();
  Timer? _heartbeat;
  Timer? _retryTimer;

  int myId = 0;
  String myName = '';
  int myAvatar = 0; // 내 캐릭터
  final Map<int, int> _avatars = {}; // 사람마다 캐릭터
  List<UserEntry> users = [];
  List<LobbyRoom> rooms = [];
  RoomInfo? room;
  List<Member> order = []; // 게임의 차례 순서
  GameView? game;
  List<Rank>? result; // GAMEOVER를 받으면 결과 창을 띄운다
  bool rankingOpen = false; // 대기실의 랭킹 창
  List<RankRow>? ranking; // 받은 랭킹. 받기 전이면 null
  final List<ChatLine> chat = [];
  final List<String> log = []; // 추리 기록
  String banner = ''; // 게임판 가운데에 잠깐 보여 줄 소식

  bool noteOn = true; // 추리 노트 (올 수 있는 숫자 표시)
  // 방금 넣거나 맞힌 타일: 게임판에서 잠깐 반짝인다
  int fxSeq = 0;
  int? fxPlayer;
  int? fxIndex;
  int? targetId; // 내가 고른 상대 타일
  int? targetIndex;

  DateTime? _deadline;
  Timer? _ticker;

  // 보내기

  Future<void> connect(String host, int port, String name) async {
    final n = clean(name, 10);
    if (n.length < 2) {
      connectError = '닉네임은 2~10글자로 정해 주세요.';
      notifyListeners();
      return;
    }
    connecting = true;
    connectError = null;
    _host = host;
    _port = port;
    _key = '';
    notifyListeners();
    try {
      _link = await _connector(host, port, onLine, _onClosed);
      _link!.send(encode(Cmd.hello, [n, myAvatar]));
      _startHeartbeat();
    } catch (e) {
      connecting = false;
      connectError = connectHelp(e);
      notifyListeners();
    }
  }

  void _send(String line) => _link?.send(line);

  void createRoom(int max, int timeLimit, String password, String title, [bool jokers = false]) =>
      _send(encode(Cmd.create, [max, timeLimit, clean(password, 10), clean(title, 20), jokers ? 1 : 0]));

  void enterRoom(int roomId, [String password = '']) => _send(encode(Cmd.enter, [roomId, clean(password, 10)]));

  /// 관전: 게임 중인 방도 볼 수 있다. 공개된 타일의 숫자만 받는다.
  void watchRoom(int roomId, [String password = '']) => _send(encode(Cmd.watch, [roomId, clean(password, 10)]));

  /// 뽑은 조커를 내 줄의 index 자리(왼쪽에서 0부터, 맨 끝은 타일 수)에 놓는다
  void placeJoker(int index) => _send(encode(Cmd.joker, [index]));

  void toggleSound() {
    soundOn = !soundOn;
    notifyListeners();
  }

  void _sfx(String name) {
    if (soundOn) sound.play(name);
  }

  void _fx(int playerId, int index) {
    fxSeq++;
    fxPlayer = playerId;
    fxIndex = index;
  }

  /// 추리 노트를 켜고 끈다. 직접 추리하고 싶으면 끈다.
  void toggleNote() {
    noteOn = !noteOn;
    notifyListeners();
  }

  /// 관전하던 방에 참가자로 들어가기 (대기 중이고 자리가 있을 때)
  void joinGame() => _send(encode(Cmd.join));

  /// 랭킹 창을 열고 서버에 랭킹을 달라고 한다
  void openRanking() {
    rankingOpen = true;
    ranking = null;
    notifyListeners();
    _send(encode(Cmd.rank));
  }

  void closeRanking() {
    rankingOpen = false;
    notifyListeners();
  }

  void setReady(bool on) => _send(encode(Cmd.ready, [on ? 1 : 0]));

  void startGame() => _send(encode(Cmd.start));

  void leaveRoom() => _send(encode(Cmd.leave));

  void draw(bool black) => _send(encode(Cmd.draw, [black ? 'B' : 'W']));

  void stop() => _send(encode(Cmd.stop));

  void revealMine(int index) => _send(encode(Cmd.reveal, [index]));

  /// 캐릭터 바꾸기. 접속 전이면 내 선택만 바꾸고, 접속 중이면 서버에 알린다.
  void changeAvatar(int avatar) {
    if (avatar < 0 || avatar >= avatarCount) return;
    myAvatar = avatar;
    if (myId != 0) _send(encode(Cmd.avatar, [avatar]));
    notifyListeners();
  }

  /// 상대의 숨은 타일을 고른다. 숫자 버튼을 누르면 이 타일로 추리한다.
  void selectTarget(int playerId, int index) {
    if (targetId == playerId && targetIndex == index) {
      targetId = null;
      targetIndex = null;
    } else {
      targetId = playerId;
      targetIndex = index;
    }
    notifyListeners();
  }

  /// 조커로 추리할 때의 숫자 값
  static const jokerGuess = -1;

  void guess(int number) {
    if (targetId == null || targetIndex == null) return;
    _send(encode(Cmd.guess, [targetId, targetIndex, number == jokerGuess ? 'J' : number]));
  }

  /// 채팅 입력: "/w 닉네임 내용"이면 귓속말, 아니면 채팅
  void sendChat(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return;
    final w = RegExp(r'^/(w|귓)\s+(\S+)\s+(.+)$').firstMatch(text);
    if (w != null) {
      _send(encode(Cmd.whisper, [w.group(2), clean(w.group(3)!, 200)]));
    } else {
      _send(encode(Cmd.chat, [clean(text, 200)]));
    }
  }

  /// 결과 창을 닫으면 게임판을 비우고 방 대기 화면으로
  void closeResult() {
    result = null;
    game = null;
    order = [];
    _setDeadline(0);
    notifyListeners();
  }

  void disconnect() {
    _link?.close();
    _link = null;
    _reset('');
  }

  /// 다시 연결하기를 그만두고 접속 화면으로
  void giveUp() => _giveUp('');

  // 연결 확인과 다시 연결

  void _startHeartbeat() {
    _lastHeard = DateTime.now();
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(pingEvery, (_) {
      if (reconnecting || _link == null) return;
      if (DateTime.now().difference(_lastHeard) > silentLimit) {
        _lost('서버 응답이 없어요.');
      } else {
        _send(encode(Cmd.ping));
      }
    });
  }

  /// 연결이 끊겼을 때: 접속해 있었으면 같은 서버에 다시 연결해 본다.
  void _lost(String reason) {
    _link?.close();
    _link = null;
    if (myId == 0 || _key.isEmpty) {
      _reset(reason);
      return;
    }
    if (!reconnecting) {
      reconnecting = true;
      retryCount = 0;
      _retryUntil = DateTime.now().add(retryFor);
      chat.add(ChatLine(LineKind.error, '서버와 연결이 끊어졌어요. 다시 연결하는 중이에요…'));
      notifyListeners();
    }
    _retryTimer?.cancel();
    if (DateTime.now().isAfter(_retryUntil)) {
      _giveUp('서버에 다시 연결하지 못했어요. 서버가 켜져 있는지 확인하고 다시 접속해 주세요.');
      return;
    }
    _retryTimer = Timer(retryCount == 0 ? Duration.zero : retryDelay, _retry);
  }

  Future<void> _retry() async {
    retryCount++;
    notifyListeners();
    try {
      final link = await _connector(_host, _port, onLine, _onClosed);
      if (!reconnecting) {
        link.close(); // 그사이 그만두기를 눌렀음
        return;
      }
      _link = link;
      _lastHeard = DateTime.now();
      link.send(encode(Cmd.hello, [myName, myAvatar, _key]));
      // 소켓은 열렸는데 답이 없으면(중간에 막힌 경우) 닫고 다시 해 본다
      _retryTimer = Timer(answerLimit, () {
        if (reconnecting && _link == link) _lost('');
      });
    } catch (_) {
      if (reconnecting) _lost('');
    }
  }

  void _giveUp(String reason) {
    reconnecting = false;
    _retryTimer?.cancel();
    _link?.close();
    _link = null;
    _reset(reason);
  }

  // 받기

  void onLine(String line) {
    _lastHeard = DateTime.now();
    final m = Msg.parse(line);
    switch (m.cmd) {
      case Cmd.pong:
        return; // 연결 확인의 답. 화면은 그대로
      case Cmd.welcome:
        final back = reconnecting;
        final sameSeat = back && m.i(0) == myId;
        myId = m.i(0);
        myName = m.s(1);
        myAvatar = m.i(2, myAvatar);
        _key = m.s(3);
        connecting = false;
        reconnecting = false;
        _retryTimer?.cancel();
        if (sameSeat) {
          // 예전 자리로 돌아옴: 방 정보와 게임 상태는 서버가 이어서 다시 보내 준다
          chat.add(ChatLine(LineKind.sys, '다시 연결됐어요.'));
        } else {
          room = null;
          game = null;
          result = null;
          order = [];
          log.clear();
          _setDeadline(0);
          screen = Screen.lobby;
          chat.clear();
          if (back) chat.add(ChatLine(LineKind.sys, '다시 연결됐지만, 끊긴 사이에 하던 게임이 끝나 대기실로 돌아왔어요.'));
        }
      case Cmd.error:
        if (reconnecting) {
          _giveUp(m.s(1)); // 다시 연결하다가 거절됨 (예: 다른 사람이 그 닉네임을 씀)
          return;
        }
        if (myId == 0) {
          // 닉네임 등록 전에 거절됨 → 접속 창에 이유를 보여 준다
          connectError = m.s(1);
          connecting = false;
          _heartbeat?.cancel();
          _link?.close();
          _link = null;
        } else {
          chat.add(ChatLine(LineKind.error, m.s(1)));
          _flash(m.s(1));
        }
      case Cmd.users:
        users = m.list(0).map(UserEntry.parse).toList();
        for (final u in users) {
          _avatars[u.id] = u.avatar;
          if (u.id == myId) myAvatar = u.avatar;
        }
      case Cmd.sys:
        chat.add(ChatLine(LineKind.sys, m.s(0)));
      case Cmd.chat:
        chat.add(ChatLine(LineKind.chat, m.s(2), senderId: m.i(0), name: m.s(1), mine: m.i(0) == myId));
        if (m.i(0) != myId) _sfx(Sfx.chat);
      case Cmd.whisper:
        chat.add(ChatLine(LineKind.whisper, m.s(3), senderId: m.i(0), name: m.s(1), to: m.s(2), mine: m.i(0) == myId));
        if (m.i(0) != myId) _sfx(Sfx.chat);
      case Cmd.lobby:
        rooms = m.list(0).map(LobbyRoom.parse).toList();
      case Cmd.room:
        final r = RoomInfo.parse(m);
        if (room == null || room!.id != r.id) {
          chat.clear(); // 방에 들어가면 로비 대화는 지운다
          log.clear();
        }
        room = r;
        screen = Screen.room;
        rankingOpen = false;
      case Cmd.left:
        room = null;
        game = null;
        result = null;
        order = [];
        _setDeadline(0);
        screen = Screen.lobby;
        chat
          ..clear()
          ..add(ChatLine(LineKind.sys, m.s(0)));
      case Cmd.gameStart:
        final next = m.list(0).map((r) => Member(int.parse(r[0]), r[1], false)).toList();
        final resumed = game != null && next.map((p) => p.id).join(',') == order.map((p) => p.id).join(',');
        order = next;
        if (resumed) break; // 다시 연결돼서 같은 게임을 이어 받음: 추리 기록은 그대로 둔다
        result = null;
        _sfx(Sfx.start);
        log
          ..clear()
          ..add(
            '게임 시작! ${order.length}명이라 ${order.length >= 4 ? 3 : 4}개씩 받았어요.${room?.jokers == true ? ' 조커 2개가 더미에 있어요.' : ''}',
          );
      case Cmd.state:
        final prev = game;
        game = GameView.parse(m);
        if (prev != null && game!.blackLeft + game!.whiteLeft < prev.blackLeft + prev.whiteLeft) _sfx(Sfx.draw);
        _setDeadline(game!.seconds);
        if (game!.turnId != myId || (game!.phase != 'GUESS' && game!.phase != 'CONTINUE')) {
          targetId = null;
          targetIndex = null;
        }
      case Cmd.turn:
        log.add('— ${nameOf(m.i(0))}님 차례 —');
        if (m.i(0) == myId) _sfx(Sfx.turn);
      case Cmd.guessed:
        final ok = m.s(4) == 'OK';
        final said = m.s(3) == 'J' ? '조커' : '${m.i(3)}';
        final text = '${nameOf(m.i(0))} → ${nameOf(m.i(1))}의 ${m.i(2) + 1}번째 타일을 $said(으)로 추리: ${ok ? '맞힘!' : '틀림'}';
        log.add(text);
        _flash(ok ? '${nameOf(m.i(0))}님이 $said을(를) 맞혔어요!' : '${nameOf(m.i(0))}님의 추리가 틀렸어요.');
        _sfx(ok ? Sfx.correct : Sfx.wrong);
        if (ok) _fx(m.i(1), m.i(2));
        targetId = null;
        targetIndex = null;
      case Cmd.placed:
        log.add('${nameOf(m.i(0))}님이 뽑은 타일을 ${m.s(2) == '1' ? '공개해서' : '숨긴 채'} 넣었어요.');
        _sfx(Sfx.place);
        _fx(m.i(0), m.i(1));
      case Cmd.elim:
        log.add('${nameOf(m.i(0))}님의 타일이 모두 공개돼 탈락했어요.');
        _flash('${nameOf(m.i(0))}님 탈락!');
        if (m.i(0) == myId) _sfx(Sfx.lose);
      case Cmd.timeout:
        log.add('${nameOf(m.i(0))}님 시간 초과 (${_phaseName(m.s(1))})');
        chat.add(ChatLine(LineKind.sys, '${nameOf(m.i(0))}님 시간 초과'));
      case Cmd.forfeit:
        log.add('${nameOf(m.i(0))}님 기권: ${m.s(1)}');
        chat.add(ChatLine(LineKind.sys, '${nameOf(m.i(0))}님 기권: ${m.s(1)}'));
      case Cmd.ranking:
        ranking = m.list(0).map(RankRow.parse).toList();
      case Cmd.gameOver:
        result = m.list(0).map((r) => Rank(int.parse(r[0]), int.parse(r[1]), r[2])).toList();
        log.add('게임 끝! 1등은 ${result!.first.name}님');
        _setDeadline(0);
        final mine = result!.where((r) => r.id == myId).firstOrNull;
        _sfx(mine == null || mine.rank == 1 ? Sfx.win : Sfx.lose);
      default:
      // 모르는 메시지는 무시
    }
    notifyListeners();
  }

  void _onClosed(String reason) => _lost(reason);

  /// 미리보기(demo)용: 화면에 '보낼 메시지' 한 줄을 남긴다.
  void note(String text) {
    chat.add(ChatLine(LineKind.outgoing, text));
    notifyListeners();
  }

  /// 미리보기(demo)용: 연결은 두고 화면 상태만 처음으로 되돌린다.
  void resetLocal() {
    final link = _link;
    _reset('');
    _link = link;
  }

  /// 미리보기(demo)용: 연결이 끊겨 다시 연결하는 중인 화면
  void showReconnecting(int tries) {
    reconnecting = true;
    retryCount = tries;
    chat.add(ChatLine(LineKind.error, '서버와 연결이 끊어졌어요. 다시 연결하는 중이에요…'));
    notifyListeners();
  }

  /// 미리보기(demo)용: 연결 없이 시작한다.
  void attach(Link link) => _link = link;

  void _reset(String reason) {
    _heartbeat?.cancel();
    _retryTimer?.cancel();
    reconnecting = false;
    _key = '';
    screen = Screen.connect;
    connecting = false;
    connectError = reason.isEmpty ? null : reason;
    myId = 0;
    room = null;
    game = null;
    result = null;
    order = [];
    users = [];
    rooms = [];
    rankingOpen = false;
    ranking = null;
    chat.clear();
    log.clear();
    _setDeadline(0);
    notifyListeners();
  }

  // 화면에서 쓰는 값

  bool get myTurn => game != null && !game!.over && game!.turnId == myId;

  bool get isHost => room != null && room!.hostId == myId;

  /// 관전 중인지
  bool get watching => room != null && room!.isWatcher(myId);

  /// 관전하다가 참가할 수 있는지: 게임이 끝나 대기 중이고 자리가 남아 있을 때
  bool get canJoin => watching && game == null && room!.members.length < room!.max;

  bool get playing => game != null && result == null && !(game!.over);

  /// 자리에 앉힐 사람들: 게임 중이면 차례 순서, 아니면 방에 들어온 순서
  List<Member> get seatedPlayers => order.isNotEmpty ? order : (room?.members ?? []);

  String nameOf(int id) {
    for (final p in order) {
      if (p.id == id) return p.name;
    }
    for (final p in room?.members ?? const <Member>[]) {
      if (p.id == id) return p.name;
    }
    for (final u in users) {
      if (u.id == id) return u.name;
    }
    return id == myId ? myName : '?';
  }

  /// 나를 0번으로 돌렸을 때 몇 번째 자리인지
  int seatOrderOf(int id) {
    final ps = seatedPlayers;
    final me = ps.indexWhere((p) => p.id == myId);
    final i = ps.indexWhere((p) => p.id == id);
    if (i < 0) return -1;
    return me < 0 ? i : (i - me + ps.length) % ps.length;
  }

  /// 채팅 색 번호: 내 말은 -1, 다른 사람은 자리 순서대로 0(주황) 1(보라) 2(하늘), 방 밖 사람은 3(회색)
  int colorIndexOf(int id) {
    if (id == myId) return -1;
    final order = seatOrderOf(id);
    return order <= 0 ? 3 : order - 1;
  }

  int get secondsLeft {
    final d = _deadline;
    if (d == null) return 0;
    final s = d.difference(DateTime.now()).inMilliseconds;
    return s <= 0 ? 0 : (s / 1000).ceil();
  }

  /// 그 사람의 캐릭터 번호
  int avatarOf(int id) {
    if (id == myId && myId != 0) return myAvatar;
    return _avatars[id] ?? (id * 7) % avatarCount;
  }

  // 내부

  void _setDeadline(int seconds) {
    _ticker?.cancel();
    if (seconds <= 0) {
      _deadline = null;
      return;
    }
    _deadline = DateTime.now().add(Duration(seconds: seconds));
    var lastTick = seconds;
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final left = secondsLeft;
      if (myTurn && left <= 5 && left > 0 && left != lastTick) _sfx(Sfx.tick); // 내 차례 마지막 5초
      lastTick = left;
      notifyListeners();
    });
  }

  Timer? _bannerTimer;

  void _flash(String text) {
    banner = text;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(milliseconds: 2400), () {
      banner = '';
      notifyListeners();
    });
  }

  static String _phaseName(String phase) => switch (phase) {
    'DRAW' => '뽑기 → 무작위로 뽑음',
    'JOKER' => '조커 → 맨 오른쪽에 놓음',
    'GUESS' => '추리 → 틀린 것으로 처리',
    'CONTINUE' => '멈춘 것으로 처리',
    'REVEAL_SELF' => '가장 작은 숨은 타일 공개',
    _ => phase,
  };

  @override
  void dispose() {
    _ticker?.cancel();
    _bannerTimer?.cancel();
    _heartbeat?.cancel();
    _retryTimer?.cancel();
    _link?.close();
    super.dispose();
  }
}
