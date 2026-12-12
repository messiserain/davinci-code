// 통합 시험에서 함께 쓰는 것: 진짜 시간 기다리기, 조건 기다리기, 화면 캡처.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const port = int.fromEnvironment('PORT', defaultValue: 30123);
const shotDir = String.fromEnvironment('SHOTS');

/// 화면 캡처할 범위. 시험 화면을 이 키를 가진 RepaintBoundary로 감싼다.
final shotRoot = GlobalKey();

/// 진짜 시간이 흐르게 기다리면서 화면을 다시 그린다
Future<void> rest(WidgetTester tester, int ms) async {
  await tester.runAsync(() => Future<void>.delayed(Duration(milliseconds: ms)));
  await tester.pump();
}

Future<void> waitFor(
  WidgetTester tester,
  bool Function() ok,
  String what, {
  int seconds = 10,
  bool quiet = false,
}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) {
      if (quiet) return;
      fail('시간 안에 안 됨: $what');
    }
    await rest(tester, 100);
  }
  await tester.pump();
}

Future<void> shot(WidgetTester tester, String name) async {
  if (shotDir.isEmpty) return;
  await tester.pump();
  await tester.runAsync(() async {
    final boundary = shotRoot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 1.25);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$shotDir/$name.png').writeAsBytes(data!.buffer.asUint8List());
  });
}
