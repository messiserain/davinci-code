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
            final body = switch (app.screen) {
              Screen.connect => ConnectScreen(app: app, host: host, port: port, name: name),
              Screen.lobby => LobbyScreen(app: app),
              Screen.room => RoomScreen(app: app),
            };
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
