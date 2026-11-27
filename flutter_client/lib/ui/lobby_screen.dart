import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'side_panel.dart';
import 'theme.dart';

/// 대기실: 왼쪽은 방 목록 표(옛날 게임 포털처럼), 오른쪽은 정보·접속자·채팅
class LobbyScreen extends StatefulWidget {
  final AppState app;
  const LobbyScreen({super.key, required this.app});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  int? _selected; // 고른 방 번호

  AppState get app => widget.app;

  @override
  Widget build(BuildContext context) {
    final rooms = app.rooms;
    final sel = rooms.where((r) => r.id == _selected).firstOrNull;
    return Row(
      children: [
        Expanded(
          child: Container(
            color: Palette.panel,
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('대기실', style: txt(16, bold: true, color: Palette.navy)),
                    const SizedBox(width: 8),
                    Text('- ${app.myName}님 어서 오세요', style: txt(12, color: Palette.inkSoft)),
                    const Spacer(),
                    RetroButton('방 만들기', primary: true, height: 28, onPressed: () => _create(context)),
                    const SizedBox(width: 4),
                    RetroButton(
                      '입장',
                      height: 28,
                      width: 60,
                      onPressed: sel != null && !sel.playing && sel.count < sel.max ? () => _enter(context, sel) : null,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // 방 목록 표
                Container(
                  height: 24,
                  color: Palette.navy,
                  child: Row(
                    children: [
                      _head('번호', 50),
                      Expanded(child: _head('방 제목', null)),
                      _head('인원', 70),
                      _head('상태', 80),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    decoration: insetBox(),
                    child: rooms.isEmpty
                        ? Center(
                            child: Text('열린 방이 없습니다. [방 만들기]를 눌러 보세요.', style: txt(12, color: Palette.inkSoft)),
                          )
                        : ListView.builder(itemCount: rooms.length, itemBuilder: (_, i) => _row(context, rooms[i], i)),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '※ 방을 한 번 누르면 고르고, 두 번 누르면 바로 들어가요. 2·3인은 4개씩, 4인은 3개씩 받아요.',
                  style: txt(11, color: Palette.inkSoft),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 300, child: SidePanel(app: app)),
      ],
    );
  }

  Widget _head(String t, double? w) => SizedBox(
    width: w,
    child: Center(
      child: Text(t, style: txt(12, bold: true, color: Colors.white)),
    ),
  );

  Widget _row(BuildContext context, LobbyRoom r, int i) {
    final on = r.id == _selected;
    final canEnter = !r.playing && r.count < r.max;
    return GestureDetector(
      onTap: () => setState(() => _selected = r.id),
      onDoubleTap: canEnter ? () => _enter(context, r) : null,
      child: Container(
        height: 26,
        color: on ? const Color(0xFFFFE7A8) : (i.isEven ? Colors.white : Palette.panelLight),
        child: Row(
          children: [
            SizedBox(
              width: 50,
              child: Center(child: Text('${r.id}', style: txt(12))),
            ),
            Expanded(
              child: Text(
                r.locked ? '${r.title}  (비밀방)' : r.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: txt(12, bold: on),
              ),
            ),
            SizedBox(
              width: 70,
              child: Center(child: Text('${r.count} / ${r.max}', style: txt(12))),
            ),
            SizedBox(
              width: 80,
              child: Center(
                child: Text(
                  r.playing ? '게임중' : (r.count >= r.max ? '꽉참' : '대기중'),
                  style: txt(12, bold: true, color: r.playing ? Palette.revealed : Palette.mine),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _enter(BuildContext context, LobbyRoom r) async {
    if (!r.locked) {
      app.enterRoom(r.id);
      return;
    }
    final pw = TextEditingController();
    final ok = await _window<bool>(
      context,
      '비밀방 - ${r.title}',
      (c) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text('비밀번호', style: txt(12)),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: pw,
                  autofocus: true,
                  style: txt(12),
                  onSubmitted: (_) => Navigator.pop(c, true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _okCancel(c, '입장'),
        ],
      ),
    );
    if (ok == true) app.enterRoom(r.id, pw.text);
  }

  Future<void> _create(BuildContext context) async {
    final title = TextEditingController(text: '${app.myName}님의 방');
    final pw = TextEditingController();
    var max = 2, time = 30;
    final ok = await _window<bool>(
      context,
      '방 만들기',
      (c) => StatefulBuilder(
        builder: (c, set) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _field(
              '방 제목',
              TextField(
                controller: title,
                maxLength: 20,
                style: txt(12),
                decoration: const InputDecoration(counterText: ''),
              ),
            ),
            const SizedBox(height: 8),
            _field(
              '인원',
              Row(
                children: [
                  for (final n in [2, 3, 4]) _choice('$n인', max == n, () => set(() => max = n)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _field(
              '제한시간',
              Row(
                children: [
                  for (final t in [0, 30, 60]) _choice(t == 0 ? '없음' : '$t초', time == t, () => set(() => time = t)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _field(
              '비밀번호',
              TextField(
                controller: pw,
                maxLength: 10,
                style: txt(12),
                decoration: const InputDecoration(counterText: '', hintText: '없으면 비워 두기'),
              ),
            ),
            const SizedBox(height: 6),
            Text('※ 2·3인은 4개씩, 4인은 3개씩 받아요.', style: txt(11, color: Palette.notice)),
            const SizedBox(height: 10),
            _okCancel(c, '만들기'),
          ],
        ),
      ),
    );
    if (ok == true) app.createRoom(max, time, pw.text, title.text);
  }

  Widget _field(String label, Widget input) => Row(
    children: [
      SizedBox(
        width: 64,
        child: Text(label, style: txt(12, bold: true, color: Palette.navy)),
      ),
      Expanded(child: input),
    ],
  );

  /// 라디오 버튼처럼 하나만 고르는 작은 버튼
  Widget _choice(String label, bool on, VoidCallback tap) => Padding(
    padding: const EdgeInsets.only(right: 4),
    child: GestureDetector(
      onTap: tap,
      child: Container(
        width: 52,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? const Color(0xFFFFD36B) : Colors.white,
          border: bevel(pressed: on),
        ),
        child: Text(label, style: txt(12, bold: on)),
      ),
    ),
  );

  Widget _okCancel(BuildContext c, String ok) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      RetroButton(ok, width: 80, primary: true, onPressed: () => Navigator.pop(c, true)),
      const SizedBox(width: 6),
      RetroButton('취소', width: 80, onPressed: () => Navigator.pop(c, false)),
    ],
  );

  static Future<T?> _window<T>(BuildContext context, String title, Widget Function(BuildContext) body) => showDialog<T>(
    context: context,
    builder: (c) => Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: RetroWindow(title: title, width: 360, child: body(c)),
    ),
  );
}
