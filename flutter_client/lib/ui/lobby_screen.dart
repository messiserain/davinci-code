import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'side_panel.dart';
import 'theme.dart';

/// 대기실: 왼쪽은 방 목록, 오른쪽은 접속자와 로비 채팅
class LobbyScreen extends StatelessWidget {
  final AppState app;
  const LobbyScreen({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('방 목록', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    const SizedBox(width: 10),
                    Text('${app.rooms.length}개', style: const TextStyle(color: Palette.inkSoft)),
                    const Spacer(),
                    Text('${app.myName}님, 반가워요!', style: const TextStyle(color: Palette.inkSoft)),
                    const SizedBox(width: 14),
                    FilledButton.icon(
                      onPressed: () => _create(context),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('방 만들기'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Expanded(
                  child: app.rooms.isEmpty
                      ? const Center(
                          child: Text('아직 방이 없어요. 방을 만들어 친구를 기다려 보세요.', style: TextStyle(color: Palette.inkSoft)),
                        )
                      : SingleChildScrollView(
                          child: Wrap(
                            spacing: 14,
                            runSpacing: 14,
                            children: [
                              for (final r in app.rooms) _RoomCard(room: r, onEnter: () => _enter(context, r)),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 320, child: SidePanel(app: app)),
      ],
    );
  }

  Future<void> _enter(BuildContext context, LobbyRoom r) async {
    if (!r.locked) {
      app.enterRoom(r.id);
      return;
    }
    final pw = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('#${r.id} ${r.title}'),
        content: TextField(
          controller: pw,
          autofocus: true,
          decoration: const InputDecoration(labelText: '비밀번호'),
          onSubmitted: (_) => Navigator.pop(c, true),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('입장')),
        ],
      ),
    );
    if (ok == true) app.enterRoom(r.id, pw.text);
  }

  Future<void> _create(BuildContext context) async {
    final title = TextEditingController(text: '${app.myName}님의 방');
    final pw = TextEditingController();
    var max = 2, time = 30;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('방 만들기'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: title,
                  maxLength: 20,
                  decoration: const InputDecoration(labelText: '방 제목'),
                ),
                const SizedBox(height: 8),
                const Text('인원 (2·3인은 4개씩, 4인은 3개씩 받아요)'),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 2, label: Text('2인')),
                    ButtonSegment(value: 3, label: Text('3인')),
                    ButtonSegment(value: 4, label: Text('4인')),
                  ],
                  selected: {max},
                  onSelectionChanged: (s) => set(() => max = s.first),
                ),
                const SizedBox(height: 12),
                const Text('단계당 제한시간'),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('없음')),
                    ButtonSegment(value: 30, label: Text('30초')),
                    ButtonSegment(value: 60, label: Text('60초')),
                  ],
                  selected: {time},
                  onSelectionChanged: (s) => set(() => time = s.first),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pw,
                  maxLength: 10,
                  decoration: const InputDecoration(labelText: '비밀번호 (없으면 비워 두기)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('취소')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('만들기')),
          ],
        ),
      ),
    );
    if (ok == true) app.createRoom(max, time, pw.text, title.text);
  }
}

class _RoomCard extends StatelessWidget {
  final LobbyRoom room;
  final VoidCallback onEnter;
  const _RoomCard({required this.room, required this.onEnter});

  @override
  Widget build(BuildContext context) {
    final full = room.count >= room.max;
    final canEnter = !room.playing && !full;
    return Container(
      width: 250,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Palette.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Palette.panelLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: Palette.table, borderRadius: BorderRadius.circular(8)),
                child: Text(
                  '#${room.id}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  room.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              if (room.locked) const Icon(Icons.lock_rounded, size: 16, color: Palette.inkSoft),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < room.max; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Icon(
                    i < room.count ? Icons.person_rounded : Icons.person_outline_rounded,
                    size: 20,
                    color: i < room.count ? Palette.table : Palette.panelLine,
                  ),
                ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${room.count} / ${room.max}명',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Palette.inkSoft),
                ),
              ),
              Text(
                room.playing ? '게임 중' : (full ? '꽉 참' : '대기 중'),
                style: TextStyle(
                  color: room.playing ? const Color(0xFFE0613F) : Palette.mine,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: canEnter ? onEnter : null, child: Text(canEnter ? '입장' : '입장할 수 없어요')),
          ),
        ],
      ),
    );
  }
}
