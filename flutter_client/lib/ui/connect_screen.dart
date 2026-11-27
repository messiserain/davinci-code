import 'package:flutter/material.dart';

import '../app_state.dart';
import '../protocol/models.dart';
import 'table/tile_widget.dart';
import 'theme.dart';

/// 접속 화면: 서버 주소·포트·닉네임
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
    return Center(
      child: Container(
        width: 420,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Palette.panel,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TileWidget(tile: TileView(true, 7, false), width: 34, height: 46),
                SizedBox(width: 6),
                TileWidget(tile: TileView(false, 3, true), width: 34, height: 46),
                SizedBox(width: 6),
                TileWidget(tile: TileView(true, null, false), width: 34, height: 46),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              '다빈치 코드 온라인',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            const Text(
              '2~4명이 숨은 숫자를 추리하는 대전 게임 · 팀 stim',
              textAlign: TextAlign.center,
              style: TextStyle(color: Palette.inkSoft),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(flex: 3, child: _field(_host, '서버 주소')),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: _field(_port, '포트')),
              ],
            ),
            const SizedBox(height: 12),
            _field(_name, '닉네임 (2~10글자, 한글·영문·숫자·_)', onSubmit: _go),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: app.connecting ? null : _go,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              child: Text(app.connecting ? '접속하는 중…' : '접속'),
            ),
            if (app.connectError != null) ...[
              const SizedBox(height: 12),
              Text(
                app.connectError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFC0392B)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {VoidCallback? onSubmit}) => TextField(
    controller: c,
    decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
    onSubmitted: onSubmit == null ? null : (_) => onSubmit(),
  );
}
