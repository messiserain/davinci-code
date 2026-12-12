import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'side_panel.dart';
import 'theme.dart';

/// 대기실: 왼쪽은 방 목록 표, 오른쪽은 정보·접속자·채팅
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
          child: Stack(
            children: [
              Positioned.fill(child: _roomList(context, rooms, sel)),
              if (app.rankingOpen) Positioned.fill(child: _RankingWindow(app: app)),
            ],
          ),
        ),
        SizedBox(width: 300, child: SidePanel(app: app)),
      ],
    );
  }

  Widget _roomList(BuildContext context, List<LobbyRoom> rooms, LobbyRoom? sel) => Container(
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
            const SizedBox(width: 4),
            RetroButton(
              '관전',
              key: const ValueKey('watch'),
              height: 28,
              width: 60,
              onPressed: sel != null ? () => _enter(context, sel, watch: true) : null,
            ),
            const SizedBox(width: 4),
            RetroButton('랭킹', key: const ValueKey('ranking'), height: 28, width: 60, onPressed: app.openRanking),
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
          '※ 방을 한 번 누르면 고르고, 두 번 누르면 바로 들어가요. 게임 중이거나 꽉 찬 방은 [관전]으로 볼 수 있어요.',
          style: txt(11, color: Palette.inkSoft),
        ),
        Text('※ 2·3인은 4개씩, 4인은 3개씩 받아요. [랭킹]에서 지금까지의 승패를 볼 수 있어요.', style: txt(11, color: Palette.inkSoft)),
      ],
    ),
  );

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
      onDoubleTap: () => _enter(context, r, watch: !canEnter),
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
                '${r.title}${r.locked ? '  (비밀방)' : ''}${r.jokers ? '  [조커]' : ''}',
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

  /// 입장 또는 관전 (watch). 비밀방이면 비밀번호를 먼저 묻는다.
  Future<void> _enter(BuildContext context, LobbyRoom r, {bool watch = false}) async {
    void go([String pw = '']) => watch ? app.watchRoom(r.id, pw) : app.enterRoom(r.id, pw);
    if (!r.locked) {
      go();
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
          _okCancel(c, watch ? '관전' : '입장'),
        ],
      ),
    );
    if (ok == true) go(pw.text);
  }

  Future<void> _create(BuildContext context) async {
    final title = TextEditingController(text: '${app.myName}님의 방');
    final pw = TextEditingController();
    var max = 2, time = 30;
    var jokers = false;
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
              '조커',
              Row(
                children: [
                  _choice('넣기', jokers, () => set(() => jokers = true)),
                  _choice('빼기', !jokers, () => set(() => jokers = false)),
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
            Text('※ 2·3인은 4개씩, 4인은 3개씩 받아요. 조커를 넣으면 더미에 2개가 섞여요.', style: txt(11, color: Palette.notice)),
            const SizedBox(height: 10),
            _okCancel(c, '만들기'),
          ],
        ),
      ),
    );
    if (ok == true) app.createRoom(max, time, pw.text, title.text, jokers);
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

/// 랭킹 창: 서버가 보낸 RANKING을 표로 그린다. 내 줄은 노랗게.
class _RankingWindow extends StatelessWidget {
  final AppState app;
  const _RankingWindow({required this.app});

  static const _w = [44.0, null, 44.0, 44.0, 56.0]; // 순위, 닉네임, 승, 패, 승률

  @override
  Widget build(BuildContext context) {
    final rows = app.ranking;
    Widget body;
    if (rows == null) {
      body = Padding(
        padding: const EdgeInsets.all(16),
        child: Text('랭킹을 받아 오는 중이에요…', style: txt(12, color: Palette.inkSoft)),
      );
    } else if (rows.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.all(16),
        child: Text('아직 끝난 게임이 없어요. 한 판 하고 오세요!', style: txt(12, color: Palette.inkSoft)),
      );
    } else {
      body = ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 330),
        child: SingleChildScrollView(child: Column(children: [for (var i = 0; i < rows.length; i++) _row(rows[i], i)])),
      );
    }
    return Container(
      color: const Color(0x55000000),
      alignment: Alignment.center,
      child: RetroWindow(
        title: '랭킹 (승이 많은 순)',
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 24,
              color: Palette.navy,
              child: Row(
                children: [
                  for (final (i, t) in const ['순위', '닉네임', '승', '패', '승률'].indexed) _cell(t, _w[i], head: true),
                ],
              ),
            ),
            Container(decoration: insetBox(), child: body),
            const SizedBox(height: 6),
            Text('※ 이기면 승, 지거나 기권하면 패. 서버를 껐다 켜도 남아요.', style: txt(11, color: Palette.notice)),
            const SizedBox(height: 10),
            RetroButton(
              '닫기',
              key: const ValueKey('ranking-close'),
              width: 80,
              primary: true,
              onPressed: app.closeRanking,
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(RankRow r, int i) {
    final mine = r.name == app.myName;
    final values = ['${r.rank}', mine ? '${r.name} (나)' : r.name, '${r.wins}', '${r.losses}', '${r.rate}%'];
    return Container(
      height: 24,
      color: mine ? const Color(0xFFFFE7A8) : (i.isEven ? Colors.white : Palette.panelLight),
      child: Row(
        children: [
          for (var k = 0; k < values.length; k++)
            _cell(
              values[k],
              _w[k],
              bold: mine || (k == 0 && r.rank <= 3),
              color: k == 0 && r.rank == 1 ? Palette.revealed : null,
            ),
        ],
      ),
    );
  }

  Widget _cell(String t, double? w, {bool head = false, bool bold = false, Color? color}) {
    final text = Text(
      t,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: txt(12, bold: head || bold, color: head ? Colors.white : (color ?? Palette.ink)),
    );
    final child = Center(child: text);
    return w == null ? Expanded(child: child) : SizedBox(width: w, child: child);
  }
}
