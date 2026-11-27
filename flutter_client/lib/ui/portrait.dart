// 캐릭터 얼굴 그림 (이미지 파일 없이 코드로 그린다).
// 100×100 좌표계에 그린 뒤 원하는 크기로 늘린다. 모양은 SVG 경로 글자(M L C Q Z)로 적어서 고치기 쉽게 했다.
// 빛은 왼쪽 위에서 온다고 보고 오른쪽 볼과 앞머리 아래에 그늘을 넣는다.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'characters.dart';

/// 캐릭터 얼굴 (정사각형)
class Portrait extends StatelessWidget {
  final int id;
  final double size;
  final bool dim; // 탈락하면 흑백
  final double zoom; // 작게 보일 때 얼굴을 조금 키운다
  const Portrait(this.id, {super.key, this.size = 64, this.dim = false, this.zoom = 1});

  @override
  Widget build(BuildContext context) {
    final body = RepaintBoundary(
      child: CustomPaint(size: Size.square(size), painter: PortraitPainter(characterOf(id), zoom: zoom)),
    );
    if (!dim) return body;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        0.3, 0.45, 0.15, 0, 0, //
        0.3, 0.45, 0.15, 0, 0, //
        0.3, 0.45, 0.15, 0, 0, //
        0, 0, 0, 1, 0,
      ]),
      child: body,
    );
  }
}

class PortraitPainter extends CustomPainter {
  final Character c;
  final double zoom;
  PortraitPainter(this.c, {this.zoom = 1});

  @override
  void paint(Canvas cv, Size size) {
    cv.save();
    cv.clipRect(Offset.zero & size);
    cv.scale(size.width / 100, size.height / 100);
    _background(cv, c);
    if (zoom != 1) {
      cv.translate(50, 44);
      cv.scale(zoom);
      cv.translate(-50, -44);
    }
    if (c.animal != null) {
      _AnimalArt(cv, c).paint();
    } else {
      _HumanArt(cv, c).paint();
    }
    cv.restore();
  }

  @override
  bool shouldRepaint(PortraitPainter old) => old.c.id != c.id || old.zoom != zoom;
}

// ==================================================================== 공통 도구

final Map<String, Path> _cache = {};

/// SVG 경로 글자를 Path로 (절대 좌표 M L C Q Z만, 값은 공백으로 나눈다)
Path svg(String d) => _cache.putIfAbsent(d, () {
  final t = d.trim().split(RegExp(r'[\s,]+'));
  final p = Path();
  var i = 0;
  var cmd = 'M';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    final s = t[i];
    if (s.length == 1 && 'MLCQZ'.contains(s)) {
      cmd = s;
      i++;
      if (cmd == 'Z') {
        p.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        p.moveTo(n(), n());
        cmd = 'L';
      case 'L':
        p.lineTo(n(), n());
      case 'C':
        p.cubicTo(n(), n(), n(), n(), n(), n());
      case 'Q':
        p.quadraticBezierTo(n(), n(), n(), n());
      default:
        i++;
    }
  }
  return p;
});

final _mirror = Float64List.fromList([-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 100, 0, 0, 1]);

/// 얼굴 가운데(x=50)를 기준으로 좌우를 뒤집은 경로
Path mirrored(Path p) => p.transform(_mirror);

Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

Paint fill(Color c) => Paint()..color = c;

Paint line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Paint vgrad(List<Color> colors, double y0, double y1, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, y1), colors, stops);

/// 좌우 같은 모양을 한 번에
void both(Canvas cv, String d, Paint p) {
  final path = svg(d);
  cv.drawPath(path, p);
  cv.drawPath(mirrored(path), p);
}

/// 뾰족한 머리카락 끝을 잇는 선: 점들을 지나며 바깥으로 살짝 부푼 곡선을 만든다 (가닥이 통통하게 보인다)
Path strandEdge(List<double> pts, {double bend = 0.14, double sweep = 0}) {
  final o = [for (var i = 0; i < pts.length; i += 2) Offset(pts[i], pts[i + 1])];
  final p = Path()..moveTo(o[0].dx, o[0].dy);
  for (var i = 1; i < o.length; i++) {
    final a = o[i - 1], b = o[i];
    final d = b - a;
    final len = d.distance;
    final perp = Offset(-d.dy, d.dx) / len;
    final ctrl = (a + b) / 2 + perp * (len * bend) + Offset(sweep, 0);
    p.quadraticBezierTo(ctrl.dx, ctrl.dy, b.dx, b.dy);
  }
  return p;
}

const _ink = Color(0xFF1A1014);

void _background(Canvas cv, Character c) {
  const r = Rect.fromLTWH(0, 0, 100, 100);
  cv.drawRect(r, Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(100, 100), c.bg));
  // 가운데에서 퍼지는 빛 줄기
  final ray = fill(Colors.white.withValues(alpha: 0.07));
  for (var k = 0; k < 12; k += 2) {
    final a0 = k * math.pi / 6, a1 = a0 + math.pi / 12;
    final p = Path()
      ..moveTo(50, 44)
      ..lineTo(50 + 110 * math.cos(a0), 44 + 110 * math.sin(a0))
      ..lineTo(50 + 110 * math.cos(a1), 44 + 110 * math.sin(a1))
      ..close();
    cv.drawPath(p, ray);
  }
  cv.drawCircle(
    const Offset(50, 44),
    46,
    Paint()
      ..shader = ui.Gradient.radial(const Offset(50, 44), 46, [
        Colors.white.withValues(alpha: 0.38),
        Colors.white.withValues(alpha: 0),
      ]),
  );
}

// ==================================================================== 옷 (사람과 동물이 함께 쓴다)

class _Clothes {
  final Canvas cv;
  final Character c;
  final bool male; // 어깨 너비
  _Clothes(this.cv, this.c, {required this.male});

  Color get o => c.cloth;
  Color get a => c.accent;
  Color get oD => mix(c.cloth, const Color(0xFF101018), 0.25);
  Color get oL => mix(c.cloth, Colors.white, 0.22);
  double get nx => male ? 41.8 : 43.8;
  double get ny => male ? 77.2 : 79.2;

  /// 어깨와 몸통. dip은 목둘레가 파인 깊이 (0이면 목 아래가 막힘)
  Path torso(double dip) {
    final x0 = male ? 0.0 : 9.0, sh = male ? 12.0 : 20.0, sy = male ? 81.6 : 84.6;
    final ax = male ? 30.0 : 34.0, ay = male ? 79.4 : 82.0;
    return Path()
      ..moveTo(x0, 100)
      ..cubicTo(x0 + 2, 88.5, sh, sy, ax, ay)
      ..cubicTo(ax + 5, ay - 1, nx - 1.2, ny + 0.8, nx, ny)
      ..cubicTo(nx + 1.8, ny + dip * 1.33, 100 - nx - 1.8, ny + dip * 1.33, 100 - nx, ny)
      ..cubicTo(100 - nx + 1.2, ny + 0.8, 100 - ax - 5, ay - 1, 100 - ax, ay)
      ..cubicTo(100 - sh, sy, 100 - x0 - 2, 88.5, 100 - x0, 100)
      ..close();
  }

  Path neckline(double dip) => Path()
    ..moveTo(nx, ny)
    ..cubicTo(nx + 1.8, ny + dip * 1.33, 100 - nx - 1.8, ny + dip * 1.33, 100 - nx, ny);

  void _body(double dip, [Color? color]) {
    final col = color ?? o;
    cv.drawPath(torso(dip), vgrad([mix(col, Colors.white, 0.18), col, mix(col, Colors.black, 0.08)], 78, 100, [0, 0.5, 1]));
    // 팔과 몸의 경계, 주름
    final fold = line(mix(col, Colors.black, 0.3).withValues(alpha: 0.4), 0.6);
    both(cv, 'M 23 87 Q 25.4 93 23.6 100', fold);
    both(cv, 'M 31 91 Q 33 95 32.4 100', fold);
  }

  /// 옷 뒤쪽 (후드)
  void back() {
    if (c.outfit == Outfit.hoodie) {
      cv.drawPath(svg('M 25 85 C 27 75 38 72.4 50 72.4 C 62 72.4 73 75 75 85 C 67 81.4 60 80 56 80 L 44 80 C 40 80 33 81.4 25 85 Z'), fill(oD));
    }
  }

  void front() {
    switch (c.outfit) {
      case Outfit.tee:
        _body(4.6);
        cv.drawPath(neckline(4.6), line(a, 1.5));
      case Outfit.idol:
        _body(4.6);
        cv.drawPath(
          svg('M 42.2 78.8 C 37 79.6 32.6 82 34 86 C 35.6 90 44.4 89.6 50 85.4 C 55.6 89.6 64.4 90 66 86 C 67.4 82 63 79.6 57.8 78.8 C 55.6 83.6 44.4 83.6 42.2 78.8 Z'),
          fill(a),
        );
        cv.drawPath(
          svg('M 42.2 78.8 C 37 79.6 32.6 82 34 86 C 35.6 90 44.4 89.6 50 85.4 C 55.6 89.6 64.4 90 66 86 C 67.4 82 63 79.6 57.8 78.8'),
          line(oD, 0.5),
        );
        both(cv, 'M 50 86.4 C 46 82.2 42.2 84 42.8 87.2 C 43.4 90.4 47.4 89.4 50 86.4 Z', fill(oD));
        both(cv, 'M 49.2 87.4 L 46.4 95 L 48.6 94.4 L 50 88.6 Z', fill(oD));
        cv.drawCircle(const Offset(50, 86.6), 1.7, fill(mix(oD, Colors.black, 0.2)));
      case Outfit.hoodie:
        _body(4.2);
        cv.drawPath(neckline(4.2), line(oD, 2.4));
        final str = line(a, 0.9);
        cv.drawPath(svg('M 46.4 83.4 L 45.6 94'), str);
        cv.drawPath(svg('M 53.6 83.4 L 54.4 94'), str);
        cv.drawCircle(const Offset(45.6, 94.6), 0.9, fill(a));
        cv.drawCircle(const Offset(54.4, 94.6), 0.9, fill(a));
      case Outfit.turtleneck:
        _body(0);
        final col = mix(o, Colors.white, 0.1);
        final neck = male
            ? 'M 42.4 69 L 41.8 81.6 Q 50 84.4 58.2 81.6 L 57.6 69 Q 50 71.8 42.4 69 Z'
            : 'M 43.6 69 L 43.2 81.2 Q 50 83.6 56.8 81.2 L 56.4 69 Q 50 71.6 43.6 69 Z';
        cv.drawPath(svg(neck), fill(col));
        final rib = line(mix(col, Colors.black, 0.35).withValues(alpha: 0.6), 0.45);
        for (var x = 45.0; x <= 55.0; x += 2) {
          cv.drawLine(Offset(x, 71.2), Offset(x, 81.6), rib);
        }
      case Outfit.dobok:
        _body(0);
        cv.drawPath(svg('M ${nx + 0.2} 79 L 50 93 L ${99.8 - nx} 79 Z'), fill(c.skin));
        cv.drawPath(svg('M 58.6 79.4 L 54.6 78.6 L 47.8 93.6 L 50.4 96.2 Z'), fill(a));
        cv.drawPath(svg('M 41.4 79.4 L 45.4 78.6 L 55.4 100 L 51.2 100 Z'), fill(a));
      case Outfit.tailcoat:
      case Outfit.vest:
        _body(0);
        cv.drawPath(svg('M 43.4 78.8 L 50 99 L 56.6 78.8 Z'), fill(Colors.white));
        if (c.outfit == Outfit.tailcoat) {
          both(cv, 'M 43.4 78.8 L 37.4 82.4 L 42.2 86 L 39.2 88.6 L 49 100 L 50 99 Z', fill(mix(o, Colors.white, 0.14)));
        } else {
          for (final y in [90.0, 95.0]) {
            cv.drawCircle(Offset(50 - (99 - y) * 0.33 + 1.6, y), 0.8, fill(a));
          }
        }
        both(cv, 'M 50 81.2 L 45.4 78.6 L 45.4 83.8 Z', fill(a));
        cv.drawCircle(const Offset(50, 81.2), 1.3, fill(mix(a, Colors.black, 0.25)));
      case Outfit.kimono:
        _body(0);
        cv.drawPath(svg('M 42.2 79 L 50 95.4 L 57.8 79 Z'), fill(a));
        cv.drawPath(svg('M 44.6 79 L 50 90.6 L 55.4 79 Z'), fill(c.skin));
        cv.drawPath(svg('M 57.8 79 L 50 95.4'), line(oD, 0.5));
        cv.drawPath(svg('M 42.2 79 L 50 95.4'), line(oD, 0.5));
      case Outfit.leather:
        _body(0);
        cv.drawPath(svg('M 42.4 79 L 44 100 L 56 100 L 57.6 79 C 55.4 83.4 44.6 83.4 42.4 79 Z'), fill(a));
        both(
          cv,
          'M 42.4 79 L 36.4 82.6 L 41.6 88 L 39.2 90.2 L 44 100 L 45 100 C 44.2 92 43.2 85 42.4 79 Z',
          fill(mix(o, Colors.white, 0.1)),
        );
        both(cv, 'M 42.4 79 L 36.4 82.6 L 41.6 88 L 39.2 90.2 L 44 100', line(mix(o, Colors.black, 0.4), 0.5));
        both(cv, 'M 17 92 Q 22 86.6 30 85.6', line(Colors.white.withValues(alpha: 0.25), 1.2));
      case Outfit.sailor:
        _body(3);
        cv.drawPath(svg('M 43.4 78.8 L 50 92 L 56.6 78.8 Z'), fill(c.skin));
        both(cv, 'M 43.4 78.8 C 38 80.4 33.2 82 31.4 83 L 35.2 90.6 L 50 99.4 L 50 92.6 Z', fill(a));
        both(cv, 'M 33.6 84.2 L 36.6 89.4 L 49 96.4', line(Colors.white, 0.7));
        const red = Color(0xFFE04848);
        cv.drawPath(svg('M 47 89.6 L 53 89.6 L 51.6 93.6 L 48.4 93.6 Z'), fill(red));
        both(cv, 'M 48.6 93.4 L 45.6 100 L 48.6 100 L 50 94.6 Z', fill(red));
      case Outfit.detective:
      case Outfit.suit:
        _body(0);
        cv.drawPath(svg('M 43 78.6 L 50 98 L 57 78.6 Z'), fill(Colors.white));
        both(cv, 'M 43 78.6 L 46.4 84.6 L 49.6 80.4 Z', fill(const Color(0xFFF4F4F4)));
        both(cv, 'M 43 78.6 L 46.4 84.6 L 49.6 80.4', line(const Color(0xFFB0B0B8), 0.4));
        cv.drawPath(svg('M 48.4 80.4 L 51.6 80.4 L 51 83.4 L 49 83.4 Z'), fill(mix(a, Colors.black, 0.15)));
        cv.drawPath(svg('M 49 83.4 L 51 83.4 L 52.8 96 L 50 99.2 L 47.2 96 Z'), fill(a));
        final lapel = c.outfit == Outfit.detective
            ? 'M 42.4 79 L 34.4 83.4 L 40.4 86.8 L 37.4 90.4 L 47.6 100 L 49 100 L 45 88 Z'
            : 'M 42.6 79 L 36.6 82.6 L 41.4 86 L 38.8 88.4 L 48.2 100 L 49.2 100 L 45 88 Z';
        both(cv, lapel, fill(mix(o, Colors.black, 0.08)));
        both(cv, lapel, line(oD, 0.5));
        if (c.outfit == Outfit.detective) both(cv, 'M 17.6 86.6 L 30.4 82.4', line(oD, 1.6));
      case Outfit.highCollar:
        _body(0);
        cv.drawPath(svg('M 41.6 69.6 L 41 81.4 Q 50 85.4 59 81.4 L 58.4 69.6 Q 50 73.6 41.6 69.6 Z'), fill(mix(o, Colors.white, 0.06)));
        cv.drawPath(svg('M 41.6 69.6 Q 50 73.6 58.4 69.6'), line(a, 1));
        cv.drawPath(svg('M 41 81.4 Q 50 85.4 59 81.4'), line(a, 0.7));
        cv.drawPath(svg('M 48.6 85 L 48.4 100'), line(a, 0.7));
        cv.drawPath(svg('M 51.4 85 L 51.6 100'), line(a, 0.7));
        cv.drawCircle(const Offset(50, 83.4), 1.6, fill(const Color(0xFFD8DCE6)));
        cv.drawCircle(const Offset(50, 83.4), 1.0, fill(a));
      case Outfit.mandarin:
        _body(0);
        cv.drawPath(svg('M 42.4 72 L 42 80.6 Q 50 83.2 58 80.6 L 57.6 72 Q 50 74.8 42.4 72 Z'), fill(mix(o, Colors.white, 0.08)));
        cv.drawPath(svg('M 42.4 72 Q 50 74.8 57.6 72'), line(a, 0.8));
        cv.drawPath(svg('M 42 80.6 Q 50 83.2 58 80.6'), line(a, 0.6));
        cv.drawPath(svg('M 50 83 L 50 100'), line(mix(o, Colors.black, 0.5), 0.6));
        for (final y in [86.4, 92.0, 97.6]) {
          cv.drawLine(Offset(46.4, y), Offset(53.6, y), line(a, 1.1));
          cv.drawCircle(Offset(46.4, y), 0.9, fill(a));
          cv.drawCircle(Offset(53.6, y), 0.9, fill(a));
        }
      case Outfit.prince:
        _body(0);
        const sash = Color(0xFFC8303E);
        cv.drawPath(svg('M 31 81.6 L 37 80.6 L 71 100 L 61 100 Z'), fill(sash));
        cv.drawPath(svg('M 31 81.6 L 61 100'), line(a, 0.6));
        cv.drawPath(svg('M 37 80.6 L 71 100'), line(a, 0.6));
        cv.drawPath(svg('M 41.6 70.6 L 41 81.4 Q 50 85 59 81.4 L 58.4 70.6 Q 50 74.2 41.6 70.6 Z'), fill(const Color(0xFF26345E)));
        cv.drawPath(svg('M 41.6 70.6 Q 50 74.2 58.4 70.6'), line(a, 0.9));
        both(cv, 'M 13.6 89.6 C 16 84 24 81.2 33.4 81.4 L 33.6 85.4 C 25.6 85.6 19.6 87.6 15.6 92 Z', fill(a));
        final fringe = line(mix(a, Colors.black, 0.2), 0.6);
        for (var i = 0; i < 4; i++) {
          final x = 15.6 + i * 1.8;
          both(cv, 'M $x ${91.6 - i * 1.4} L ${x - 0.6} ${95.0 - i * 1.4}', fringe);
        }
        for (final y in [86.0, 96.4]) {
          cv.drawCircle(Offset(50, y), 1.0, fill(a));
        }
      case Outfit.hanbok:
        _body(0);
        cv.drawPath(svg('M 44 79 L 50 89.4 L 56 79 Z'), fill(c.skin));
        cv.drawPath(svg('M 58.6 79.4 L 54.6 78.6 L 47.8 93.6 L 50.4 96.2 Z'), fill(a));
        cv.drawPath(svg('M 41.4 79.4 L 45.4 78.6 L 55.4 100 L 51.2 100 Z'), fill(a));
        cv.drawPath(svg('M 42.8 79.2 L 47.6 89'), line(Colors.white, 0.9));
        cv.drawPath(svg('M 57.2 79.2 L 52.6 88.6'), line(Colors.white, 0.9));
        cv.drawPath(svg('M 55.6 94 L 61 100 L 63.4 100 L 57 93.2 Z'), fill(a));
      case Outfit.scarf:
        _body(0, c.skin);
        both(cv, 'M 3 100 C 5 88 16 83.2 30 80.8 C 31.4 87 30 94 27 100 Z', fill(c.hair));
        cv.drawPath(svg('M 36.6 75 Q 50 81.6 63.4 75 L 64.6 81.6 Q 50 89 35.4 81.6 Z'), fill(o));
        cv.drawPath(svg('M 55.6 83.6 L 59.6 99 L 65.2 97 L 60.6 82.2 Z'), fill(o));
        final knit = line(oD, 0.6);
        for (final x in [40.0, 45.0, 50.0, 55.0, 60.0]) {
          cv.drawLine(Offset(x, 78 + (x - 50).abs() * -0.12 + 1.8), Offset(x, 84 - (x - 50).abs() * 0.12), knit);
        }
      case Outfit.bandana:
        _body(0, c.skin);
        cv.drawPath(svg('M 40 79 C 44 86 56 86 60 79 L 62 100 L 38 100 Z'), fill(c.light ?? Colors.white));
        cv.drawPath(svg('M 35.6 78.4 Q 50 85.6 64.4 78.4 L 62.6 82.6 L 50 97 L 37.4 82.6 Z'), fill(o));
        for (final d in const [Offset(42, 84), Offset(50, 88), Offset(58, 84), Offset(46.4, 92), Offset(53.6, 92), Offset(50, 82.6)]) {
          cv.drawCircle(d, 0.9, fill(a));
        }
      case Outfit.tank:
        _body(0, c.skin);
        cv.drawPath(svg('M 38 80 C 42 88 58 88 62 80 L 64 100 L 36 100 Z'), fill(c.light ?? c.skin));
        cv.drawPath(
          svg('M 27 100 L 29 89 C 30 85.6 32 83.4 35 82.4 L 38.4 82 C 40.4 88.4 59.6 88.4 61.6 82 L 65 82.4 C 68 83.4 70 85.6 71 89 L 73 100 Z'),
          fill(o),
        );
        cv.drawPath(svg('M 38.4 82 C 40.4 88.4 59.6 88.4 61.6 82'), line(a, 0.9));
        both(cv, 'M 35 82.4 C 32 83.4 30 85.6 29 89 L 27 100', line(a, 0.9));
    }
  }
}

// ==================================================================== 사람

class _BangSet {
  final List<double> pts; // 왼쪽 관자놀이 → 오른쪽 관자놀이 (가닥 끝과 사이를 번갈아)
  final double bend;
  final double sweep;
  final List<double>? crown; // 오른쪽 관자놀이 → 정수리 → 왼쪽 관자놀이 사이의 점 (없으면 둥글게)
  final double crownBend;
  const _BangSet(this.pts, {this.bend = 0.14, this.sweep = 0, this.crown, this.crownBend = 0.1});
}

const _bangs = {
  Bangs.messy: _BangSet([
    26.0, 46, 28.6, 36.5, 30.4, 47.5, 33.8, 33.5, 37.4, 44.5, 40.8, 32.0, 44.0, 46.8, 47.0, 31.0, 51.6, 42.6, //
    54.4, 31.4, 58.8, 45.4, 61.6, 32.4, 65.4, 43.0, 67.8, 34.6, 70.6, 47.4, 74.0, 46,
  ], sweep: 0.6),
  Bangs.straight: _BangSet([
    26.0, 46, 27.4, 41.6, 29.0, 44.0, 31.4, 41.2, 34.2, 43.8, 36.8, 40.8, 39.6, 43.6, 42.4, 40.6, 45.2, 43.4, //
    48.0, 40.4, 50.8, 43.4, 53.6, 40.6, 56.4, 43.6, 59.2, 40.8, 62.0, 43.8, 64.8, 41.0, 67.4, 44.0, 69.8, 41.4, //
    72.6, 44.4, 74.0, 46,
  ], bend: 0.1),
  Bangs.side: _BangSet([
    26.0, 46, 28.4, 37.0, 30.2, 46.0, 33.0, 34.0, 35.6, 42.0, 38.6, 30.0, 47.0, 40.5, 42.8, 30.4, 54.6, 44.5, //
    48.4, 31.4, 61.6, 47.0, 55.0, 33.0, 67.6, 48.6, 61.6, 35.0, 72.0, 49.0, 74.0, 46,
  ], bend: 0.12, sweep: 0.8),
  Bangs.parted: _BangSet([
    26.0, 48, 28.0, 53.0, 29.6, 38.0, 33.6, 47.0, 36.4, 34.0, 40.2, 42.4, 44.0, 31.0, 47.4, 36.6, 50.0, 28.0, //
    52.6, 36.6, 56.0, 31.0, 59.8, 42.4, 63.6, 34.0, 66.4, 47.0, 70.4, 38.0, 72.0, 53.0, 74.0, 48,
  ], bend: 0.16),
  Bangs.spiky: _BangSet(
    [
      25.4, 42, 27.4, 33.6, 28.4, 41.6, 31.6, 30.4, 34.0, 42.4, 37.8, 29.6, 42.6, 45.4, 44.6, 30.2, 50.6, 41.0, //
      52.4, 30.0, 58.6, 44.6, 59.6, 31.0, 65.6, 41.6, 66.6, 32.4, 71.8, 44.0, 74.6, 42,
    ],
    bend: 0.06,
    sweep: 0.8,
    crown: [
      80.8, 37.0, 76.2, 32.4, 83.4, 24.6, 74.4, 22.0, 77.6, 11.6, 66.8, 14.2, 65.6, 3.4, 57.4, 10.0, 48.6, 2.8, //
      44.2, 10.4, 34.2, 5.6, 33.8, 14.6, 23.2, 13.6, 26.4, 22.4, 17.6, 27.4, 23.6, 32.6, 19.0, 38.6,
    ],
    crownBend: 0.06,
  ),
  Bangs.neat: _BangSet([
    26.5, 42, 28.2, 34.6, 29.4, 39.8, 32.0, 30.4, 34.6, 37.0, 37.0, 28.6, 44.8, 40.2, 41.2, 29.6, 52.6, 43.4, //
    47.4, 31.0, 59.8, 45.6, 54.6, 32.6, 66.0, 46.0, 61.4, 34.6, 71.0, 46.4, 73.6, 42,
  ], bend: 0.12, sweep: 0.6),
  Bangs.slick: _BangSet([
    25.6, 44, 27.0, 34.0, 30.6, 27.6, 36.0, 24.4, 43.0, 23.0, 50.0, 22.6, 57.0, 23.0, 64.0, 24.4, 69.4, 27.6, //
    73.0, 34.0, 74.4, 44,
  ], bend: 0.04),
  Bangs.curly: _BangSet(
    [
      26.0, 46, 28.5, 38.5, 31.5, 45.0, 34.5, 35.6, 38.5, 43.0, 41.5, 33.6, 45.5, 41.6, 48.6, 33.0, 52.4, 40.6, //
      55.4, 33.2, 59.4, 42.0, 62.4, 34.8, 66.0, 43.4, 68.6, 37.4, 71.6, 45.6, 74.0, 46,
    ],
    bend: 0.3,
    crown: [
      78.4, 40, 77.4, 33, 79.6, 26.6, 75.4, 20.6, 74.6, 13.6, 67.6, 11.2, 63.6, 5.8, 56.4, 7.4, 50, 4.6, //
      43.6, 7.4, 36.4, 5.8, 32.4, 11.2, 25.4, 13.6, 24.6, 20.6, 20.4, 26.6, 22.6, 33, 21.6, 40,
    ],
    crownBend: 0.22,
  ),
  Bangs.curtain: _BangSet([
    26.0, 44, 27.6, 36.0, 29.6, 47.0, 32.6, 31.0, 37.4, 43.6, 41.4, 28.0, 45.4, 36.4, 49.4, 24.0, //
    54.6, 36.4, 58.6, 28.0, 62.6, 43.6, 67.4, 31.0, 70.4, 47.0, 72.4, 36.0, 74.0, 44,
  ], bend: 0.18),
};

class _HumanArt {
  final Canvas cv;
  final Character c;
  _HumanArt(this.cv, this.c)
    : f = c.female,
      skinShade = mix(c.skin, const Color(0xFFC0605A), 0.3),
      skinLine = mix(c.skin, const Color(0xFF4A2018), 0.6),
      hairDark = mix(c.hair, const Color(0xFF0A0610), 0.5),
      hairBack = mix(c.hair, const Color(0xFF0A0610), 0.24),
      shine = c.shine ?? mix(c.hair, Colors.white, 0.5),
      lash = mix(mix(c.hair, const Color(0xFF0A0610), 0.6), const Color(0xFF2A1416), 0.6);

  final bool f;
  final Color skinShade, skinLine, hairDark, hairBack, shine, lash;

  late final _BangSet bangSet = _bangs[c.bangs]!;
  late final Path front = _frontPath();
  late final Path face = svg(
    f
        ? 'M 29.5 36 C 29.5 47 31.8 55 37.4 61.4 C 41.6 66.2 46 70 50 71 C 54 70 58.4 66.2 62.6 61.4 C 68.2 55 70.5 47 70.5 36 C 70.5 20 29.5 20 29.5 36 Z'
        : 'M 29 36 C 29 48 30.8 56.5 35.8 62.5 C 40 67.5 45 71.6 50 72.2 C 55 71.6 60 67.5 64.2 62.5 C 69.2 56.5 71 48 71 36 C 71 19.5 29 19.5 29 36 Z',
  );

  bool has(Acc a) => c.acc.contains(a);

  void paint() {
    _backHair();
    _Clothes(cv, c, male: !f).back();
    _neck();
    _Clothes(cv, c, male: !f).front();
    if (c.back == Back.tied) _tiedTail();
    _ears();
    _face();
    _eyes();
    _noseMouth();
    _faceMarks();
    if (has(Acc.catEars)) _catEars();
    _frontHair();
    _sideLocks();
    _headAcc();
  }

  // ---------------------------------------------------------------- 머리카락

  Path _frontPath() {
    final pts = bangSet.pts;
    final p = strandEdge(pts, bend: bangSet.bend, sweep: bangSet.sweep);
    final sx = pts[0], sy = pts[1], ex = pts[pts.length - 2], ey = pts[pts.length - 1];
    final crown = bangSet.crown;
    if (crown != null) {
      p.extendWithPath(strandEdge([ex, ey, ...crown, sx, sy], bend: bangSet.crownBend), Offset.zero);
    } else if (f) {
      p
        ..cubicTo(ex + 4, 21, 64, 9.5, 50, 9.5)
        ..cubicTo(36, 9.5, sx - 4, 21, sx, sy);
    } else {
      // 남자: 정수리를 조금 높고 한쪽으로 쏠리게 (바가지 머리처럼 보이지 않게)
      p
        ..cubicTo(ex + 5.6, 25, 71, 8.4, 53, 7.6)
        ..cubicTo(37, 7.0, sx - 6, 19, sx, sy);
    }
    p.close();
    return p;
  }

  Paint get _hairFill => vgrad([mix(c.hair, Colors.white, 0.1), c.hair, mix(c.hair, Colors.black, 0.16)], 10, 48, [0, 0.55, 1]);

  void _backHair() {
    final p = switch (c.back) {
      Back.none => null,
      Back.short || Back.ponytail || Back.tied || Back.bun => 'M 26 34 C 23.4 42 24.2 50 26.4 56 L 73.6 56 C 75.8 50 76.6 42 74 34 Z',
      Back.bob =>
        'M 25 30 C 20 40 19.6 56 21.4 66 C 22.2 70 21 73 19.4 75.6 C 23.2 75.4 25.8 74 27.4 72.4 C 28.2 75 30.4 76.6 33.2 77 C 32.6 74.4 33 72 34 70 L 66 70 C 67 72 67.4 74.4 66.8 77 C 69.6 76.6 71.8 75 72.6 72.4 C 74.2 74 76.8 75.4 80.6 75.6 C 79 73 77.8 70 78.6 66 C 80.4 56 80 40 75 30 Z',
      Back.long =>
        'M 25.5 28 C 17.5 42 15.5 60 16 78 C 16.2 88 14.6 95 12.6 100 L 87.4 100 C 85.4 95 83.8 88 84 78 C 84.5 60 82.5 42 74.5 28 Z',
      Back.wavy =>
        'M 25.5 28 C 18 36 13.5 46 16.5 55 C 19.5 63 12.5 68 13.5 77 C 14.5 85 9.5 91 10.5 100 L 89.5 100 C 90.5 91 85.5 85 86.5 77 C 87.5 68 80.5 63 83.5 55 C 86.5 46 82 36 74.5 28 Z',
      Back.twintails => 'M 26 34 C 23.4 42 24.2 50 26.4 56 L 73.6 56 C 75.8 50 76.6 42 74 34 Z',
      Back.spiky =>
        'M 25 34 L 18.4 46.6 L 24 45.4 L 19.6 56.4 L 26.2 52 L 24.2 61.4 L 30.4 54.6 L 69.6 54.6 L 75.8 61.4 L 73.8 52 L 80.4 56.4 L 76 45.4 L 81.6 46.6 L 75 34 Z',
    };
    final paint = vgrad([hairBack, mix(hairBack, Colors.black, 0.25)], 20, 100);
    final edge = line(hairDark.withValues(alpha: 0.7), 0.6);
    if (c.back == Back.ponytail) {
      final tail = svg('M 64 16 C 78 10 91 20 90 38 C 89.4 52 84 64 88 80 C 80 76 74.4 64 74.6 52 C 74.8 40 72.4 28 64 22 Z');
      cv.drawPath(tail, paint);
      cv.drawPath(tail, edge);
      cv.drawPath(svg('M 79 24 C 84 36 83 50 81 62'), line(hairDark.withValues(alpha: 0.5), 0.5));
    }
    if (c.back == Back.twintails) {
      final tail = svg('M 27 22 C 15 22 7 38 8.6 56 C 9.8 70 6.6 84 10.6 98 C 15 90 19.4 80 20.4 66 C 21.4 52 24.6 40 31 31 Z');
      for (final t in [tail, mirrored(tail)]) {
        cv.drawPath(t, paint);
        cv.drawPath(t, edge);
      }
      both(cv, 'M 16 40 C 12.6 52 13.6 66 12.4 84', line(hairDark.withValues(alpha: 0.5), 0.5));
    }
    if (c.back == Back.bun) {
      cv.drawCircle(const Offset(50, 9.6), 7.2, fill(c.hair));
      cv.drawCircle(const Offset(50, 9.6), 7.2, edge);
      cv.drawPath(svg('M 45 7 Q 50 4 55 7'), line(hairDark.withValues(alpha: 0.5), 0.5));
      cv.drawLine(const Offset(40.6, 12.6), const Offset(59.4, 6.6), line(c.accent, 1.2)); // 동곳
    }
    if (p != null) {
      final path = svg(p);
      cv.drawPath(path, paint);
      cv.drawPath(path, edge);
      if (c.back == Back.long || c.back == Back.wavy) {
        final s = line(hairDark.withValues(alpha: 0.45), 0.5);
        both(cv, 'M 21 50 C 19 64 19.6 80 17.6 96', s);
        both(cv, 'M 24.6 62 C 23.6 74 24.4 86 22.6 98', s);
      }
    }
  }

  void _tiedTail() {
    final t = svg('M 61.5 60 C 67.5 68 70.2 80 68.6 100 L 61.4 100 C 63.2 86 62.6 75 57.6 66 Z');
    cv.drawPath(t, vgrad([c.hair, hairBack], 60, 100));
    cv.drawPath(t, line(hairDark, 0.5));
    cv.drawPath(svg('M 63.6 72 C 65.4 80 65.8 88 64.8 98'), line(hairDark.withValues(alpha: 0.5), 0.45));
    cv.drawPath(svg('M 59.4 65.4 L 63.8 62.6 L 65 64.6 L 60.6 67.4 Z'), fill(c.accent));
  }

  void _frontHair() {
    cv.drawPath(front, _hairFill);
    cv.save();
    cv.clipPath(front);
    // 윤기: 정수리를 따라 도는 띠(천사 고리)를 몇 조각으로 끊어서. 빛이 왼쪽 위에서 오므로 왼쪽이 더 밝다
    const ring = Rect.fromLTRB(29.5, 17, 70.5, 44);
    for (final seg in const [(-2.5, -2.05, 0.75), (-1.95, -1.5, 0.65), (-1.38, -1.02, 0.45), (-0.9, -0.66, 0.3)]) {
      cv.drawArc(
        ring,
        seg.$1,
        seg.$2 - seg.$1,
        false,
        line(shine.withValues(alpha: seg.$3 * 0.8), 2.4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5),
      );
    }
    // 가닥 사이 선
    final strand = line(hairDark.withValues(alpha: 0.45), 0.5);
    final pts = bangSet.pts;
    for (var i = 2; i < pts.length - 2; i += 2) {
      final x = pts[i], y = pts[i + 1];
      if (y < pts[i - 1] && y < pts[i + 3]) {
        final p = Path()
          ..moveTo(x, y)
          ..quadraticBezierTo(x + (50 - x) * 0.04, y - 5, x + (50 - x) * 0.14, y - 10);
        cv.drawPath(p, strand);
      }
    }
    cv.restore();
    cv.drawPath(front, line(hairDark, 0.6));
  }

  void _sideLocks() {
    String? d;
    if (f) {
      d = switch (c.back) {
        Back.long || Back.wavy => c.bangs == Bangs.straight
            ? 'M 25.2 40 C 25 50 25 60 25.4 70 L 32.2 70.4 C 31.8 60 31.8 52 32.4 44 Z'
            : 'M 25.2 39 C 22.8 56 23.6 72 27.6 88 C 28.8 74 30 60 32 46 Z',
        Back.short => 'M 26 40 C 25.4 46 26.2 52 28.2 57 C 28.8 52 29.6 47 30.8 43 Z',
        _ => 'M 25.4 39 C 24 51 25.8 61 30.4 69 C 30.4 61 30.8 53 32.2 45 Z',
      };
    } else if (c.bangs != Bangs.slick) {
      d = 'M 26 40 C 25.6 46 26.4 51 28.4 55.4 C 29 51 29.6 46 30.6 42 Z';
    } else {
      d = 'M 26.6 40 C 26.4 45 27 49 28.4 52 C 28.8 48 29.4 45 30.2 42 Z';
    }
    final p = svg(d);
    final paint = vgrad([c.hair, mix(c.hair, Colors.black, 0.18)], 38, 88);
    // 귀걸이를 한 사람은 오른쪽 머리를 귀 뒤로 넘겨서 귀와 귀걸이가 보이게
    for (final s in [p, if (!has(Acc.hoops)) mirrored(p)]) {
      cv.drawPath(s, paint);
      cv.drawPath(s, line(hairDark, 0.5));
    }
  }

  // ---------------------------------------------------------------- 몸과 얼굴

  void _neck() {
    cv.drawPath(
      svg(f ? 'M 44.6 58 L 44.3 79.4 Q 50 81.2 55.7 79.4 L 55.4 58 Z' : 'M 42.6 58 L 41.8 78.6 Q 50 81.2 58.2 78.6 L 57.4 58 Z'),
      fill(c.skin),
    );
    cv.drawPath(
      svg(
        f
            ? 'M 44.4 63 C 46 68.4 48 70.6 50 70.6 C 52 70.6 54 68.4 55.6 63 L 55.6 71 C 54 74.6 52 75.6 50 75.6 C 48 75.6 46 74.6 44.4 71 Z'
            : 'M 42.4 63 C 45 69.6 48 72.2 50 72.2 C 52 72.2 55 69.6 57.6 63 L 57.8 72 C 55.4 76 52.6 77.2 50 77.2 C 47.4 77.2 44.6 76 42.2 72 Z',
      ),
      fill(skinShade),
    );
  }

  void _ears() {
    final ear = f
        ? 'M 30.8 42.4 C 27.4 40.6 25.6 43.4 26.2 47.4 C 26.8 51 28.6 53.2 31 52.6 Z'
        : 'M 30.4 41.6 C 26.6 39.6 24.4 42.8 25 47.2 C 25.6 51.4 27.8 54.2 30.6 53.6 Z';
    both(cv, ear, fill(c.skin));
    both(cv, ear, line(skinLine.withValues(alpha: 0.5), 0.4));
    both(cv, f ? 'M 29.6 44.6 C 28 44.6 27.8 47.4 29 49.6' : 'M 29.2 44 C 27.4 44 27 47.4 28.4 50', line(skinShade, 0.6));
  }

  void _face() {
    cv.drawPath(face, vgrad([mix(c.skin, Colors.white, 0.12), c.skin], 30, 70));
    cv.save();
    cv.clipPath(face);
    final shade = Path.combine(PathOperation.difference, face, face.shift(const Offset(-2.8, -1.4)));
    cv.drawPath(shade, fill(skinShade.withValues(alpha: 0.5)));
    cv.drawPath(front.shift(const Offset(0.8, 2.6)), fill(skinShade.withValues(alpha: 0.85)));
    cv.restore();
    cv.drawPath(
      svg(
        f
            ? 'M 29.6 42 C 30 49 31.8 55 37.4 61.4 C 41.6 66.2 46 70 50 71 C 54 70 58.4 66.2 62.6 61.4 C 68.2 55 70 49 70.4 42'
            : 'M 29.1 42 C 29.6 50 31 56.5 35.8 62.5 C 40 67.5 45 71.6 50 72.2 C 55 71.6 60 67.5 64.2 62.5 C 69 56.5 70.4 50 70.9 42',
      ),
      line(skinLine.withValues(alpha: 0.55), 0.55),
    );
    // 볼 홍조
    final blush = Paint()
      ..color = const Color(0xFFFF7A84).withValues(alpha: f ? 0.42 : 0.16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
    cv.drawOval(Rect.fromCenter(center: const Offset(36.6, 58.8), width: 8.6, height: 4), blush);
    cv.drawOval(Rect.fromCenter(center: const Offset(63.4, 58.8), width: 8.6, height: 4), blush);
  }

  void _eyes() {
    final center = f ? const Offset(40.0, 50.6) : const Offset(40.2, 50.2);
    for (final m in [false, true]) {
      cv.save();
      if (m) {
        cv.translate(100, 0);
        cv.scale(-1, 1);
      }
      cv.translate(center.dx, center.dy);
      cv.rotate(c.tilt);
      _eye();
      cv.restore();
    }
  }

  void _eye() {
    final light = c.hair.computeLuminance() > 0.55;
    final brow = mix(c.hair, const Color(0xFF1A1010), light ? 0.32 : 0.5);
    if (f) {
      cv.drawPath(svg('M -6.8 -10.6 Q -2 -13 5 -11.2'), line(brow, 0.9));
      // 눈두덩이 화장 (살짝 붉게)
      cv.drawPath(
        svg('M -7.4 -1.8 C -5.4 -8.8 2.4 -9.6 6.4 -3.8'),
        line(const Color(0xFFE07A7A).withValues(alpha: 0.32), 2.6)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.1),
      );
    } else {
      cv.drawPath(svg('M -7.6 -8.8 Q -2 -11.8 5.8 -10.6 L 5.6 -9 Q -2 -9.8 -7.2 -7.4 Z'), fill(brow));
    }
    cv.drawPath(
      svg(f ? 'M -5.8 -6.2 Q -0.6 -9.2 4.8 -5.6' : 'M -6 -4.4 Q -0.6 -7 5 -4'),
      line(skinLine.withValues(alpha: 0.45), 0.45),
    );
    final sclera = svg(
      f
          ? 'M -6.8 -0.6 C -5 -5.8 1.8 -6.6 5.8 -2.8 C 5.6 2 2.6 5.6 -0.8 5.6 C -4 5.6 -6.2 2.8 -6.8 -0.6 Z'
          : 'M -6.6 0.2 C -4.6 -3.8 1.8 -4.6 6 -1.6 C 5.2 1.6 2 3.4 -0.6 3.4 C -3.8 3.4 -5.8 2 -6.6 0.2 Z',
    );
    cv.drawPath(sclera, vgrad([const Color(0xFFD5DCEA), Colors.white], -5, 3));
    cv.save();
    cv.clipPath(sclera);
    final ir = f
        ? Rect.fromCenter(center: const Offset(-0.4, 0.4), width: 8.8, height: 11)
        : Rect.fromCenter(center: const Offset(-0.2, 0.1), width: 7.0, height: 8.2);
    cv.drawOval(
      ir,
      Paint()
        ..shader = ui.Gradient.linear(ir.topCenter, ir.bottomCenter, [
          mix(c.eyes, Colors.black, 0.62),
          c.eyes,
          mix(c.eyes, Colors.white, 0.45),
        ], [0, 0.55, 1]),
    );
    cv.drawOval(ir, line(mix(c.eyes, Colors.black, 0.7), 0.5));
    cv.drawOval(
      Rect.fromCenter(center: ir.center.translate(0, -0.3), width: ir.width * 0.42, height: ir.height * 0.5),
      fill(mix(c.eyes, Colors.black, 0.82)),
    );
    cv.drawOval(
      Rect.fromCenter(center: ir.center.translate(0, ir.height * 0.28), width: ir.width * 0.62, height: ir.height * 0.26),
      fill(mix(c.eyes, Colors.white, 0.6).withValues(alpha: 0.7)),
    );
    cv.drawRect(
      const Rect.fromLTRB(-8, -7, 8, -0.6),
      vgrad([mix(c.eyes, Colors.black, 0.5).withValues(alpha: 0.6), mix(c.eyes, Colors.black, 0.5).withValues(alpha: 0)], -4.6, -0.6),
    );
    cv.drawCircle(ir.center.translate(-1.9, -1.9), f ? 1.55 : 1.2, fill(Colors.white));
    cv.drawCircle(ir.center.translate(1.6, 2.4), f ? 0.75 : 0.6, fill(Colors.white.withValues(alpha: 0.9)));
    cv.restore();
    cv.drawPath(
      svg(
        f
            ? 'M -7.6 -1 C -5.6 -7.2 2 -8 6.3 -3.1 L 5.8 -2.3 C 2 -6.2 -4.6 -5.6 -6.6 0.2 Z'
            : 'M -7.4 0.4 C -5 -4.6 2.2 -5.6 6.6 -2 L 6 -1 C 2 -4 -4.4 -3.2 -6.4 1.2 Z',
      ),
      fill(lash),
    );
    if (f) {
      // 바깥쪽 속눈썹 두 가닥
      cv.drawPath(svg('M -6.2 -2.8 L -9.8 -4.4 L -7.2 -0.6 Z'), fill(lash));
      cv.drawPath(svg('M -5 -4.6 L -8 -7.2 L -3.8 -5.4 Z'), fill(lash));
      cv.drawPath(svg('M -5.8 2.6 Q -3.6 5.6 0 5.7'), line(lash.withValues(alpha: 0.55), 0.5));
      cv.drawPath(svg('M -6.4 1.6 L -7.4 2.6'), line(lash.withValues(alpha: 0.5), 0.4));
    } else {
      cv.drawPath(svg('M -5.6 2 Q -2.6 3.9 1.8 3.4'), line(lash.withValues(alpha: 0.45), 0.5));
    }
  }

  void _noseMouth() {
    final nose = line(skinLine.withValues(alpha: 0.55), 0.55);
    if (f) {
      cv.drawPath(svg('M 50.8 57.4 Q 51.6 58.8 50.4 59.6'), nose);
      // 살짝 웃는 입: 입꼬리가 올라간 선 + 아랫입술
      cv.drawPath(svg('M 47.8 65.3 Q 50 67.6 52.2 65.3 Q 50 66.1 47.8 65.3 Z'), fill(const Color(0xFFE88488).withValues(alpha: 0.85)));
      cv.drawPath(svg('M 46.6 63.9 Q 50 66.1 53.4 63.9'), line(mix(c.skin, const Color(0xFF8A3A3A), 0.62), 0.65));
      cv.drawOval(Rect.fromCenter(center: const Offset(50.7, 66.4), width: 1.4, height: 0.6), fill(Colors.white.withValues(alpha: 0.6)));
    } else {
      cv.drawPath(svg('M 51.8 50.8 Q 52.4 54 51.8 57.2'), line(skinShade.withValues(alpha: 0.6), 0.8));
      cv.drawPath(svg('M 51.2 55.2 L 51.8 58.6 Q 51.2 59.6 49.8 59.4'), nose);
      cv.drawPath(svg('M 47.2 65.4 Q 50 66.2 52.8 65.1'), line(mix(c.skin, const Color(0xFF6A2A2A), 0.6), 0.7));
      cv.drawPath(svg('M 48.6 67.6 Q 50 68.2 51.4 67.6'), line(skinShade.withValues(alpha: 0.7), 0.5));
    }
  }

  /// 얼굴 위에 그리는 것: 흉터, 반창고, 점, 주름, 수염
  void _faceMarks() {
    if (has(Acc.scar)) {
      final s = line(const Color(0xFFB0444A).withValues(alpha: 0.75), 0.8);
      cv.drawLine(const Offset(37.6, 41.6), const Offset(41.4, 58.4), s);
      for (final t in [0.3, 0.55, 0.8]) {
        final p = Offset(37.6 + 3.8 * t, 41.6 + 16.8 * t);
        cv.drawLine(p.translate(-1.2, 0.3), p.translate(1.2, -0.3), line(const Color(0xFFB0444A).withValues(alpha: 0.6), 0.5));
      }
    }
    if (has(Acc.bandaid)) {
      cv.save();
      cv.translate(63.6, 60.4);
      cv.rotate(-0.4);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 7.4, height: 2.8), const Radius.circular(1.2));
      cv.drawRRect(r, fill(const Color(0xFFF4D6B4)));
      cv.drawRRect(r, line(const Color(0xFFC9A684), 0.35));
      cv.drawRect(Rect.fromCenter(center: Offset.zero, width: 2.6, height: 2.8), fill(const Color(0xFFE8C29C)));
      cv.restore();
    }
    if (has(Acc.noseBand)) {
      final r = RRect.fromLTRBR(45.4, 54.6, 54.6, 57.2, const Radius.circular(0.9));
      cv.drawRRect(r, fill(const Color(0xFFF7F2EA)));
      cv.drawRRect(r, line(const Color(0xFFC9BBA8), 0.35));
    }
    if (has(Acc.mole)) cv.drawCircle(const Offset(63.8, 57.8), 0.5, fill(skinLine));
    if (has(Acc.wrinkles)) {
      final w = line(skinLine.withValues(alpha: 0.45), 0.45);
      both(cv, 'M 32.6 49.4 L 30.6 48.4', w);
      both(cv, 'M 32.8 51.6 L 30.8 52.6', w);
      both(cv, 'M 44.4 58 Q 43.4 61.6 44.8 64.4', w);
      cv.drawPath(svg('M 41 31.4 Q 50 29.6 59 31.4'), w);
      cv.drawPath(svg('M 43 34 Q 50 32.6 57 34'), w);
    }
    if (has(Acc.beard)) {
      final b = fill(mix(c.hair, Colors.white, 0.1));
      final edge = line(hairDark.withValues(alpha: 0.5), 0.45);
      final beard = svg('M 31.4 54 C 32 64 40 74 50 75.4 C 60 74 68 64 68.6 54 C 66 60 62 66 58 67.4 C 55 66 52.6 65.8 50 66.8 C 47.4 65.8 45 66 42 67.4 C 38 66 34 60 31.4 54 Z');
      final goatee = svg('M 44 70 C 45 78 47 86 50 94 C 53 86 55 78 56 70 Z');
      cv.drawPath(goatee, b);
      cv.drawPath(goatee, edge);
      cv.drawPath(beard, b);
      cv.drawPath(beard, edge);
      final must = svg('M 43.2 63.8 C 45.6 61.4 48.6 61.6 50 62.8 C 51.4 61.6 54.4 61.4 56.8 63.8 C 54.4 63.6 51.6 64 50 64.6 C 48.4 64 45.6 63.6 43.2 63.8 Z');
      cv.drawPath(must, b);
      cv.drawPath(must, edge);
    }
  }

  void _catEars() {
    final ear = svg('M 31 21 L 27 4.6 L 42 14.4 Z');
    for (final e in [ear, mirrored(ear)]) {
      cv.drawPath(e, fill(c.hair));
      cv.drawPath(e, line(hairDark, 0.6));
    }
    both(cv, 'M 31.4 17.6 L 29.4 9 L 37.6 14.6 Z', fill(const Color(0xFFF7A9B4)));
  }

  /// 머리 위에 그리는 것: 머리띠, 헤드폰, 리본, 핀, 귀걸이, 안경
  void _headAcc() {
    if (has(Acc.headband)) {
      final band = svg('M 25.2 33.4 Q 50 25 74.8 33.4 L 75 38.2 Q 50 30.2 25 38.2 Z');
      final col = c.accent == const Color(0xFF1E1E24) ? const Color(0xFFD8343E) : c.accent;
      cv.drawPath(svg('M 25.6 34.6 C 20 36.6 15 41.4 11.6 48 L 15 49 C 18 44 22 40 26 38 Z'), fill(mix(col, Colors.black, 0.15)));
      cv.drawPath(svg('M 26 36 C 21.6 40 19.4 45.6 18.6 52.6 L 21.6 52.4 C 22.4 46 24 41.4 27 38.6 Z'), fill(col));
      cv.drawPath(band, fill(col));
      cv.drawPath(band, line(mix(col, Colors.black, 0.35), 0.5));
    }
    if (c.back == Back.twintails) {
      for (final x in [26.4, 73.6]) {
        cv.drawCircle(Offset(x, 25.6), 2.6, fill(c.accent));
        cv.drawCircle(Offset(x - 0.8, 24.8), 0.9, fill(Colors.white.withValues(alpha: 0.7)));
      }
    }
    if (c.back == Back.ponytail) {
      cv.drawOval(Rect.fromCenter(center: const Offset(66.6, 17.8), width: 5, height: 3.4), fill(const Color(0xFF2E3F7A)));
    }
    if (has(Acc.headphones)) {
      final dark = mix(c.accent, Colors.black, 0.7);
      cv.drawPath(svg('M 21.6 44 C 19.6 19 33.6 6.4 50 6.4 C 66.4 6.4 80.4 19 78.4 44'), line(dark, 3.4));
      cv.drawPath(svg('M 23.4 30 C 26 16 36 9.4 50 9.4'), line(Colors.white.withValues(alpha: 0.25), 0.8));
      for (final r in [
        RRect.fromLTRBR(16.2, 38.6, 27.4, 56.4, const Radius.circular(4.4)),
        RRect.fromLTRBR(72.6, 38.6, 83.8, 56.4, const Radius.circular(4.4)),
      ]) {
        cv.drawRRect(r, fill(dark));
        cv.drawRRect(r.deflate(1.6), fill(c.accent));
        cv.drawRRect(r.deflate(1.6), line(Colors.white.withValues(alpha: 0.4), 0.5));
      }
    }
    if (has(Acc.ribbon)) {
      both(cv, 'M 66 18 C 62 10 56 12 57 17 C 58 21 63 20 66 18 Z', fill(c.accent));
      cv.drawCircle(const Offset(66, 18), 1.8, fill(mix(c.accent, Colors.black, 0.2)));
    }
    if (has(Acc.star)) _star(const Offset(33.6, 30.4), 3.6, const Color(0xFFFFD84A));
    if (has(Acc.flower)) {
      const center = Offset(31.2, 28.6);
      for (var k = 0; k < 5; k++) {
        final a = k * 2 * math.pi / 5 - math.pi / 2;
        cv.drawCircle(center + Offset(math.cos(a), math.sin(a)) * 2.6, 2.2, fill(const Color(0xFFFFB7C9)));
      }
      cv.drawCircle(center, 1.4, fill(const Color(0xFFFFD84A)));
    }
    if (has(Acc.hoops)) {
      final hoop = Paint()
        ..shader = ui.Gradient.linear(const Offset(24, 54), const Offset(30, 61), [const Color(0xFFF4F6FA), const Color(0xFF9AA2B0)])
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9;
      cv.drawCircle(const Offset(72.2, 56.4), 2.8, hoop);
      cv.drawCircle(const Offset(72.0, 53.0), 0.7, fill(const Color(0xFFDDE1E8)));
    }
    if (has(Acc.studs)) {
      for (final x in [27.4, 72.6]) {
        cv.drawCircle(Offset(x, 53.2), 1.05, fill(const Color(0xFFE8EAF0)));
        cv.drawCircle(Offset(x - 0.3, 52.9), 0.4, fill(Colors.white));
      }
    }
    if (has(Acc.glasses)) {
      final frame = line(c.female ? const Color(0xFF3A2C4A) : const Color(0xFF2A2F3A), 0.85);
      final y = f ? 50.6 : 50.2;
      for (final x in [40.0, 60.0]) {
        final r = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: 15, height: 11), const Radius.circular(2.6));
        cv.drawRRect(r, fill(Colors.white.withValues(alpha: 0.1)));
        cv.drawRRect(r, frame);
        cv.drawLine(Offset(x - 4, y + 4), Offset(x - 1, y - 3.6), line(Colors.white.withValues(alpha: 0.55), 0.7));
      }
      cv.drawPath(svg('M 47.5 ${y - 1.2} Q 50 ${y - 2.4} 52.5 ${y - 1.2}'), frame);
      cv.drawLine(Offset(32.5, y - 1.6), Offset(28.6, y - 2.2), frame);
      cv.drawLine(Offset(67.5, y - 1.6), Offset(71.4, y - 2.2), frame);
    }
  }

  void _star(Offset c0, double r, Color col) {
    final p = Path();
    for (var k = 0; k < 10; k++) {
      final a = -math.pi / 2 + k * math.pi / 5;
      final rr = k.isEven ? r : r * 0.45;
      final pt = c0 + Offset(math.cos(a), math.sin(a)) * rr;
      if (k == 0) {
        p.moveTo(pt.dx, pt.dy);
      } else {
        p.lineTo(pt.dx, pt.dy);
      }
    }
    p.close();
    cv.drawPath(p, fill(col));
    cv.drawPath(p, line(mix(col, Colors.black, 0.3), 0.4));
  }
}

// ==================================================================== 동물

class _AnimalArt {
  final Canvas cv;
  final Character c;
  _AnimalArt(this.cv, this.c)
    : fur = c.skin,
      mark = c.hair,
      light = c.light ?? Colors.white,
      shade = mix(c.skin, const Color(0xFF5A2A10), 0.22),
      ink = mix(c.skin, _ink, 0.75);

  final Color fur, mark, light, shade, ink;
  Animal get kind => c.animal!;

  late final Path head = svg(switch (kind) {
    Animal.fox || Animal.cat || Animal.tiger || Animal.shiba =>
      'M 50 21.5 C 64.4 21.5 75.6 30.6 76.4 43.6 C 76.8 48.4 79.6 52.2 82.6 56.2 C 79 56.8 77 58 74.6 60.6 C 76 61.6 77 62.8 77.6 64.6 C 74 64.2 71 64.8 68.4 66.4 C 63 69.6 57 70.6 50 70.6 C 43 70.6 37 69.6 31.6 66.4 C 29 64.8 26 64.2 22.4 64.6 C 23 62.8 24 61.6 25.4 60.6 C 23 58 21 56.8 17.4 56.2 C 20.4 52.2 23.2 48.4 23.6 43.6 C 24.4 30.6 35.6 21.5 50 21.5 Z',
    _ =>
      'M 50 20.5 C 66.6 20.5 78.2 31 78.4 45.6 C 78.6 60 67.2 70.4 50 70.4 C 32.8 70.4 21.4 60 21.6 45.6 C 21.8 31 33.4 20.5 50 20.5 Z',
  });

  void paint() {
    // 목과 몸
    cv.drawPath(svg('M 40 60 L 39.6 80 Q 50 83 60.4 80 L 60 60 Z'), fill(fur));
    final clothes = _Clothes(cv, c, male: true);
    clothes.back();
    clothes.front();
    _ears();
    cv.drawPath(head, vgrad([mix(fur, Colors.white, 0.12), fur, mix(fur, Colors.black, 0.06)], 22, 70, [0, 0.6, 1]));
    cv.save();
    cv.clipPath(head);
    _markings();
    final sh = Path.combine(PathOperation.difference, head, head.shift(const Offset(-2.6, -1.6)));
    cv.drawPath(sh, fill(shade.withValues(alpha: 0.35)));
    cv.restore();
    cv.drawPath(head, line(mix(fur, Colors.black, 0.35), 0.55));
    _eyes();
    _muzzle();
    if (kind == Animal.panda) _chefHat();
  }

  void _ears() {
    switch (kind) {
      case Animal.bear || Animal.panda || Animal.tiger:
        final r = kind == Animal.tiger ? 7.4 : 8.8;
        final col = kind == Animal.panda ? mark : fur;
        final inner = kind == Animal.panda ? mix(mark, Colors.white, 0.18) : (kind == Animal.tiger ? light : shade);
        for (final x in [29.0, 71.0]) {
          final ctr = Offset(x, kind == Animal.tiger ? 26.4 : 25.0);
          cv.drawCircle(ctr, r, fill(col));
          cv.drawCircle(ctr, r, line(mix(col, Colors.black, 0.35), 0.5));
          cv.drawCircle(ctr.translate(x < 50 ? 0.6 : -0.6, 0.8), r * 0.56, fill(inner));
        }
        if (kind == Animal.tiger) both(cv, 'M 23.6 21 Q 28 18 33.6 20.6', line(mark, 1.4));
      case Animal.fox:
        final ear = svg('M 25.6 38 C 23.4 27 23.6 15 27.4 4.6 C 35.8 10 41.6 17 45 25 Z');
        for (final e in [ear, mirrored(ear)]) {
          cv.drawPath(e, fill(fur));
          cv.save();
          cv.clipPath(e);
          cv.drawRect(const Rect.fromLTRB(0, 0, 100, 13), fill(mark));
          cv.restore();
          cv.drawPath(e, line(mix(fur, Colors.black, 0.35), 0.5));
        }
        both(cv, 'M 28.8 31.4 C 27.8 23.6 28.2 16.8 29.8 11.4 C 34.6 15 37.8 19.4 39.8 24.2 Z', fill(light));
      case Animal.cat:
        final ear = svg('M 27 34 C 25.6 26 26.6 17.6 29.2 10.6 C 35.6 13.6 40.6 18 44 23.6 Z');
        for (final e in [ear, mirrored(ear)]) {
          cv.drawPath(e, fill(fur));
          cv.drawPath(e, line(mix(fur, Colors.black, 0.35), 0.5));
        }
        both(cv, 'M 30 29 C 29.6 23.6 30.2 19 31.4 15 C 35 17 37.6 19.6 39.8 22.8 Z', fill(const Color(0xFFF6A8AE)));
      case Animal.shiba:
        final ear = svg('M 26 36 C 25 28 26.6 19 30.4 12.4 C 36.6 15.6 41.4 20.4 44.6 26 Z');
        for (final e in [ear, mirrored(ear)]) {
          cv.drawPath(e, fill(fur));
          cv.drawPath(e, line(mix(fur, Colors.black, 0.35), 0.5));
        }
        both(cv, 'M 29.4 31 C 29 25 30 20 31.8 16.6 C 35.4 18.8 38.4 22 40.4 25.6 Z', fill(light));
    }
  }

  void _markings() {
    switch (kind) {
      case Animal.panda:
        for (final m in [false, true]) {
          cv.save();
          cv.translate(m ? 60.6 : 39.4, 48);
          cv.rotate(m ? -0.45 : 0.45);
          cv.drawOval(Rect.fromCenter(center: Offset.zero, width: 12.6, height: 15.4), fill(mark));
          cv.restore();
        }
        cv.drawOval(Rect.fromCenter(center: const Offset(50, 59.6), width: 18, height: 12.6), fill(Colors.white));
      case Animal.fox:
        cv.drawPath(
          svg(
            'M 18 54 C 26 60 35 60.6 41.6 57.4 C 44.6 59.6 47.4 60.2 50 60.2 C 52.6 60.2 55.4 59.6 58.4 57.4 C 65 60.6 74 60 82 54 C 80 64 72 70 62 71.4 C 58 72.2 54 72.4 50 72.4 C 46 72.4 42 72.2 38 71.4 C 28 70 20 64 18 54 Z',
          ),
          fill(light),
        );
      case Animal.shiba:
        cv.drawPath(
          svg('M 18 52 C 28 58 36 58.6 42.6 55.6 C 44 54.6 47 54 50 54 C 53 54 56 54.6 57.4 55.6 C 64 58.6 72 58 82 52 C 80 64 70 71 50 71.4 C 30 71 20 64 18 52 Z'),
          fill(light),
        );
        for (final x in [39.6, 60.4]) {
          cv.drawOval(Rect.fromCenter(center: Offset(x, 38.4), width: 4.8, height: 3), fill(light));
        }
      case Animal.cat || Animal.tiger:
        final m = fill(kind == Animal.tiger ? mark : mix(mark, fur, 0.1));
        cv.drawPath(svg('M 48.2 21 Q 50 27 50 32 Q 50 27 51.8 21 Z'), m);
        both(cv, 'M 40.6 22.6 Q 44.4 26.4 45.4 30.4 Q 43 27.4 38.6 24.8 Z', m);
        both(cv, 'M 20.6 46 Q 26.4 47.4 30.4 49.6 Q 26 49.6 21.4 49.4 Z', m);
        both(cv, 'M 21.6 52 Q 26.6 52.8 29.6 54.6 Q 26 54.8 22.4 55 Z', m);
        if (kind == Animal.tiger) {
          both(cv, 'M 33.4 24.6 Q 36.6 28 37 32 Q 34.6 29.6 31.4 27.4 Z', m);
          cv.drawPath(
            svg('M 24 56 C 31 62 41 63 50 60.4 C 59 63 69 62 76 56 C 76 64 68 71 50 71.4 C 32 71 24 64 24 56 Z'),
            fill(light),
          );
          for (final x in [38.0, 62.0]) {
            cv.drawOval(Rect.fromCenter(center: Offset(x, 39.4), width: 6.4, height: 3.2), fill(light));
          }
        } else {
          cv.drawOval(Rect.fromCenter(center: const Offset(50, 60.4), width: 21, height: 13), fill(light));
        }
      case Animal.bear:
        cv.drawOval(Rect.fromCenter(center: const Offset(50, 59.4), width: 21, height: 15.6), fill(light));
    }
  }

  void _eyes() {
    final narrow = c.tilt > 0;
    for (final m in [false, true]) {
      cv.save();
      if (m) {
        cv.translate(100, 0);
        cv.scale(-1, 1);
      }
      cv.translate(39.4, 47.4);
      cv.rotate(c.tilt);
      final r = Rect.fromCenter(center: Offset.zero, width: 7.2, height: 8.8);
      if (kind == Animal.panda) cv.drawOval(r.inflate(1.2), fill(Colors.white));
      cv.drawOval(
        r,
        Paint()
          ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
            mix(c.eyes, Colors.black, 0.55),
            c.eyes,
            mix(c.eyes, Colors.white, 0.35),
          ], [0, 0.6, 1]),
      );
      if (kind == Animal.cat) {
        cv.drawOval(Rect.fromCenter(center: Offset.zero, width: 1.8, height: 6.6), fill(_ink));
      } else if (kind == Animal.tiger || kind == Animal.fox) {
        cv.drawOval(Rect.fromCenter(center: Offset.zero, width: 3.4, height: 4.2), fill(_ink));
      }
      cv.drawCircle(const Offset(-1.4, -1.9), 1.6, fill(Colors.white));
      cv.drawCircle(const Offset(1.4, 2.2), 0.75, fill(Colors.white.withValues(alpha: 0.9)));
      if (narrow) {
        // 눈꺼풀: 위쪽을 털 색으로 덮어 눈매를 날카롭게
        final lid = svg('M -5.6 -1.4 Q 0 -5.6 5.6 -2.6 L 5.6 -9 L -5.6 -9 Z');
        cv.drawPath(lid, fill(kind == Animal.tiger ? fur : fur));
        cv.drawPath(svg('M -5.6 -1.4 Q 0 -5.6 5.6 -2.6'), line(_ink, 1.0));
      } else {
        cv.drawPath(svg('M -4.4 -3.8 Q 0 -6.2 4.2 -4'), line(_ink.withValues(alpha: 0.85), 0.9));
      }
      cv.restore();
    }
  }

  void _muzzle() {
    final dark = kind == Animal.panda ? mark : _ink;
    if (kind == Animal.cat) {
      cv.drawPath(svg('M 48 55.4 L 52 55.4 L 50 57.6 Z'), fill(const Color(0xFFF08C98)));
      cv.drawPath(svg('M 50 57.6 L 50 58.8 M 50 58.8 Q 48.4 61 46.6 59.4 M 50 58.8 Q 51.6 61 53.4 59.4'), line(ink, 0.7));
    } else {
      final nose = svg('M 46.4 54.4 C 46.4 52.6 53.6 52.6 53.6 54.4 C 53.6 56.4 51.2 57.8 50 57.8 C 48.8 57.8 46.4 56.4 46.4 54.4 Z');
      cv.drawPath(nose, fill(dark));
      cv.drawOval(Rect.fromCenter(center: const Offset(48.8, 54), width: 2.4, height: 1.2), fill(Colors.white.withValues(alpha: 0.55)));
      if (kind == Animal.tiger) {
        cv.drawPath(svg('M 44.8 60 Q 50 67 55.2 60 Q 50 61.8 44.8 60 Z'), fill(const Color(0xFF8A2430)));
        cv.drawPath(svg('M 47 63.4 Q 50 65.8 53 63.4 Q 50 62.6 47 63.4 Z'), fill(const Color(0xFFF08C98)));
        both(cv, 'M 45.6 60.2 L 46.6 62.6 L 47.6 60.6 Z', fill(Colors.white));
        cv.drawPath(svg('M 50 57.8 L 50 60.4'), line(_ink, 0.7));
      } else {
        cv.drawPath(svg('M 50 57.8 L 50 59.8 M 50 59.8 Q 48 62.4 45.6 60.6 M 50 59.8 Q 52 62.4 54.4 60.6'), line(dark, 0.75));
      }
    }
    if (kind == Animal.cat || kind == Animal.tiger || kind == Animal.fox) {
      final w = line((kind == Animal.tiger ? _ink : ink).withValues(alpha: 0.55), 0.4);
      both(cv, 'M 38.6 58 L 25.6 56.4', w);
      both(cv, 'M 38.6 60 L 26.4 61.4', w);
    }
    final blush = Paint()
      ..color = const Color(0xFFFF7A8A).withValues(alpha: 0.42)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    cv.drawOval(Rect.fromCenter(center: const Offset(33.4, 56.6), width: 7, height: 3.4), blush);
    cv.drawOval(Rect.fromCenter(center: const Offset(66.6, 56.6), width: 7, height: 3.4), blush);
  }

  void _chefHat() {
    final hat = svg('M 37 24 C 30 17 35 7 42.6 9.4 C 44.6 3 55.4 3 57.4 9.4 C 65 7 70 17 63 24 L 62 29 L 38 29 Z');
    cv.drawPath(hat, vgrad([Colors.white, const Color(0xFFE4E6EC)], 4, 29));
    cv.drawPath(hat, line(const Color(0xFFA8ACB8), 0.5));
    cv.drawLine(const Offset(38.6, 25.6), const Offset(61.4, 25.6), line(const Color(0xFFC4C8D2), 0.5));
  }
}
