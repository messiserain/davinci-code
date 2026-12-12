// 서버와의 실제 TCP 연결.
import 'dart:async';
import 'dart:io';

import '../app_state.dart';
import 'java_utf.dart';

class NetLink implements Link {
  final Socket _socket;
  final void Function(String reason) _onClosed;
  StreamSubscription<List<int>>? _sub;
  bool _closed = false;

  NetLink._(this._socket, this._onClosed);

  /// 서버에 접속한다. 받은 메시지는 onLine으로, 연결이 끊기면 onClosed로 알려 준다.
  static Future<Link> connect(
    String host,
    int port,
    void Function(String line) onLine,
    void Function(String reason) onClosed,
  ) async {
    final socket = await Socket.connect(host, port, timeout: const Duration(seconds: 5));
    socket.setOption(SocketOption.tcpNoDelay, true);
    final link = NetLink._(socket, onClosed);
    final reader = UtfReader();
    link._sub = socket.listen(
      (chunk) {
        for (final line in reader.add(chunk)) {
          onLine(line);
        }
      },
      onError: (Object e) => link._finish('연결 오류: $e'),
      onDone: () => link._finish('서버와 연결이 끊어졌어요.'),
      cancelOnError: true,
    );
    return link;
  }

  @override
  void send(String line) {
    if (_closed) return;
    _socket.add(writeUtf(line));
  }

  /// 보낼 것을 다 보낸 뒤 닫는다.
  @override
  void close() {
    if (_closed) return;
    _closed = true;
    _sub?.cancel();
    unawaited(_socket.close());
  }

  void _finish(String reason) {
    if (_closed) return;
    _closed = true;
    _socket.destroy();
    _onClosed(reason);
  }
}
