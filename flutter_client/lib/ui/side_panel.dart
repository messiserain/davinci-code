// 오른쪽 패널
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'characters.dart';
import 'portrait.dart';
import 'profile.dart';
import 'theme.dart';

class SidePanel extends StatefulWidget {
  final AppState app;
  const SidePanel({super.key, required this.app});

  @override
  State<SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends State<SidePanel> {
  final _input = TextEditingController();
  final _focus = FocusNode();

  AppState get app => widget.app;

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    app.sendChat(_input.text);
    _input.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final inRoom = app.room != null;
    return Container(
      decoration: const BoxDecoration(
        color: Palette.panel,
        border: Border(left: BorderSide(color: Palette.frame, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _logoBar(),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: SizedBox(height: 118, child: inRoom ? _info() : _myProfile(context)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: SizedBox(height: inRoom ? 118 : 150, child: inRoom ? _logBox() : _usersBox()),
          ),
          Expanded(
            child: Padding(padding: const EdgeInsets.fromLTRB(6, 6, 6, 0), child: _chatBox()),
          ),
          _timeRow(),
          _inputRow(),
          _buttons(context),
        ],
      ),
    );
  }

  Widget _logoBar() => Container(
    height: 54,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Palette.navyLight, Palette.navy],
      ),
    ),
    child: Row(
      children: [
        const Logo(size: 26),
        const Spacer(),
        RetroButton(
          app.soundOn ? '소리 켬' : '소리 끔',
          key: const ValueKey('sound'),
          width: 64,
          height: 22,
          fontSize: 11,
          onPressed: app.toggleSound,
        ),
      ],
    ),
  );

  /// 대기실의 내 프로필: 얼굴을 누르면 캐릭터 선택 창
  Widget _myProfile(BuildContext context) {
    final c = characterOf(app.myAvatar);
    return RetroBox(
      title: '내 프로필',
      color: Palette.infoBox,
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Row(
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              key: const ValueKey('my-profile'),
              onTap: () => showCharacterPicker(context, app),
              child: PortraitFrame(avatar: app.myAvatar, size: 70, color: Palette.seats[0], editable: true),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(app.myName, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(14, bold: true)),
                Text('캐릭터: ${c.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(11.5, color: Palette.navy)),
                Text(
                  '접속 ${app.users.length}명 · 방 ${app.rooms.length}개',
                  maxLines: 1,
                  style: txt(11, color: Palette.inkSoft),
                ),
                RetroButton('캐릭터 바꾸기', height: 22, fontSize: 11, onPressed: () => showCharacterPicker(context, app)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 정보창
  Widget _info() {
    final room = app.room!;
    final game = app.game;
    final rows = <(String, String)>[];
    {
      rows
        ..add(('방 번호', '${room.id}번방'))
        ..add(('방 제목', room.title))
        ..add((
          '인원',
          '${room.members.length} / ${room.max}명${room.watchers.isEmpty ? '' : ' · 관전 ${room.watchers.length}'}',
        ))
        ..add(('규칙', '${room.timeLimit == 0 ? '시간 제한 없음' : '${room.timeLimit}초'} · ${room.jokers ? '조커 있음' : '조커 없음'}'));
      if (game != null) {
        rows.add(('남은 더미', '검정 ${game.blackLeft} · 흰색 ${game.whiteLeft}'));
      } else {
        rows.add(('방장', app.nameOf(room.hostId)));
      }
    }
    return RetroBox(
      title: '정보창',
      color: Palette.infoBox,
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (final r in rows)
            Row(
              children: [
                SizedBox(
                  width: 62,
                  child: Text(r.$1, style: txt(12, color: Palette.navy)),
                ),
                Text(': ', style: txt(12)),
                Expanded(
                  child: Text(r.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(12, bold: true)),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _logBox() {
    final lines = app.log;
    return RetroBox(
      title: '추리 기록',
      color: Palette.panelLight,
      padding: const EdgeInsets.fromLTRB(6, 2, 4, 2),
      child: ListView.builder(
        reverse: true,
        itemCount: lines.length,
        itemBuilder: (_, i) => Text(lines[lines.length - 1 - i], style: txt(11, color: Palette.inkSoft)),
      ),
    );
  }

  Widget _usersBox() => RetroBox(
    title: '접속자 목록',
    color: Palette.panelLight,
    padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
    child: ListView(
      children: [
        for (final u in app.users)
          InkWell(
            onTap: u.id == app.myId ? null : () => _whisperTo(u.name),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.5),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: Portrait(u.avatar, size: 18, zoom: 1.4),
                  ),
                  const SizedBox(width: 5),
                  Text(u.id == app.myId ? '${u.name}(나)' : u.name, style: txt(12)),
                  const Spacer(),
                  Text(u.roomId == 0 ? '대기실' : '${u.roomId}번방', style: txt(11, color: Palette.inkSoft)),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  // 채팅: 말풍선 없이 한 줄씩
  Widget _chatBox() {
    final lines = app.chat;
    return Container(
      decoration: insetBox(),
      padding: const EdgeInsets.fromLTRB(5, 3, 3, 3),
      child: lines.isEmpty
          ? Align(
              alignment: Alignment.topLeft,
              child: Text('## 귓속말은 "/w 닉네임 내용" ##', style: txt(12, color: Palette.notice)),
            )
          : ListView.builder(
              reverse: true,
              itemCount: lines.length,
              itemBuilder: (_, i) =>
                  Padding(padding: const EdgeInsets.symmetric(vertical: 1), child: _line(lines[lines.length - 1 - i])),
            ),
    );
  }

  Widget _line(ChatLine l) {
    switch (l.kind) {
      case LineKind.sys:
        return Text('## ${l.text} ##', style: txt(12, color: Palette.notice));
      case LineKind.error:
        return Text('[알림] ${l.text}', style: txt(12, color: Palette.revealed));
      case LineKind.outgoing:
        return Text('[보낼 메시지] ${l.text}', style: txt(11, color: Palette.inkSoft));
      case LineKind.chat:
        final color = Palette.chatColor(app.colorIndexOf(l.senderId));
        return Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: l.name,
                style: txt(12, bold: true, color: color),
              ),
              TextSpan(
                text: ' : ${l.text}',
                style: txt(12, color: l.mine ? Palette.mine : Palette.ink),
              ),
            ],
          ),
        );
      case LineKind.whisper:
        final head = l.mine ? '[귓속말] 나 → ${l.to}' : '[귓속말] ${l.name} → 나';
        return Text('$head : ${l.text}', style: txt(12, color: const Color(0xFF8E3FB0)));
    }
  }

  // 남은 시간
  Widget _timeRow() {
    final total = app.room?.timeLimit ?? 0;
    final left = app.playing ? app.secondsLeft : 0;
    final ratio = total == 0 ? 0.0 : (left / total).clamp(0.0, 1.0);
    const cells = 20;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
      child: Row(
        children: [
          Text('TIME', style: txt(12, bold: true, color: Palette.navy)),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              height: 12,
              padding: const EdgeInsets.all(1.5),
              decoration: insetBox(color: const Color(0xFF14273F)),
              child: Row(
                children: [
                  for (var i = 0; i < cells; i++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.only(right: 1),
                        color: i < (ratio * cells).ceil()
                            ? (left <= 5 ? Palette.revealed : const Color(0xFF3F8EE0))
                            : const Color(0xFF26405F),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 30,
            child: Text(total == 0 || !app.playing ? '-' : '$left초', style: txt(11, color: Palette.inkSoft)),
          ),
        ],
      ),
    );
  }

  Widget _inputRow() => Padding(
    padding: const EdgeInsets.fromLTRB(6, 5, 6, 0),
    child: Row(
      children: [
        Text('내 이야기', style: txt(12, bold: true, color: Palette.navy)),
        const SizedBox(width: 5),
        Expanded(
          child: SizedBox(
            height: 26,
            child: TextField(
              controller: _input,
              focusNode: _focus,
              maxLength: 200,
              style: txt(12),
              decoration: const InputDecoration(counterText: '', hintText: '채팅 입력'),
              onSubmitted: (_) => _send(),
            ),
          ),
        ),
        const SizedBox(width: 4),
        RetroButton('보내기', height: 26, onPressed: _send),
      ],
    ),
  );

  Widget _buttons(BuildContext context) {
    final room = app.room;
    final List<Widget> buttons;
    if (room == null) {
      buttons = [Expanded(child: RetroButton('접속 끊기', height: 30, onPressed: app.disconnect))];
    } else if (app.watching) {
      buttons = [
        if (app.canJoin) ...[
          Expanded(child: RetroButton('참가하기', height: 30, primary: true, onPressed: app.joinGame)),
          const SizedBox(width: 4),
        ],
        Expanded(child: RetroButton('관전 그만', height: 30, onPressed: app.leaveRoom)),
      ];
    } else {
      final me = room.member(app.myId);
      final waiting = app.game == null;
      final ready = me?.ready ?? false;
      buttons = [
        if (waiting && app.isHost)
          Expanded(child: RetroButton('시작', height: 30, primary: true, onPressed: app.startGame)),
        if (waiting && !app.isHost)
          Expanded(child: RetroButton(ready ? '준비 취소' : '준비', height: 30, onPressed: () => app.setReady(!ready))),
        if (waiting) const SizedBox(width: 4),
        Expanded(
          child: RetroButton(
            app.playing ? '나가기 (기권)' : '방 나가기',
            height: 30,
            onPressed: () async {
              if (!app.playing) {
                app.leaveRoom();
              } else if (await _confirm(context, '게임 중에 나가면 기권으로 처리됩니다. 나갈까요?')) {
                app.leaveRoom();
              }
            },
          ),
        ),
      ];
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
      child: Row(children: buttons),
    );
  }

  void _whisperTo(String name) {
    _input.text = '/w $name ';
    _input.selection = TextSelection.collapsed(offset: _input.text.length);
    _focus.requestFocus();
  }

  static Future<bool> _confirm(BuildContext context, String text) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: RetroWindow(
          title: '알림',
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, style: txt(12)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  RetroButton('나가기', width: 80, primary: true, onPressed: () => Navigator.pop(c, true)),
                  const SizedBox(width: 6),
                  RetroButton('취소', width: 80, onPressed: () => Navigator.pop(c, false)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return ok ?? false;
  }
}
