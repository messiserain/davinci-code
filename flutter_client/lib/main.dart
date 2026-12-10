// 다빈치 코드 온라인 - Flutter 클라이언트
import 'package:flutter/material.dart';

import 'app_state.dart';
import 'net/net_link.dart';
import 'sound.dart';
import 'ui/app_shell.dart';

void main(List<String> args) {
  String opt(String key, String def) {
    final i = args.indexOf('--$key');
    return i >= 0 && i + 1 < args.length ? args[i + 1] : def;
  }

  final host = opt('host', '127.0.0.1');
  final port = int.tryParse(opt('port', '30000')) ?? 30000;
  final name = opt('name', '');
  final sound = WindowsSound();
  sound.load();
  final app = AppState(NetLink.connect, sound: sound);
  if (args.contains('--auto') && name.isNotEmpty) app.connect(host, port, name);
  runApp(AppShell(app: app, host: host, port: port, name: name));
}
