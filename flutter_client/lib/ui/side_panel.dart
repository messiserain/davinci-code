// 오른쪽 패널 (참고 화면의 ①정보 ⑤채팅 ⑥시간·버튼 자리)
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'avatar.dart';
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
  bool _showLog = false;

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
      color: Palette.panel,
      child: Column(
        children: [
          _info(),
          const Divider(height: 1, color: Palette.panelLine),
          if (inRoom) _tabs(),
          Expanded(child: _showLog && inRoom ? _logList() : _chatList()),
          const Divider(height: 1, color: Palette.panelLine),
          if (inRoom) _emojiRow(),
          _inputRow(),
          if (app.playing && (app.room?.timeLimit ?? 0) > 0) _timerBar(),
          _buttons(context),
        ],
      ),
    );
  }

  // ① 정보
  Widget _info() {
    final room = app.room;
    if (room == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.people_alt_rounded, size: 18, color: Palette.inkSoft),
                const SizedBox(width: 6),
                Text('접속자 ${app.users.length}명', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 96,
              child: ListView(
                children: [
                  for (final u in app.users)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: InkWell(
                        onTap: u.id == app.myId ? null : () => _whisperTo(u.name),
                        child: Row(
                          children: [
                            Text(u.id == app.myId ? '${u.name} (나)' : u.name),
                            const Spacer(),
                            Text(
                              u.roomId == 0 ? '로비' : '방 #${u.roomId}',
                              style: const TextStyle(color: Palette.inkSoft, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final game = app.game;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '#${room.id}  ${room.title}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 6),
          _infoRow('인원', '${room.members.length} / ${room.max}명'),
          _infoRow('제한시간', room.timeLimit == 0 ? '없음' : '단계당 ${room.timeLimit}초'),
          _infoRow('방장', app.nameOf(room.hostId)),
          if (game != null) _infoRow('남은 더미', '검정 ${game.blackLeft} · 흰색 ${game.whiteLeft}'),
        ],
      ),
    );
  }

  Widget _infoRow(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1.5),
    child: Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(k, style: const TextStyle(color: Palette.inkSoft, fontSize: 13)),
        ),
        Expanded(
          child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );

  Widget _tabs() {
    Widget tab(String label, bool on, VoidCallback tap) => Expanded(
      child: InkWell(
        onTap: tap,
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: on ? Palette.table : Palette.panelLine, width: on ? 3 : 1),
            ),
          ),
          child: Text(label, style: TextStyle(fontWeight: on ? FontWeight.w800 : FontWeight.w500)),
        ),
      ),
    );
    return Row(
      children: [
        tab('채팅', !_showLog, () => setState(() => _showLog = false)),
        tab('추리 기록', _showLog, () => setState(() => _showLog = true)),
      ],
    );
  }

  // ⑤ 채팅 (reverse로 그려서 새 글이 항상 아래에 보인다)
  Widget _chatList() {
    final lines = app.chat;
    if (lines.isEmpty) {
      return const Center(
        child: Text(
          '아직 대화가 없어요.\n"/w 닉네임 내용"으로 귓속말을 보낼 수 있어요.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Palette.inkSoft, fontSize: 13),
        ),
      );
    }
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(10),
      itemCount: lines.length,
      itemBuilder: (_, i) => _line(lines[lines.length - 1 - i]),
    );
  }

  Widget _line(ChatLine l) {
    switch (l.kind) {
      case LineKind.sys:
      case LineKind.error:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: l.kind == LineKind.error ? const Color(0xFFFDECEC) : const Color(0xFFF0F3F6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                l.text,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: l.kind == LineKind.error ? const Color(0xFFC0392B) : Palette.inkSoft,
                ),
              ),
            ),
          ),
        );
      case LineKind.outgoing:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(
            '보낼 메시지: ${l.text}',
            style: const TextStyle(fontFamily: 'Consolas', fontSize: 12, color: Palette.inkSoft),
          ),
        );
      case LineKind.chat:
      case LineKind.whisper:
        final whisper = l.kind == LineKind.whisper;
        final color = Palette.chatColor(app.colorIndexOf(l.senderId));
        final head = whisper ? (l.mine ? '귓속말 → ${l.to}' : '${l.name} → 나 (귓속말)') : (l.mine ? '' : l.name);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: l.mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (head.isNotEmpty)
                Text(
                  head,
                  style: TextStyle(fontSize: 11, color: whisper ? Palette.inkSoft : color, fontWeight: FontWeight.w700),
                ),
              const SizedBox(height: 2),
              Container(
                constraints: const BoxConstraints(maxWidth: 220),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: whisper ? Colors.white : color,
                  borderRadius: BorderRadius.circular(12),
                  border: whisper ? Border.all(color: color, width: 2) : null,
                ),
                child: Text(l.text, style: TextStyle(color: whisper ? Palette.ink : Colors.white)),
              ),
            ],
          ),
        );
    }
  }

  Widget _logList() {
    final lines = app.log;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(10),
      itemCount: lines.length,
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text(lines[lines.length - 1 - i], style: const TextStyle(fontSize: 13)),
      ),
    );
  }

  Widget _emojiRow() => Padding(
    padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (var i = 0; i < emojiIcons.length; i++)
          Tooltip(
            message: emojiIcons[i].$2,
            child: IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => app.sendEmoji(i),
              icon: Icon(emojiIcons[i].$1, color: Palette.others[i % 3]),
            ),
          ),
      ],
    ),
  );

  Widget _inputRow() => Padding(
    padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _input,
            focusNode: _focus,
            maxLength: 200,
            decoration: const InputDecoration(
              hintText: '메시지를 입력하세요',
              counterText: '',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _send(),
          ),
        ),
        IconButton(
          onPressed: _send,
          icon: const Icon(Icons.send_rounded, color: Palette.table),
        ),
      ],
    ),
  );

  // ⑥ 남은 시간
  Widget _timerBar() {
    final total = app.room!.timeLimit;
    final left = app.secondsLeft;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
      child: Row(
        children: [
          const Text(
            'TIME',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Palette.inkSoft),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : left / total,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              color: left <= 5 ? const Color(0xFFE05555) : Palette.table,
              backgroundColor: Palette.panelLine,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 30, child: Text('$left초', style: const TextStyle(fontSize: 12))),
        ],
      ),
    );
  }

  Widget _buttons(BuildContext context) {
    final inRoom = app.room != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: Icon(inRoom ? Icons.logout_rounded : Icons.power_settings_new_rounded, size: 18),
              label: Text(inRoom ? (app.playing ? '나가기 (기권)' : '방 나가기') : '접속 끊기'),
              onPressed: () async {
                if (!inRoom) {
                  app.disconnect();
                } else if (!app.playing) {
                  app.leaveRoom();
                } else if (await _confirm(context, '게임 중에 나가면 기권으로 처리돼요. 나갈까요?')) {
                  app.leaveRoom();
                }
              },
            ),
          ),
        ],
      ),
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
      builder: (c) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('나가기')),
        ],
      ),
    );
    return ok ?? false;
  }
}
