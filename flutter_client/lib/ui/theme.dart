import 'package:flutter/material.dart';

/// 온라인 보드게임(넷마블 마작 등) 느낌의 색과 입체 버튼. 글씨는 깔끔한 맑은 고딕.
class Palette {
  // 창 테두리와 제목 줄
  static const navy = Color(0xFF1E3B63);
  static const navyLight = Color(0xFF3C6797);
  static const frame = Color(0xFF29496F);

  // 패널
  static const panel = Color(0xFFD9E3EC);
  static const panelLight = Color(0xFFEEF3F8);
  static const panelLine = Color(0xFF7C97B2);
  static const infoBox = Color(0xFFA9C4DE);
  static const background = Color(0xFF2B4A70);

  // 글자
  static const ink = Color(0xFF1C2B3D);
  static const inkSoft = Color(0xFF4E6278);
  static const notice = Color(0xFF2752A0);

  // 게임판
  static const table = Color(0xFFC3D1DE);
  static const tableDark = Color(0xFF9DB4C9);
  static const felt = Color(0xFF9CB6CD);
  static const feltLight = Color(0xFFB6CADB);
  static const tableLine = Color(0xFF5E7C9A);

  // 타일
  static const blackTile = Color(0xFF2A2C30);
  static const blackSide = Color(0xFF0F1012);
  static const whiteTile = Color(0xFFF7F3E6);
  static const whiteSide = Color(0xFFBDB29A);
  static const revealed = Color(0xFFD23C2C); // 공개된 타일 표시
  static const selected = Color(0xFFFF3B30); // 고른 상대 타일
  static const turn = Color(0xFFFFC53D); // 지금 차례

  // 채팅: 내 말 초록, 다른 사람은 자리 순서대로 주황·보라·하늘
  static const mine = Color(0xFF1D8A4E);
  static const others = [Color(0xFFD4541F), Color(0xFF6A43C2), Color(0xFF1F7AC4), Color(0xFF6B7785)];

  /// 캐릭터 옷 색
  static const seats = [Color(0xFF3AA36B), Color(0xFFE0703F), Color(0xFF8063D6), Color(0xFF3C8DD6)];

  static Color chatColor(int index) => index < 0 ? mine : others[index.clamp(0, others.length - 1)];
}

/// 글씨체
class Fonts {
  static const body = 'Malgun Gothic'; // 맑은 고딕
  static const fallback = ['Apple SD Gothic Neo', 'Noto Sans KR', 'NanumGothic', 'sans-serif'];
  static const number = 'Segoe UI'; // 타일 숫자
}

TextStyle txt(double size, {Color color = Palette.ink, bool bold = false}) => TextStyle(
  fontFamily: Fonts.body,
  fontFamilyFallback: Fonts.fallback,
  fontSize: size,
  color: color,
  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
  height: 1.25,
);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: false,
    fontFamily: Fonts.body,
    fontFamilyFallback: Fonts.fallback,
    scaffoldBackgroundColor: Palette.background,
    colorScheme: ColorScheme.fromSeed(seedColor: Palette.navy, brightness: Brightness.light),
    visualDensity: VisualDensity.compact,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: Palette.ink, displayColor: Palette.ink),
    inputDecorationTheme: const InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: Palette.panelLine),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: Palette.panelLine),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(color: Palette.navy),
      ),
    ),
  );
}

/// 볼록한 테두리 - 옛날 윈도우 버튼 느낌
Border bevel({bool pressed = false, Color light = Colors.white, Color dark = const Color(0xFF5D7690)}) {
  final a = BorderSide(color: pressed ? dark : light, width: 1.5);
  final b = BorderSide(color: pressed ? light : dark, width: 1.5);
  return Border(top: a, left: a, bottom: b, right: b);
}

/// 작은 입체 버튼
class RetroButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final double? width;
  final double height;
  final bool primary; // 주황 강조 버튼
  final double fontSize;
  final bool faded; // 누를 수는 있지만 흐리게 (추리 노트로 보면 올 수 없는 숫자)

  const RetroButton(
    this.label, {
    super.key,
    this.onPressed,
    this.width,
    this.height = 26,
    this.primary = false,
    this.fontSize = 12,
    this.faded = false,
  });

  @override
  State<RetroButton> createState() => _RetroButtonState();
}

class _RetroButtonState extends State<RetroButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onPressed != null;
    final colors = widget.primary
        ? const [Color(0xFFFFE1A6), Color(0xFFF0A63A)]
        : const [Color(0xFFFDFEFF), Color(0xFFC4D3E2)];
    // 너비를 안 주면 글자만큼만 (alignment를 쓰면 줄 전체로 늘어나서 Center(widthFactor: 1)로 가운데 맞춤)
    final box = Container(
      width: widget.width,
      height: widget.height,
      padding: EdgeInsets.symmetric(horizontal: (widget.width ?? 99) < 50 ? 1 : 8), // 좁은 숫자 버튼은 여백 없이
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: on && !widget.faded
              ? (_down ? colors.reversed.toList() : colors)
              : const [Color(0xFFE6EAEE), Color(0xFFCDD4DB)],
        ),
        border: bevel(pressed: _down), // 색이 다른 테두리라 모서리는 둥글게 하지 않는다
      ),
      child: Center(
        widthFactor: 1,
        child: Text(
          widget.label,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: txt(widget.fontSize, bold: true, color: on && !widget.faded ? Palette.ink : const Color(0xFF9AA6B2)),
        ),
      ),
    );
    if (!on) return box;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onPressed,
        child: box,
      ),
    );
  }
}

/// 남색 제목 줄
class TitleStrip extends StatelessWidget {
  final String text;
  final double height;
  final bool center;
  const TitleStrip(this.text, {super.key, this.height = 22, this.center = false});

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    alignment: center ? Alignment.center : Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: const BoxDecoration(gradient: LinearGradient(colors: [Palette.navy, Palette.navyLight])),
    child: Text(text, style: txt(12, bold: true, color: Colors.white)),
  );
}

/// 테두리 있는 상자
class RetroBox extends StatelessWidget {
  final String? title;
  final Widget child;
  final Color color;
  final EdgeInsets padding;
  const RetroBox({
    super.key,
    this.title,
    required this.child,
    this.color = Colors.white,
    this.padding = const EdgeInsets.all(6),
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: Palette.panelLine),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) TitleStrip(title!, height: 20, center: true),
        Expanded(
          child: Padding(padding: padding, child: child),
        ),
      ],
    ),
  );
}

/// 창 모양 대화상자
class RetroWindow extends StatelessWidget {
  final String title;
  final Widget child;
  final double width;
  const RetroWindow({super.key, required this.title, required this.child, this.width = 360});

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    decoration: BoxDecoration(
      color: Palette.panel,
      border: Border.all(color: Palette.frame, width: 2),
      boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 0, offset: Offset(4, 4))],
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TitleStrip(title, height: 24),
        Padding(padding: const EdgeInsets.all(12), child: child),
      ],
    ),
  );
}

/// 다빈치코드 로고: 다섯 글자를 같은 크기·같은 글씨로
class Logo extends StatelessWidget {
  final double size;
  const Logo({super.key, this.size = 28});

  @override
  Widget build(BuildContext context) => Text(
    '다빈치코드',
    maxLines: 1,
    style: TextStyle(
      fontFamily: Fonts.body,
      fontFamilyFallback: Fonts.fallback,
      fontSize: size,
      fontWeight: FontWeight.w900,
      letterSpacing: -0.5,
      height: 1.1,
      color: Colors.white,
      shadows: const [Shadow(color: Color(0xFF0B1A2E), offset: Offset(2, 2))],
    ),
  );
}

/// 안쪽으로 들어간 입력칸 테두리
BoxDecoration insetBox({Color color = Colors.white}) => BoxDecoration(
  color: color,
  border: const Border(
    top: BorderSide(color: Color(0xFF5D7690)),
    left: BorderSide(color: Color(0xFF5D7690)),
    bottom: BorderSide(color: Colors.white),
    right: BorderSide(color: Colors.white),
  ),
);

/// 처음 나타날 때 살짝 커지면서 나타난다. glow면 노란 빛이 퍼졌다가 사라진다 (새로 넣거나 맞힌 타일).
class PopIn extends StatelessWidget {
  final Widget child;
  final double from;
  final bool glow;
  final Duration duration;
  const PopIn({
    super.key,
    required this.child,
    this.from = 0.8,
    this.glow = false,
    this.duration = const Duration(milliseconds: 450),
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: duration,
    curve: Curves.easeOutBack,
    child: child,
    builder: (context, v, child) {
      final scaled = Transform.scale(scale: from + (1 - from) * v, child: child);
      if (!glow) return Opacity(opacity: v.clamp(0.0, 1.0), child: scaled);
      final fade = (1 - v).clamp(0.0, 1.0);
      return DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: [BoxShadow(color: Palette.turn.withValues(alpha: fade * 0.9), blurRadius: 14, spreadRadius: 3)],
        ),
        child: scaled,
      );
    },
  );
}
