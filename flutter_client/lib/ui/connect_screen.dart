import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'avatar.dart';
import 'table/tile_widget.dart';
import 'theme.dart';

/// 접속 화면: 서버 주소·포트·닉네임 (옛날 게임 접속 창 모양)
class ConnectScreen extends StatefulWidget {
  final AppState app;
  final String host;
  final int port;
  final String name;
  const ConnectScreen({super.key, required this.app, this.host = '127.0.0.1', this.port = 30000, this.name = ''});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  late final _host = TextEditingController(text: widget.host);
  late final _port = TextEditingController(text: '${widget.port}');
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _name.dispose();
    super.dispose();
  }

  void _go() {
    final port = int.tryParse(_port.text.trim()) ?? 30000;
    widget.app.connect(_host.text.trim(), port, _name.text);
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Palette.navyLight, Palette.background],
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Avatar(index: 1, color: Color(0xFFE0703F), size: 54),
              SizedBox(width: 10),
              Logo(size: 46),
              SizedBox(width: 10),
              Avatar(index: 0, color: Color(0xFF3AA36B), size: 54),
            ],
          ),
          const SizedBox(height: 6),
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TileWidget(tile: TileView(true, 7, false), width: 30, height: 42),
              SizedBox(width: 3),
              TileWidget(tile: TileView(false, 3, true), width: 30, height: 42),
              SizedBox(width: 3),
              TileWidget(tile: TileView(true, null, false), width: 30, height: 42),
              SizedBox(width: 3),
              TileWidget(tile: TileView(false, null, false), width: 30, height: 42),
            ],
          ),
          const SizedBox(height: 14),
          RetroWindow(
            title: '다빈치 코드 온라인 - 서버 접속',
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('2~4명이 숨은 숫자를 추리하는 대전 게임입니다.', style: txt(12, color: Palette.inkSoft)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _label('서버 주소'),
                    Expanded(flex: 3, child: _field(_host)),
                    const SizedBox(width: 6),
                    Text('포트', style: txt(12, bold: true, color: Palette.navy)),
                    const SizedBox(width: 4),
                    SizedBox(width: 64, child: _field(_port)),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _label('닉네임'),
                    Expanded(child: _field(_name, onSubmit: _go)),
                  ],
                ),
                const SizedBox(height: 4),
                Text('※ 2~10글자, 한글·영문·숫자·_ 만 쓸 수 있습니다.', style: txt(11, color: Palette.inkSoft)),
                const SizedBox(height: 12),
                Center(
                  child: RetroButton(
                    app.connecting ? '접속하는 중…' : '접속',
                    primary: true,
                    width: 120,
                    height: 30,
                    fontSize: 13,
                    onPressed: app.connecting ? null : _go,
                  ),
                ),
                if (app.connectError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    app.connectError!,
                    textAlign: TextAlign.center,
                    style: txt(12, bold: true, color: Palette.revealed),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text('team stim · 네트워크프로그래밍', style: txt(11, color: const Color(0xFFBFD3EA))),
        ],
      ),
    );
  }

  Widget _label(String t) => SizedBox(
    width: 64,
    child: Text(t, style: txt(12, bold: true, color: Palette.navy)),
  );

  Widget _field(TextEditingController c, {VoidCallback? onSubmit}) => SizedBox(
    height: 26,
    child: TextField(controller: c, style: txt(12), onSubmitted: onSubmit == null ? null : (_) => onSubmit()),
  );
}
