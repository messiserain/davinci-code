import 'package:flutter/material.dart';

/// 이미지 파일 없이 코드로 그리는 2등신 캐릭터 (참고 화면의 귀퉁이 캐릭터처럼 파란 발판 위에 서 있다).
/// 이미지와 음성은 GitHub에 올리지 않는 팀 규칙 때문에 그림 파일을 쓰지 않는다.
class Avatar extends StatelessWidget {
  final int index; // 자리 순서 (옷·머리 색이 달라진다)
  final Color color; // 옷 색
  final double size; // 너비 (높이는 1.3배)
  final bool dim; // 탈락하면 흑백

  const Avatar({super.key, required this.index, required this.color, this.size = 60, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final body = CustomPaint(size: Size(size, size * 1.3), painter: _ChibiPainter(index, color));
    if (!dim) return body;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.33, 0.33, 0.33, 0, 0, //
        0.33, 0.33, 0.33, 0, 0, //
        0.33, 0.33, 0.33, 0, 0, //
        0, 0, 0, 0.6, 0,
      ]),
      child: body,
    );
  }
}

class _ChibiPainter extends CustomPainter {
  final int index;
  final Color shirt;
  _ChibiPainter(this.index, this.shirt);

  static const _hair = [Color(0xFF4A2E1C), Color(0xFF1F1F28), Color(0xFFC98A2B), Color(0xFF2B3E7A)];
  static const _skin = Color(0xFFFFE3C8);
  static const _line = Color(0xFF5A3B2A);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final outline = Paint()
      ..color = _line
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.02;

    // 파란 발판
    final disc = Rect.fromCenter(center: Offset(w * 0.5, h * 0.9), width: w * 0.92, height: h * 0.15);
    canvas.drawOval(
      disc,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0xFF8FD3FF), Color(0xFF2C7FD0), Color(0xFF16508F)])
            .createShader(disc),
    );
    canvas.drawOval(
      disc,
      Paint()
        ..color = Colors.white70
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.025,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.89), width: w * 0.42, height: h * 0.05),
      Paint()..color = const Color(0x55000000),
    );

    // 다리와 신발
    final pants = Paint()..color = const Color(0xFF34405A);
    canvas.drawRRect(RRect.fromLTRBR(w * 0.38, h * 0.66, w * 0.48, h * 0.86, Radius.circular(w * 0.03)), pants);
    canvas.drawRRect(RRect.fromLTRBR(w * 0.52, h * 0.66, w * 0.62, h * 0.86, Radius.circular(w * 0.03)), pants);
    final shoe = Paint()..color = const Color(0xFF222222);
    canvas.drawOval(Rect.fromLTRB(w * 0.34, h * 0.84, w * 0.49, h * 0.89), shoe);
    canvas.drawOval(Rect.fromLTRB(w * 0.51, h * 0.84, w * 0.66, h * 0.89), shoe);

    // 팔
    final skin = Paint()..color = _skin;
    final sleeve = Paint()..color = shirt;
    canvas.drawRRect(RRect.fromLTRBR(w * 0.2, h * 0.47, w * 0.33, h * 0.62, Radius.circular(w * 0.05)), sleeve);
    canvas.drawRRect(RRect.fromLTRBR(w * 0.67, h * 0.47, w * 0.8, h * 0.62, Radius.circular(w * 0.05)), sleeve);
    canvas.drawCircle(Offset(w * 0.265, h * 0.63), w * 0.055, skin);
    canvas.drawCircle(Offset(w * 0.735, h * 0.63), w * 0.055, skin);

    // 몸통 (옷)
    final torso = RRect.fromLTRBR(w * 0.3, h * 0.45, w * 0.7, h * 0.7, Radius.circular(w * 0.08));
    canvas.drawRRect(torso, Paint()..color = shirt);
    canvas.drawRRect(torso, outline);
    final collar = Path()
      ..moveTo(w * 0.42, h * 0.45)
      ..lineTo(w * 0.5, h * 0.52)
      ..lineTo(w * 0.58, h * 0.45)
      ..close();
    canvas.drawPath(collar, Paint()..color = Colors.white);

    // 머리 (2등신이라 크게)
    final c = Offset(w * 0.5, h * 0.27);
    final r = w * 0.27;
    canvas.drawCircle(c, r, skin);
    canvas.drawCircle(c, r, outline);

    // 머리카락: 위쪽 반원 + 앞머리
    final hair = Paint()..color = _hair[index % _hair.length];
    canvas.drawArc(Rect.fromCircle(center: c, radius: r * 1.06), 3.14159, 3.14159, true, hair);
    final bangs = Path()..moveTo(c.dx - r * 1.04, c.dy);
    for (var i = 0; i < 5; i++) {
      final x0 = c.dx - r + i * r * 0.4;
      bangs.quadraticBezierTo(x0 + r * 0.2, c.dy + r * 0.32, x0 + r * 0.4, c.dy - r * 0.05);
    }
    bangs
      ..lineTo(c.dx + r * 1.04, c.dy)
      ..close();
    canvas.drawPath(bangs, hair);
    if (index % 2 == 1) {
      // 짝수 번째 자리는 양 갈래 머리
      canvas.drawCircle(Offset(c.dx - r * 1.05, c.dy + r * 0.1), r * 0.28, hair);
      canvas.drawCircle(Offset(c.dx + r * 1.05, c.dy + r * 0.1), r * 0.28, hair);
    }

    // 눈·볼·입
    final eye = Paint()..color = const Color(0xFF1B1B22);
    for (final dx in [-0.38, 0.38]) {
      final e = Rect.fromCenter(center: Offset(c.dx + r * dx, c.dy + r * 0.32), width: r * 0.22, height: r * 0.34);
      canvas.drawOval(e, eye);
      canvas.drawCircle(
        Offset(e.center.dx + r * 0.04, e.center.dy - r * 0.07),
        r * 0.05,
        Paint()..color = Colors.white,
      );
    }
    final blush = Paint()..color = const Color(0x66FF7A8A);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx - r * 0.62, c.dy + r * 0.58), width: r * 0.3, height: r * 0.16),
      blush,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(c.dx + r * 0.62, c.dy + r * 0.58), width: r * 0.3, height: r * 0.16),
      blush,
    );
    canvas.drawArc(
      Rect.fromCenter(center: Offset(c.dx, c.dy + r * 0.6), width: r * 0.3, height: r * 0.2),
      0.2,
      2.7,
      false,
      Paint()
        ..color = _line
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.018,
    );
  }

  @override
  bool shouldRepaint(_ChibiPainter old) => old.index != index || old.shirt != shirt;
}

/// 이모티콘 6개 (서버의 EMOJI 코드 0~5와 같은 순서). 옛날 게임처럼 말풍선 글자로 보여 준다.
const emojiLabels = ['좋아요!', 'ㅋㅋㅋ', '아깝다~', '고마워요', '축하해요', '안녕하세요'];
