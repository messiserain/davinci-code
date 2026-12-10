import 'package:flutter/material.dart';

import '../../protocol/models.dart';
import '../theme.dart';

/// 조커 글자 색: 검정 타일에는 금색, 흰 타일에는 주황
Color jokerColor(bool black) => black ? const Color(0xFFFFC83A) : const Color(0xFFD9731A);

/// 타일 하나.
class TileWidget extends StatelessWidget {
  final TileView tile;
  final double width;
  final double height;
  final bool mine;
  final bool selected;
  final bool clickable;
  final VoidCallback? onTap;

  const TileWidget({
    super.key,
    required this.tile,
    required this.width,
    required this.height,
    this.mine = false,
    this.selected = false,
    this.clickable = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final black = tile.black;
    final face = black ? Palette.blackTile : Palette.whiteTile;
    final side = black ? Palette.blackSide : Palette.whiteSide;
    final fg = black ? Colors.white : const Color(0xFF15171A);
    final short = width < height ? width : height;
    final depth = (short * 0.12).clamp(2.0, 6.0);

    Widget content;
    if (tile.joker) {
      content = Text(
        'J',
        style: TextStyle(
          fontFamily: Fonts.number,
          fontFamilyFallback: const ['Tahoma', 'Arial'],
          fontSize: short * 0.5,
          fontWeight: FontWeight.w900,
          color: jokerColor(black),
          height: 1,
        ),
      );
    } else if (tile.number != null) {
      content = Text(
        '${tile.number}',
        style: TextStyle(
          fontFamily: Fonts.number,
          fontFamilyFallback: const ['Tahoma', 'Arial'],
          fontSize: short * 0.5,
          fontWeight: FontWeight.bold,
          color: fg,
          height: 1,
        ),
      );
    } else {
      // 뒷면: 숫자 없이 안쪽 테두리 무늬만
      content = Container(
        margin: EdgeInsets.all(short * 0.16),
        decoration: BoxDecoration(
          border: Border.all(color: fg.withValues(alpha: 0.25), width: 1),
          borderRadius: BorderRadius.circular(2),
        ),
        child: Center(
          child: Text(
            '◆',
            style: TextStyle(fontSize: short * 0.22, color: fg.withValues(alpha: 0.3), height: 1),
          ),
        ),
      );
    }

    final box = Container(
      width: width,
      height: height,
      // 크기는 애니메이션하지 않는다. 고른 타일은 위로 살짝.
      transform: Matrix4.translationValues(0, selected ? -5 : 0, 0),
      decoration: BoxDecoration(
        color: side,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: selected ? Palette.selected : const Color(0xFF3B3F45), width: selected ? 2.5 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, // 앞면이 타일 너비를 꽉 채우게
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color.lerp(face, Colors.white, black ? 0.12 : 0.5)!, face],
                ),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  content,
                  if (tile.revealed)
                    Positioned(
                      left: short * 0.14,
                      right: short * 0.14,
                      bottom: short * 0.07,
                      child: Container(height: (short * 0.07).clamp(2.0, 4.0), color: Palette.revealed),
                    ),
                  if (mine && !tile.revealed)
                    Positioned(
                      right: 1,
                      bottom: 1,
                      child: Icon(Icons.lock, size: short * 0.2, color: fg.withValues(alpha: 0.4)),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: depth), // 아래 두께
        ],
      ),
    );

    if (!clickable) return box;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(onTap: onTap, child: box),
    );
  }
}
