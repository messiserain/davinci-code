import 'package:flutter/material.dart';

import '../app_state.dart';
import 'avatar.dart';
import 'side_panel.dart';
import 'table/table_view.dart';
import 'theme.dart';

/// 방 화면 (대기와 게임을 한 화면에서): 왼쪽 게임판, 오른쪽 정보·채팅·버튼. 게임이 끝나면 결과 창.
class RoomScreen extends StatelessWidget {
  final AppState app;
  const RoomScreen({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Stack(
              children: [
                Positioned.fill(child: TableView(app: app)),
                if (app.result != null) Positioned.fill(child: _Result(app: app)),
              ],
            ),
          ),
        ),
        SizedBox(width: 320, child: SidePanel(app: app)),
      ],
    );
  }
}

class _Result extends StatelessWidget {
  final AppState app;
  const _Result({required this.app});

  @override
  Widget build(BuildContext context) {
    final ranks = app.result!;
    final iWon = ranks.isNotEmpty && ranks.first.id == app.myId;
    return Container(
      decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(18)),
      alignment: Alignment.center,
      child: Container(
        width: 340,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: Palette.panel, borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(iWon ? Icons.emoji_events_rounded : Icons.flag_rounded, size: 46, color: Palette.revealed),
            const SizedBox(height: 6),
            Text(iWon ? '이겼어요!' : '게임 끝', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            for (final r in ranks)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${r.rank}등',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: r.rank == 1 ? Palette.revealed : Palette.inkSoft,
                        ),
                      ),
                    ),
                    Avatar(color: Palette.seats[app.seatOrderOf(r.id).clamp(0, 3)], size: 26),
                    const SizedBox(width: 8),
                    Text(r.id == app.myId ? '${r.name} (나)' : r.name, style: const TextStyle(fontSize: 16)),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(onPressed: app.closeResult, child: const Text('확인 (대기실로)')),
          ],
        ),
      ),
    );
  }
}
