// 프로필: 액자 속 얼굴, 게임판 귀퉁이의 프로필 카드(모바일 보드게임의 플레이어 카드처럼), 캐릭터 선택 창.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_state.dart';
import 'characters.dart';
import 'portrait.dart';
import 'theme.dart';

const _gold = [Color(0xFFFFF6C2), Color(0xFFFFD447), Color(0xFFF09A1E)];

/// 금색으로 빛나는 굵은 글자 (순위·숫자)
class GoldText extends StatelessWidget {
  final String text;
  final double size;
  final List<Color> colors;
  const GoldText(this.text, {super.key, this.size = 22, this.colors = _gold});

  @override
  Widget build(BuildContext context) {
    TextStyle style(Paint? fg, Color? color) => TextStyle(
      fontFamily: Fonts.body,
      fontFamilyFallback: Fonts.fallback,
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontStyle: FontStyle.italic,
      height: 1.1,
      foreground: fg,
      color: color,
    );
    return Stack(
      children: [
        Text(
          text,
          maxLines: 1,
          style: style(
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = size * 0.16
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0xFF2A1A08),
            null,
          ),
        ),
        ShaderMask(
          shaderCallback: (r) =>
              LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors).createShader(r),
          child: Text(text, maxLines: 1, style: style(null, Colors.white)),
        ),
      ],
    );
  }
}

/// 모서리가 둥근 액자 속 얼굴. 내 것이면 연필 표시(눌러서 바꾸기), 차례면 금색으로 빛난다.
class PortraitFrame extends StatelessWidget {
  final int avatar;
  final double size;
  final Color color; // 테두리 색
  final bool glow;
  final bool dim;
  final String? badge; // 왼쪽 아래 작은 동그라미 글자 (예: 나)
  final bool editable;

  const PortraitFrame({
    super.key,
    required this.avatar,
    required this.size,
    this.color = const Color(0xFF8FB6E8),
    this.glow = false,
    this.dim = false,
    this.badge,
    this.editable = false,
  });

  @override
  Widget build(BuildContext context) {
    final r = size * 0.14;
    final pad = (size * 0.05).clamp(2.0, 5.0);
    final border = glow ? _gold : [Color.lerp(color, Colors.white, 0.45)!, color, Color.lerp(color, Colors.black, 0.35)!];
    final frame = Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: border),
        boxShadow: [
          if (glow) const BoxShadow(color: Color(0xCCFFC83A), blurRadius: 12, spreadRadius: 1),
          const BoxShadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 2)),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(r - pad * 0.6),
        child: Portrait(avatar, size: size - pad * 2, dim: dim, zoom: size < 100 ? 1.12 : 1),
      ),
    );
    if (badge == null && !editable) return frame;
    final b = (size * 0.3).clamp(16.0, 26.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          frame,
          if (badge != null)
            Positioned(
              left: -b * 0.2,
              bottom: -b * 0.2,
              child: Container(
                width: b,
                height: b,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(colors: [Color(0xFF7BE07B), Color(0xFF2E9E46)]),
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: Text(badge!, style: txt(b * 0.42, bold: true, color: Colors.white)),
              ),
            ),
          if (editable)
            Positioned(
              right: -b * 0.2,
              top: -b * 0.2,
              child: Container(
                width: b,
                height: b,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: Palette.navy, width: 1.2),
                ),
                child: Icon(Icons.edit, size: b * 0.6, color: Palette.navy),
              ),
            ),
        ],
      ),
    );
  }
}

/// 게임판 귀퉁이의 플레이어 카드: 액자 얼굴 + 비스듬한 남색 판(이름, 큰 숫자, 남은 시간 막대).
/// mirrored면 얼굴이 오른쪽에 오고 판이 왼쪽으로 뻗는다 (오른쪽 귀퉁이용).
class ProfileCard extends StatelessWidget {
  final int avatar;
  final String name;
  final String tag; // 차례 번호 (1P …)
  final Color color; // 자리 색
  final bool mirrored;
  final bool turn;
  final bool out;
  final bool me;
  final String statLabel;
  final String stat;
  final List<Color> statColors;
  final String status;
  final double? time; // 0~1, 차례인 사람의 남은 시간
  final VoidCallback? onTap;
  final double width;
  final double height;

  const ProfileCard({
    super.key,
    required this.avatar,
    required this.name,
    required this.tag,
    required this.color,
    this.mirrored = false,
    this.turn = false,
    this.out = false,
    this.me = false,
    required this.statLabel,
    required this.stat,
    this.statColors = _gold,
    required this.status,
    this.time,
    this.onTap,
    this.width = 190,
    this.height = 88,
  });

  @override
  Widget build(BuildContext context) {
    final p = height - 16; // 얼굴 크기
    final inset = p * 0.55; // 판이 얼굴 뒤로 들어가는 정도
    final textStart = p - inset + 8;
    final info = Padding(
      padding: EdgeInsets.fromLTRB(mirrored ? 12 : textStart, 6, mirrored ? textStart : 14, 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                child: Text(tag, style: txt(10, bold: true, color: Colors.white)),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: txt(13, bold: true, color: out ? const Color(0xFF9AA6B8) : Colors.white),
                ),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(statLabel, style: txt(10.5, color: const Color(0xFFAFC3E6))),
              const Spacer(),
              Flexible(
                flex: 4,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: GoldText(stat, size: 23, colors: statColors),
                ),
              ),
            ],
          ),
          if (time != null)
            _TimeBar(ratio: time!)
          else
            Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: txt(10.5, color: turn ? Palette.turn : const Color(0xFFD6E2F5)),
            ),
        ],
      ),
    );
    final card = SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: mirrored ? 0 : inset,
            right: mirrored ? inset : 0,
            top: 10,
            bottom: 0,
            child: CustomPaint(painter: _PanelPainter(mirrored: mirrored, turn: turn), child: info),
          ),
          Positioned(
            left: mirrored ? null : 0,
            right: mirrored ? 0 : null,
            top: 0,
            child: PortraitFrame(
              avatar: avatar,
              size: p,
              color: color,
              glow: turn,
              dim: out,
              badge: me ? '나' : null,
              editable: onTap != null,
            ),
          ),
          if (turn)
            Positioned(
              top: 0,
              left: mirrored ? 6 : null,
              right: mirrored ? null : 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFFB13B), Color(0xFFFF6A2B)]),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white, width: 1),
                ),
                child: Text('차례', style: txt(10, bold: true, color: Colors.white)),
              ),
            ),
        ],
      ),
    );
    if (onTap == null) return card;
    return Tooltip(
      message: '눌러서 캐릭터 바꾸기',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: onTap, child: card),
      ),
    );
  }
}

/// 빈 자리 카드
class EmptySeatCard extends StatelessWidget {
  final bool mirrored;
  final double width;
  final double height;
  const EmptySeatCard({super.key, this.mirrored = false, this.width = 190, this.height = 88});

  @override
  Widget build(BuildContext context) {
    final p = height - 16;
    final box = Container(
      width: p,
      height: p,
      decoration: BoxDecoration(
        color: const Color(0x33FFFFFF),
        borderRadius: BorderRadius.circular(p * 0.14),
        border: Border.all(color: const Color(0x995E7C9A), width: 2),
      ),
      child: Icon(Icons.person_outline, size: p * 0.6, color: const Color(0x995E7C9A)),
    );
    final label = Text('빈 자리', style: txt(13, bold: true, color: Palette.inkSoft));
    return SizedBox(
      width: width,
      height: height,
      child: Row(
        mainAxisAlignment: mirrored ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: mirrored ? [label, const SizedBox(width: 8), box] : [box, const SizedBox(width: 8), label],
      ),
    );
  }
}

class _TimeBar extends StatelessWidget {
  final double ratio;
  const _TimeBar({required this.ratio});

  @override
  Widget build(BuildContext context) {
    final low = ratio < 0.25;
    return Container(
      height: 8,
      decoration: BoxDecoration(
        color: const Color(0xFF0B1222),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0x66FFFFFF), width: 0.8),
      ),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: ratio.clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: LinearGradient(
              colors: low ? const [Color(0xFFFF8A7A), Color(0xFFE53935)] : const [Color(0xFFFFF59A), Color(0xFFFFC21A)],
            ),
          ),
        ),
      ),
    );
  }
}

/// 비스듬한 남색 유리판
class _PanelPainter extends CustomPainter {
  final bool mirrored;
  final bool turn;
  _PanelPainter({required this.mirrored, required this.turn});

  @override
  void paint(Canvas canvas, Size s) {
    const slant = 14.0;
    final path = Path();
    if (mirrored) {
      path
        ..moveTo(0, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width, s.height)
        ..lineTo(slant, s.height)
        ..close();
    } else {
      path
        ..moveTo(0, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width - slant, s.height)
        ..lineTo(0, s.height)
        ..close();
    }
    canvas.drawShadow(path, Colors.black, 3, false);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xF2304A7E), Color(0xF2182440), Color(0xF20F182E)],
          stops: [0, 0.55, 1],
        ).createShader(Offset.zero & s),
    );
    canvas.drawLine(const Offset(2, 1.5), Offset(s.width - 2, 1.5), Paint()..color = const Color(0x55FFFFFF));
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = turn ? 2 : 1
        ..color = turn ? const Color(0xFFFFC83A) : const Color(0x8899B8E8),
    );
  }

  @override
  bool shouldRepaint(_PanelPainter old) => old.mirrored != mirrored || old.turn != turn;
}

// ==================================================================== 캐릭터 선택 창

/// 캐릭터 선택 창을 띄운다. [선택]을 누르면 app.changeAvatar (접속 중이면 서버에 AVATAR를 보낸다).
Future<void> showCharacterPicker(BuildContext context, AppState app) =>
    showDialog(context: context, barrierColor: const Color(0x99000000), builder: (_) => CharacterPicker(app: app));

class CharacterPicker extends StatefulWidget {
  final AppState app;
  const CharacterPicker({super.key, required this.app});

  @override
  State<CharacterPicker> createState() => _CharacterPickerState();
}

class _CharacterPickerState extends State<CharacterPicker> {
  late int _selected = widget.app.myAvatar;
  int? _hover;
  Kind? _filter;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = (size.width - 40).clamp(300.0, 820.0);
    final h = (size.height - 40).clamp(300.0, 560.0);
    final shown = characters.where((c) => _filter == null || c.kind == _filter).toList();
    final preview = characterOf(_hover ?? _selected);
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2B3F73), Color(0xFF141C36)],
          ),
          border: Border.all(color: const Color(0xFFFFC83A), width: 2),
          boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 18)],
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const GoldText('캐릭터 선택', size: 22),
                const Spacer(),
                for (final f in [null, Kind.woman, Kind.man, Kind.animal])
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: _Chip(
                      label: switch (f) {
                        Kind.woman => '여자',
                        Kind.man => '남자',
                        Kind.animal => '동물',
                        null => '전체',
                      },
                      on: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: (w * 0.32).clamp(140.0, 260.0), child: _preview(preview)),
                  const SizedBox(width: 14),
                  Expanded(child: _grid(shown)),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text('지금: ${characterOf(widget.app.myAvatar).name}', style: txt(12, color: const Color(0xFFAFC3E6))),
                const SizedBox(width: 12),
                RetroButton(
                  '${characterOf(_selected).name}(으)로 선택',
                  key: const ValueKey('pick-ok'),
                  primary: true,
                  height: 32,
                  fontSize: 13,
                  onPressed: () {
                    widget.app.changeAvatar(_selected);
                    Navigator.pop(context);
                  },
                ),
                const SizedBox(width: 6),
                RetroButton('취소', width: 70, height: 32, fontSize: 13, onPressed: () => Navigator.pop(context)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _preview(Character c) => LayoutBuilder(
    builder: (context, box) {
      final s = math.max(60.0, math.min(box.maxWidth, box.maxHeight - 96));
      return Column(
        children: [
          PortraitFrame(avatar: c.id, size: s, color: const Color(0xFFFFC83A)),
          const SizedBox(height: 8),
          GoldText(c.name, size: 22),
          const SizedBox(height: 2),
          Text(c.role, style: txt(13, bold: true, color: Colors.white)),
          const SizedBox(height: 4),
          Text(
            '“${c.line}”',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: txt(12, color: const Color(0xFFCFDCF2)).copyWith(fontStyle: FontStyle.italic),
          ),
        ],
      );
    },
  );

  Widget _grid(List<Character> shown) => LayoutBuilder(
    builder: (context, box) {
      const cols = 6, gap = 6.0;
      final cell = ((box.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
      final rows = (characters.length / cols).ceil(); // 걸러도 칸 크기는 그대로
      final face = math.max(30.0, math.min(cell - 9, (box.maxHeight - rows * (16 + gap)) / rows - 9));
      return SingleChildScrollView(
        child: Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final c in shown)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hover = c.id),
                onExit: (_) => setState(() => _hover = null),
                child: GestureDetector(
                  key: ValueKey('pick-${c.id}'),
                  onTap: () => setState(() => _selected = c.id),
                  child: SizedBox(
                    width: cell,
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: c.id == _selected
                                  ? const Color(0xFFFFC83A)
                                  : (c.id == _hover ? Colors.white : Colors.transparent),
                              width: 2.5,
                            ),
                          ),
                          child: PortraitFrame(
                            avatar: c.id,
                            size: face,
                            color: c.id == _selected ? const Color(0xFFFFC83A) : const Color(0xFF5F7FB8),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          c.name,
                          maxLines: 1,
                          style: txt(11, bold: c.id == _selected, color: c.id == _selected ? Palette.turn : Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Chip extends StatelessWidget {
  final String label;
  final bool on;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.on, required this.onTap});

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: on ? const Color(0xFFFFC83A) : const Color(0x33FFFFFF),
          border: Border.all(color: on ? Colors.white : const Color(0x55FFFFFF)),
        ),
        child: Text(label, style: txt(12, bold: true, color: on ? Palette.ink : Colors.white)),
      ),
    ),
  );
}
