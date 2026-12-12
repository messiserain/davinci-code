import 'package:flutter/material.dart';

import '../app_state.dart';
import 'profile.dart';
import 'side_panel.dart';
import 'table/table_view.dart';
import 'theme.dart';

/// 방 화면: 왼쪽 게임판, 오른쪽 정보·채팅·버튼. 게임이 끝나면 결과 창.
class RoomScreen extends StatelessWidget {
  final AppState app;
  const RoomScreen({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: TableView(app: app)),
              if (app.result != null) Positioned.fill(child: _Result(app: app)),
            ],
          ),
        ),
        SizedBox(width: 300, child: SidePanel(app: app)),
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
      color: const Color(0x55000000),
      alignment: Alignment.center,
      child: PopIn(
        from: 0.85,
        child: RetroWindow(
          title: '게임 결과',
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                iWon ? '축하합니다! 승리했습니다!' : '게임이 끝났습니다.',
                style: txt(14, bold: true, color: iWon ? Palette.revealed : Palette.navy),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: insetBox(),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Column(
                  children: [
                    for (final r in ranks)
                      SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 40,
                              child: Text(
                                '${r.rank}등',
                                style: txt(14, bold: true, color: r.rank == 1 ? Palette.revealed : Palette.inkSoft),
                              ),
                            ),
                            PortraitFrame(
                              avatar: app.avatarOf(r.id),
                              size: 40,
                              color: r.rank == 1 ? const Color(0xFFFFC83A) : const Color(0xFF8FA3BF),
                              dim: r.rank != 1,
                            ),
                            const SizedBox(width: 8),
                            Text(r.id == app.myId ? '${r.name} (나)' : r.name, style: txt(13, bold: true)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              RetroButton(
                app.watching ? '확인' : '확인 (대기실로)',
                primary: true,
                width: 140,
                height: 28,
                onPressed: app.closeResult,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
