// 미리보기: flutter run -d windows -t lib/main_demo.dart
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
    if (scene == '랭킹') app.openRanking(); // 예시 연결이 RANKING으로 답한다
    if (scene == '다시 연결 중') app.showReconnecting(3);
  }

  // 실행 인자 --scene "4인 게임" 으로 그 장면부터 볼 수 있다
  final i = args.indexOf('--scene');
  if (i >= 0 && i + 1 < args.length && scenes.containsKey(args[i + 1])) show(args[i + 1]);

  runApp(
    AppShell(
      app: app,
      name: '재윤',
      top: Container(
        color: Palette.navy,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Text('미리보기 (서버 없이 예시 데이터)', style: txt(12, bold: true, color: Colors.white)),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 4,
                runSpacing: 2,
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
  Widget build(BuildContext context) => RetroButton(label, height: 22, fontSize: 11, onPressed: onTap);
}
