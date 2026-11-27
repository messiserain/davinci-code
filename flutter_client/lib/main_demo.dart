// 미리보기 (서버 없이 화면만): flutter run -d windows -t lib/main_demo.dart
// 위쪽 버튼으로 로비·대기실·2인·3인·4인 게임·결과 화면을 예시 데이터로 바로 볼 수 있다.
// 버튼을 누르면 서버로 보낼 메시지가 채팅창에 "보낼 메시지: …"로 나온다.
import 'package:flutter/material.dart';

import 'app_state.dart';
import 'demo/demo_data.dart';
import 'ui/app_shell.dart';
import 'ui/theme.dart';

void main(List<String> args) {
  late final AppState app;
  app = AppState((host, port, onLine, onClosed) async => DemoLink(onLine, (t) => app.note(t)));
  app.attach(DemoLink(app.onLine, (t) => app.note(t)));

  void show(String scene) {
    app.resetLocal();
    for (final line in scenes[scene]!) {
      app.onLine(line);
    }
    if (scene == '3인 게임') app.selectTarget(3, 2); // 숫자 버튼이 켜진 모습
  }

  // 실행 인자 --scene "4인 게임" 으로 그 장면부터 볼 수 있다
  final i = args.indexOf('--scene');
  if (i >= 0 && i + 1 < args.length && scenes.containsKey(args[i + 1])) show(args[i + 1]);

  runApp(
    AppShell(
      app: app,
      name: '재윤',
      top: Container(
        color: Palette.ink,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            const Text('미리보기 (서버 없이 예시 데이터)', style: TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 6,
                children: [
                  _SceneButton('접속 화면', () => app.resetLocal()),
                  for (final s in scenes.keys) _SceneButton(s, () => show(s)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SceneButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _SceneButton(this.label, this.onTap);

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(foregroundColor: Colors.white, visualDensity: VisualDensity.compact),
    onPressed: onTap,
    child: Text(label),
  );
}
