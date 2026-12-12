// 효과음. 소리 파일 없이 코드로 파형을 만들어서 Windows의 PlaySound로 낸다 (windows/runner/sound_channel.cpp).
// assets/sounds/<이름>.wav 파일이 있으면 그 파일을 대신 쓴다. 소리 파일은 GitHub에 올리지 않는다.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';

/// 효과음 이름. 직접 만든 소리를 쓰려면 assets/sounds/<이름>.wav 로 둔다.
class Sfx {
  static const start = 'start'; // 게임 시작
  static const turn = 'turn'; // 내 차례
  static const draw = 'draw'; // 누가 타일을 뽑음
  static const place = 'place'; // 뽑은 타일을 줄에 넣음
  static const correct = 'correct'; // 추리 맞힘
  static const wrong = 'wrong'; // 추리 틀림
  static const tick = 'tick'; // 내 차례 남은 시간 5초부터
  static const win = 'win'; // 내가 1등
  static const lose = 'lose'; // 내가 탈락하거나 짐
  static const chat = 'chat'; // 다른 사람의 채팅·귓속말

  static const all = [start, turn, draw, place, correct, wrong, tick, win, lose, chat];

  static String file(String name) => 'assets/sounds/$name.wav';
}

/// 소리를 내는 곳. 시험과 미리보기에서는 소리 없이(Silent).
abstract class SoundOut {
  void play(String name);
}

class SilentSound implements SoundOut {
  const SilentSound();

  @override
  void play(String name) {}
}

/// Windows 실행 파일에서 쓰는 소리. 처음에 소리를 모두 만들어 넘겨 두고, 이름으로 낸다.
class WindowsSound implements SoundOut {
  static const _channel = MethodChannel('davinci/sound');
  bool _ready = false;

  /// 소리를 모두 넘겨 두어 낼 수 있는 상태인지
  bool get ready => _ready;

  Future<void> load() async {
    try {
      for (final name in Sfx.all) {
        final f = File(Sfx.file(name));
        final bytes = f.existsSync() ? f.readAsBytesSync() : synth(name);
        await _channel.invokeMethod<void>('load', {'name': name, 'data': bytes});
      }
      _ready = true;
    } on MissingPluginException {
      // 소리 채널이 없는 곳 (시험 등): 소리 없이 한다
    } on PlatformException {
      // 소리 장치 문제: 소리 없이 한다
    }
  }

  @override
  void play(String name) {
    if (!_ready) return;
    _channel.invokeMethod<void>('play', {'name': name}).catchError((Object _) {});
  }
}

// 소리 만들기: 22050Hz, 16비트, 모노 WAV

const _rate = 22050;

/// 음 하나: 주파수(Hz, 0이면 쉼), 길이(ms), 파형, 크기(0~1), 끝 주파수(미끄러지는 소리)
class _Note {
  final double hz;
  final int ms;
  final String wave; // sine, tri, square, noise
  final double vol;
  final double? toHz;
  const _Note(this.hz, this.ms, {this.wave = 'tri', this.vol = 0.5, this.toHz});
}

// 계이름 주파수
const _c4 = 261.63, _d4 = 293.66, _e4 = 329.63, _g4 = 392.0;
const _c5 = 523.25, _e5 = 659.25, _g5 = 783.99, _a5 = 880.0, _c6 = 1046.5, _e6 = 1318.5;

const _sounds = <String, List<_Note>>{
  Sfx.start: [_Note(_g4, 70), _Note(_c5, 70), _Note(_e5, 70), _Note(_g5, 160)],
  Sfx.turn: [_Note(_e5, 90, wave: 'sine', vol: 0.55), _Note(_a5, 160, wave: 'sine', vol: 0.55)],
  Sfx.draw: [_Note(1800, 35, wave: 'noise', vol: 0.25), _Note(900, 45, wave: 'sine', vol: 0.35, toHz: 500)],
  Sfx.place: [
    _Note(320, 60, wave: 'sine', vol: 0.6, toHz: 180),
    _Note(0, 10),
    _Note(2400, 20, wave: 'noise', vol: 0.15),
  ],
  Sfx.correct: [_Note(_c5, 70), _Note(_e5, 70), _Note(_g5, 70), _Note(_c6, 180)],
  Sfx.wrong: [_Note(196, 130, wave: 'square', vol: 0.28), _Note(147, 220, wave: 'square', vol: 0.28, toHz: 120)],
  Sfx.tick: [_Note(1500, 30, wave: 'sine', vol: 0.35)],
  Sfx.win: [_Note(_c5, 100), _Note(_e5, 100), _Note(_g5, 100), _Note(_c6, 140), _Note(_e6, 360, vol: 0.45)],
  Sfx.lose: [_Note(_e4, 180), _Note(_d4, 180), _Note(_c4, 380, vol: 0.4)],
  Sfx.chat: [_Note(1000, 45, wave: 'sine', vol: 0.3, toHz: 1400)],
};

/// 이름에 맞는 소리를 WAV 바이트로 만든다.
Uint8List synth(String name) {
  final notes = _sounds[name] ?? const [_Note(440, 100)];
  final rnd = Random(name.hashCode);
  final samples = <int>[];
  for (final n in notes) {
    final count = _rate * n.ms ~/ 1000;
    var phase = 0.0;
    for (var i = 0; i < count; i++) {
      final t = i / count;
      final hz = n.toHz == null ? n.hz : n.hz + (n.toHz! - n.hz) * t;
      phase += hz / _rate;
      final p = phase % 1.0;
      final v = switch (n.wave) {
        _ when n.hz == 0 => 0.0,
        'sine' => sin(2 * pi * p),
        'square' => p < 0.5 ? 1.0 : -1.0,
        'noise' => rnd.nextDouble() * 2 - 1,
        _ => 1 - 4 * (p - 0.5).abs(), // 삼각파
      };
      // 앞 5ms는 커지고, 그 뒤로는 천천히 작아진다 (딸깍 소리 없이)
      final attack = min(1.0, i / (_rate * 0.005));
      final release = pow(1 - t, 1.6).toDouble();
      samples.add((v * n.vol * attack * release * 0.6 * 32767).round().clamp(-32768, 32767));
    }
  }
  return wav(samples);
}

/// 16비트 모노 PCM WAV 파일 바이트
Uint8List wav(List<int> samples) {
  final data = samples.length * 2;
  final b = ByteData(44 + data);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + data, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, 1, Endian.little); // 모노
  b.setUint32(24, _rate, Endian.little);
  b.setUint32(28, _rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, data, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    b.setInt16(44 + i * 2, samples[i], Endian.little);
  }
  return b.buffer.asUint8List();
}
