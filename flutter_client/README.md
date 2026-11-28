# 다빈치 코드 온라인 - Flutter 클라이언트

Java 서버(`../src`)에 소켓으로 붙는 Windows 앱이에요. 외부 패키지 없이 Flutter SDK만 써요.

```bash
flutter run -d windows                          # 실제 게임 (서버를 먼저 띄우기: davinci.server.GameServer)
flutter run -d windows -t lib/main_demo.dart    # 미리보기: 서버 없이 로비·대기실·2·3·4인 게임·결과 화면
flutter test                                    # 메시지 형식·자리 배치·화면 넘침 시험
```

| 파일 | 하는 일 |
| --- | --- |
| `lib/main.dart` | 실제 게임 시작점. `--host`, `--port`, `--name`, `--auto` 인자로 접속 창을 미리 채울 수 있어요 |
| `lib/main_demo.dart` | 미리보기 시작점. 위쪽 버튼으로 장면을 바꾸고, 버튼을 누르면 서버로 보낼 메시지를 채팅창에 보여 줘요 |
| `lib/app_state.dart` | 받은 메시지로 상태를 바꾸고(`onLine`), 버튼이 부르는 보내기 함수(`draw`, `guess`, `sendChat` …)를 모은 곳 |
| `lib/net/` | 서버 연결. `java_utf.dart`가 자바 `writeUTF`/`readUTF`와 같은 바이트를 만들고 읽어요 |
| `lib/protocol/` | 명령어 이름, 메시지 나누기(`proto.dart`), `STATE`·`ROOM`·`LOBBY` 읽기(`models.dart`) |
| `lib/ui/table/table_view.dart` | 게임판. 2·3·4인 자리 배치(`sidesFor`, `buildSeats`), 타일 줄, 가운데(흩어 놓은 더미·뽑은 타일·숫자 판)와 숫자 버튼 |
| `lib/ui/side_panel.dart` | 오른쪽 패널: 방 정보(대기실에서는 내 프로필), 채팅/추리 기록, 남은 시간, 나가기 |
| `lib/ui/characters.dart`, `portrait.dart` | 캐릭터 24명의 목록과 얼굴 그림 (이미지 파일 없이 코드로 그림). 번호는 서버 `Proto.AVATARS`와 개수를 맞춰요 |
| `lib/ui/profile.dart` | 게임판 귀퉁이의 프로필 카드, 액자 속 얼굴, 캐릭터 선택 창 |
| `lib/demo/demo_data.dart` | 미리보기 예시 데이터 (실제 프로토콜 메시지 그대로) |

폴더 경로에 한글이 있으면 `flutter analyze`와 `flutter build windows --release`가 실패해요(Flutter 도구 문제). `flutter run`은 괜찮아요.
