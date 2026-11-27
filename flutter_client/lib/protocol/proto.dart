// 서버와 주고받는 메시지 형식. 서버의 davinci.common.Proto / Msg와 같은 규칙이다.
//
// 메시지 하나 = 명령어 ⇥ 값1 ⇥ 값2 …  (⇥ = 탭)
// 목록 값은 항목을 RS(\u001E), 항목 안의 값을 US(\u001F)로 나눈다.
// 자세한 표는 docs/PROTOCOL.md에 있다.

const String fs = '\t';
const String rs = '\u001E';
const String us = '\u001F';

/// 고를 수 있는 캐릭터 수 (서버 Proto.AVATARS, ui/characters.dart 목록과 같아야 한다)
const int avatarCount = 24;

class Cmd {
  // 접속과 채팅
  static const hello = 'HELLO';
  static const welcome = 'WELCOME';
  static const error = 'ERROR';
  static const users = 'USERS';
  static const sys = 'SYS';
  static const chat = 'CHAT';
  static const whisper = 'WHISPER';
  static const avatar = 'AVATAR';
  // 대기실과 방
  static const lobby = 'LOBBY';
  static const create = 'CREATE';
  static const enter = 'ENTER';
  static const room = 'ROOM';
  static const ready = 'READY';
  static const start = 'START';
  static const leave = 'LEAVE';
  static const left = 'LEFT';
  // 게임
  static const gameStart = 'GAMESTART';
  static const state = 'STATE';
  static const turn = 'TURN';
  static const draw = 'DRAW';
  static const guess = 'GUESS';
  static const guessed = 'GUESSED';
  static const stop = 'STOP';
  static const reveal = 'REVEAL';
  static const placed = 'PLACED';
  static const elim = 'ELIM';
  static const timeout = 'TIMEOUT';
  static const forfeit = 'FORFEIT';
  static const gameOver = 'GAMEOVER';
}

/// 명령어와 값들을 탭으로 이어 한 줄로 만든다.
String encode(String cmd, [List<Object?> fields = const []]) {
  final sb = StringBuffer(cmd);
  for (final f in fields) {
    sb
      ..write(fs)
      ..write(f ?? '');
  }
  return sb.toString();
}

/// 사용자가 쓴 글자에서 제어 문자(탭·줄바꿈·구분자)를 공백으로 바꾸고 길이를 자른다.
String clean(String s, int maxLen) {
  final buf = StringBuffer();
  for (final c in s.codeUnits) {
    buf.writeCharCode(c < 0x20 || c == 0x7F ? 0x20 : c);
  }
  var r = buf.toString().trim();
  if (r.length > maxLen) r = r.substring(0, maxLen).trim();
  return r;
}

/// 로그에 보기 좋게: 탭은 ⇥, 목록 구분자는 │ 와 , 로 바꾼다.
String pretty(String line) => line.replaceAll(fs, '⇥').replaceAll(rs, '│').replaceAll(us, ',');

/// 받은 한 줄을 명령어와 값들로 나눈 것. 값이 없거나 숫자가 아니어도 기본값을 돌려준다.
class Msg {
  final String cmd;
  final List<String> fields;

  Msg(this.cmd, this.fields);

  factory Msg.parse(String line) {
    final parts = line.split(fs); // Dart의 split은 끝의 빈 값도 남긴다 (Java의 split(fs, -1)과 같음)
    return Msg(parts.first.trim().toUpperCase(), parts.sublist(1));
  }

  String s(int i) => i < fields.length ? fields[i] : '';

  int i(int i, [int def = 0]) => int.tryParse(s(i).trim()) ?? def;

  /// i번째 값을 목록으로 읽는다: 항목마다 값 목록
  List<List<String>> list(int i) {
    final v = s(i);
    if (v.isEmpty) return [];
    return v.split(rs).map((r) => r.split(us)).toList();
  }
}
