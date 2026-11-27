import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'characters.dart';
import 'profile.dart';
import 'table/tile_widget.dart';
import 'theme.dart';

/// 접속 화면: 캐릭터 고르기 + 서버 주소·포트·닉네임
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
          const Logo(size: 46),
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
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _character(context),
              const SizedBox(width: 22),
              _form(app),
            ],
          ),
          const SizedBox(height: 10),
          Text('team stim · 네트워크프로그래밍', style: txt(11, color: const Color(0xFFBFD3EA))),
        ],
      ),
    );
  }

  /// 내 캐릭터: 얼굴을 누르거나 [캐릭터 고르기]로 선택 창을 연다 (접속하면 HELLO에 같이 보낸다)
  Widget _character(BuildContext context) {
    final app = widget.app;
    final c = characterOf(app.myAvatar);
    return SizedBox(
      width: 170,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              key: const ValueKey('connect-character'),
              onTap: () => showCharacterPicker(context, app),
              child: PortraitFrame(avatar: app.myAvatar, size: 150, color: const Color(0xFFFFC83A), editable: true),
            ),
          ),
          const SizedBox(height: 8),
          GoldText(c.name, size: 20),
          Text(c.role, style: txt(12, bold: true, color: Colors.white)),
          const SizedBox(height: 6),
          RetroButton('캐릭터 고르기', height: 26, onPressed: () => showCharacterPicker(context, app)),
        ],
      ),
    );
  }

  Widget _form(AppState app) {
    return RetroWindow(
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
