import 'package:flutter/material.dart';

import '../../protocol/models.dart';
import '../theme.dart';

/// 타일 하나.
/// - 검정/흰색 바탕에 숫자. 숫자를 모르는 남의 숨은 타일은 숫자 대신 무늬만.
/// - 공개된 타일은 아래에 주황 띠, 내 숨은 타일은 아래에 작은 자물쇠.
/// - landscape: 옆자리(왼쪽·오른쪽) 사람의 타일은 가로로 눕힌 모양 (숫자는 바로 서 있게)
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
    final bg = tile.black ? Palette.blackTile : Palette.whiteTile;
    final fg = tile.black ? Colors.white : Palette.ink;
    final short = width < height ? width : height;
    final border = selected
        ? Border.all(color: Palette.selected, width: 3)
        : Border.all(color: tile.black ? const Color(0xFF0E1013) : const Color(0xFFCFC7B4), width: 1);

    Widget face;
    if (tile.number != null) {
      face = Text(
        '${tile.number}',
        style: TextStyle(color: fg, fontSize: short * 0.52, fontWeight: FontWeight.w800, height: 1),
      );
    } else {
      // 숫자를 모르는 타일: 색만 보인다
      face = Icon(Icons.diamond_outlined, size: short * 0.42, color: fg.withValues(alpha: 0.35));
    }

    // 크기는 애니메이션하지 않는다: 줄에 타일이 늘어 크기가 줄어들 때 잠깐이라도 줄 밖으로 넘치지 않게.
    // 고른 타일은 자리 계산에 영향이 없는 Transform으로만 살짝 들어 올린다.
    final box = Container(
      width: width,
      height: height,
      transform: Matrix4.translationValues(0, selected ? -6 : 0, 0),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(short * 0.16),
        border: border,
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 3, offset: Offset(0, 2))],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          face,
          if (tile.revealed)
            Positioned(
              left: short * 0.15,
              right: short * 0.15,
              bottom: short * 0.08,
              child: Container(height: short * 0.07, color: Palette.revealed),
            ),
          if (mine && !tile.revealed)
            Positioned(
              right: short * 0.06,
              bottom: short * 0.04,
              child: Icon(Icons.lock, size: short * 0.2, color: fg.withValues(alpha: 0.45)),
            ),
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
