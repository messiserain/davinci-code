import 'package:flutter/material.dart';

/// 색과 글자 크기를 한곳에 모았다.
class Palette {
  static const background = Color(0xFFE6EBF0);
  static const panel = Colors.white;
  static const panelLine = Color(0xFFD5DCE3);
  static const ink = Color(0xFF1F2933);
  static const inkSoft = Color(0xFF5B6B7A);

  // 게임판 (참고 이미지처럼 푸른 테이블)
  static const table = Color(0xFF3E6E86);
  static const tableDark = Color(0xFF2D5568);
  static const tableLine = Color(0xFF7FA6B9);

  // 타일
  static const blackTile = Color(0xFF24272C);
  static const whiteTile = Color(0xFFF8F5EC);
  static const revealed = Color(0xFFF2A33A); // 공개된 타일 표시
  static const selected = Color(0xFFFF5A5F); // 고른 상대 타일
  static const turn = Color(0xFFFFD25A); // 지금 차례인 자리

  // 채팅: 내 말 초록, 다른 사람은 자리 순서대로 주황·보라·하늘
  static const mine = Color(0xFF2E9A62);
  static const others = [Color(0xFFE0613F), Color(0xFF7556CF), Color(0xFF2F84CC), Color(0xFF7A8794)];

  /// 아바타 색 (자리 순서대로: 나, 다음, 그다음 …)
  static const seats = [Color(0xFF3BAA7A), Color(0xFFE0703F), Color(0xFF8063D6), Color(0xFF3C8DD6)];

  static Color chatColor(int index) => index < 0 ? mine : others[index.clamp(0, others.length - 1)];
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: Palette.table),
    scaffoldBackgroundColor: Palette.background,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: Palette.ink, displayColor: Palette.ink),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
    ),
  );
}
