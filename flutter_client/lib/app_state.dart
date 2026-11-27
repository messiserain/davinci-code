// 클라이언트의 상태와 동작을 한곳에 모은 것.
// 서버에서 받은 메시지를 읽어 상태를 바꾸고(onLine), 화면의 버튼은 여기 있는 함수를 불러 메시지를 보낸다.
// 화면(ui/)은 이 상태를 그리기만 한다. 판정은 모두 서버가 한다.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'protocol/models.dart';
import 'protocol/proto.dart';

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

class AppState extends ChangeNotifier {
  AppState(this._connector);

  final Connector _connector;
  Link? _link;

  Screen screen = Screen.connect;
  bool connecting = false;
  String? connectError;

  int myId = 0;
  String myName = '';
  int myAvatar = 0; // 내 캐릭터 (접속 전에도 고를 수 있다)
  final Map<int, int> _avatars = {}; // 사람마다 캐릭터 (나간 사람도 기억해서 결과 창에 쓴다)
  List<UserEntry> users = [];
  List<LobbyRoom> rooms = [];
  RoomInfo? room;
  List<Member> order = []; // 게임의 차례 순서 (GAMESTART)
  GameView? game;
  List<Rank>? result; // GAMEOVER를 받으면 결과 창을 띄운다
  final List<ChatLine> chat = [];
  final List<String> log = []; // 추리 기록
  String banner = ''; // 게임판 가운데에 잠깐 보여 줄 소식 (맞힘·틀림 등)

  int? targetId; // 내가 고른 상대 타일
  int? targetIndex;

  DateTime? _deadline;
  Timer? _ticker;

  // ================================================================ 보내기

  Future<void> connect(String host, int port, String name) async {
    final n = clean(name, 10);
    if (n.length < 2) {
      connectError = '닉네임은 2~10글자로 정해 주세요.';
      notifyListeners();
      return;
    }
    connecting = true;
    connectError = null;
    notifyListeners();
    try {
      _link = await _connector(host, port, onLine, _onClosed);
      _link!.send(encode(Cmd.hello, [n, myAvatar]));
    } catch (e) {
      connecting = false;
      connectError = '서버에 접속할 수 없어요. 주소와 포트를 확인해 주세요.';
      notifyListeners();
    }
  }

  void _send(String line) => _link?.send(line);

  void createRoom(int max, int timeLimit, String password, String title) =>
      _send(encode(Cmd.create, [max, timeLimit, clean(password, 10), clean(title, 20)]));

  void enterRoom(int roomId, [String password = '']) => _send(encode(Cmd.enter, [roomId, clean(password, 10)]));

  void setReady(bool on) => _send(encode(Cmd.ready, [on ? 1 : 0]));

  void startGame() => _send(encode(Cmd.start));

  void leaveRoom() => _send(encode(Cmd.leave));

  void draw(bool black) => _send(encode(Cmd.draw, [black ? 'B' : 'W']));

  void stop() => _send(encode(Cmd.stop));

  void revealMine(int index) => _send(encode(Cmd.reveal, [index]));

  /// 캐릭터 바꾸기. 접속 전이면 내 선택만 바꾸고, 접속 중이면 서버에 알린다 (서버가 모두에게 USERS를 다시 보낸다).
  void changeAvatar(int avatar) {
    if (avatar < 0 || avatar >= avatarCount) return;
    myAvatar = avatar;
    if (myId != 0) _send(encode(Cmd.avatar, [avatar]));
    notifyListeners();
  }

  /// 상대의 숨은 타일을 고른다 (다시 누르면 취소). 숫자 버튼을 누르면 이 타일로 추리한다.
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

  void guess(int number) {
    if (targetId == null || targetIndex == null) return;
    _send(encode(Cmd.guess, [targetId, targetIndex, number]));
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

  // ================================================================ 받기

  void onLine(String line) {
    final m = Msg.parse(line);
    switch (m.cmd) {
      case Cmd.welcome:
        myId = m.i(0);
        myName = m.s(1);
        myAvatar = m.i(2, myAvatar);
        connecting = false;
        screen = Screen.lobby;
        chat.clear();
      case Cmd.error:
        if (myId == 0) {
          // 닉네임 등록 전에 거절됨 → 접속 창에 이유를 보여 준다
          connectError = m.s(1);
          connecting = false;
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
      case Cmd.whisper:
        chat.add(ChatLine(LineKind.whisper, m.s(3), senderId: m.i(0), name: m.s(1), to: m.s(2), mine: m.i(0) == myId));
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
        order = m.list(0).map((r) => Member(int.parse(r[0]), r[1], false)).toList();
        result = null;
        log
          ..clear()
          ..add('게임 시작! ${order.length}명이라 ${order.length >= 4 ? 3 : 4}개씩 받았어요.');
      case Cmd.state:
        game = GameView.parse(m);
        _setDeadline(game!.seconds);
        if (game!.turnId != myId || (game!.phase != 'GUESS' && game!.phase != 'CONTINUE')) {
          targetId = null;
          targetIndex = null;
        }
      case Cmd.turn:
        log.add('— ${nameOf(m.i(0))}님 차례 —');
      case Cmd.guessed:
        final ok = m.s(4) == 'OK';
        final text =
            '${nameOf(m.i(0))} → ${nameOf(m.i(1))}의 작은 쪽에서 ${m.i(2) + 1}번째 타일을 ${m.i(3)}(으)로 추리: ${ok ? '맞힘!' : '틀림'}';
        log.add(text);
        _flash(ok ? '${nameOf(m.i(0))}님이 ${m.i(3)}을(를) 맞혔어요!' : '${nameOf(m.i(0))}님의 추리가 틀렸어요.');
        targetId = null;
        targetIndex = null;
      case Cmd.placed:
        log.add('${nameOf(m.i(0))}님이 뽑은 타일을 ${m.s(2) == '1' ? '공개해서' : '숨긴 채'} 넣었어요.');
      case Cmd.elim:
        log.add('${nameOf(m.i(0))}님의 타일이 모두 공개돼 탈락했어요.');
        _flash('${nameOf(m.i(0))}님 탈락!');
      case Cmd.timeout:
        log.add('${nameOf(m.i(0))}님 시간 초과 (${_phaseName(m.s(1))})');
        chat.add(ChatLine(LineKind.sys, '${nameOf(m.i(0))}님 시간 초과'));
      case Cmd.forfeit:
        log.add('${nameOf(m.i(0))}님 기권: ${m.s(1)}');
        chat.add(ChatLine(LineKind.sys, '${nameOf(m.i(0))}님 기권: ${m.s(1)}'));
      case Cmd.gameOver:
        result = m.list(0).map((r) => Rank(int.parse(r[0]), int.parse(r[1]), r[2])).toList();
        log.add('게임 끝! 1등은 ${result!.first.name}님');
        _setDeadline(0);
      default:
      // 모르는 메시지는 무시 (서버가 새 기능을 더해도 멈추지 않게)
    }
    notifyListeners();
  }

  void _onClosed(String reason) => _reset(reason);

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

  /// 미리보기(demo)용: 연결 없이 시작한다.
  void attach(Link link) => _link = link;

  void _reset(String reason) {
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
    chat.clear();
    log.clear();
    _setDeadline(0);
    notifyListeners();
  }

  // ================================================================ 화면에서 쓰는 값

  bool get myTurn => game != null && !game!.over && game!.turnId == myId;

  bool get isHost => room != null && room!.hostId == myId;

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

  /// 나를 0번으로 돌렸을 때 몇 번째 자리인지 (아바타 색과 채팅 색을 맞추는 데 쓴다)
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

  /// 그 사람의 캐릭터 번호 (USERS로 받은 것. 모르면 ID로 아무거나)
  int avatarOf(int id) {
    if (id == myId && myId != 0) return myAvatar;
    return _avatars[id] ?? (id * 7) % avatarCount;
  }

  // ================================================================ 내부

  void _setDeadline(int seconds) {
    _ticker?.cancel();
    if (seconds <= 0) {
      _deadline = null;
      return;
    }
    _deadline = DateTime.now().add(Duration(seconds: seconds));
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => notifyListeners());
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
    'GUESS' => '추리 → 틀린 것으로 처리',
    'CONTINUE' => '멈춘 것으로 처리',
    'REVEAL_SELF' => '가장 작은 숨은 타일 공개',
    _ => phase,
  };

  @override
  void dispose() {
    _ticker?.cancel();
    _bannerTimer?.cancel();
    _link?.close();
    super.dispose();
  }
}
