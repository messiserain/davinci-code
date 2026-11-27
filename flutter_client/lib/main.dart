// 다빈치 코드 온라인 - Flutter 클라이언트
//
//   flutter run -d windows
//   (서버를 먼저 띄운다: Eclipse에서 davinci.server.GameServer 실행, 기본 포트 30000)
//
// 실행 인자로 접속 창을 미리 채울 수 있다 (여러 창을 띄워 시험할 때 편하다):
//   davinci_client.exe --host 127.0.0.1 --port 30000 --name 재윤 --auto
import 'package:flutter/material.dart';

import 'app_state.dart';
import 'net/net_link.dart';
import 'ui/app_shell.dart';

void main(List<String> args) {
  String opt(String key, String def) {
    final i = args.indexOf('--$key');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : def;
  }

  final host = opt('host', '127.0.0.1');
  final port = int.tryParse(opt('port', '30000')) ?? 30000;
  final name = opt('name', '');
  final app = AppState(NetLink.connect);
  if (args.contains('--auto') && name.isNotEmpty) app.connect(host, port, name);
  runApp(AppShell(app: app, host: host, port: port, name: name));
}
