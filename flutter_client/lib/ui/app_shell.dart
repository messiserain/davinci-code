import 'package:flutter/material.dart';

import '../app_state.dart';
import 'connect_screen.dart';
import 'lobby_screen.dart';
import 'room_screen.dart';
import 'theme.dart';

/// 상태가 바뀔 때마다 지금 화면(접속 → 대기실 → 방)을 다시 그린다.
class AppShell extends StatelessWidget {
  final AppState app;
  final String host;
  final int port;
  final String name;
  final Widget? top; // 미리보기에서 화면 위에 붙이는 버튼 줄

  const AppShell({super.key, required this.app, this.host = '127.0.0.1', this.port = 30000, this.name = '', this.top});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '다빈치 코드 온라인',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Scaffold(
        body: ListenableBuilder(
          listenable: app,
          builder: (context, _) {
            Widget body = switch (app.screen) {
              Screen.connect => ConnectScreen(app: app, host: host, port: port, name: name),
              Screen.lobby => LobbyScreen(app: app),
              Screen.room => RoomScreen(app: app),
            };
            if (app.reconnecting) {
              body = Stack(
                children: [
                  body,
                  Positioned.fill(child: _Reconnecting(app: app)),
                ],
              );
            }
            if (top == null) return body;
            return Column(
              children: [
                top!,
                Expanded(child: body),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// 연결이 끊겼을 때 화면을 덮는 창. 서버가 자리를 지켜 주는 동안 다시 연결해 본다.
class _Reconnecting extends StatelessWidget {
  final AppState app;
  const _Reconnecting({required this.app});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0x99000000),
      child: Center(
        child: RetroWindow(
          title: '연결이 끊겼어요',
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('서버에 다시 연결하는 중이에요… (${app.retryCount}번째)', style: txt(13, bold: true)),
              const SizedBox(height: 6),
              Text('게임 중이었다면 1분 동안 자리가 그대로 남아 있어요.', style: txt(12, color: Palette.notice)),
              Text('와이파이나 랜선이 연결돼 있는지 확인해 주세요.', style: txt(12, color: Palette.notice)),
              const SizedBox(height: 12),
              RetroButton('그만하고 처음으로', key: const ValueKey('give-up'), width: 150, height: 28, onPressed: app.giveUp),
            ],
          ),
        ),
      ),
    );
  }
}
