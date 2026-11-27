// 게임판: 2·3·4인에 따라 자리를 나눠 그린다. (참고: 넷마블 마작 화면 배치)
//
//  자리 정하기
//   - 나는 항상 아래. 다른 사람은 차례 순서대로 반시계 방향(오른쪽 → 위 → 왼쪽)에 앉는다.
//     2인: 아래·위   3인: 아래·오른쪽·위   4인: 아래·오른쪽·위·왼쪽
//   - 캐릭터와 이름표는 네 귀퉁이에 둔다. 각 사람의 타일 줄은 자기 캐릭터가 있는 귀퉁이에서 시작해 테이블 가장자리를 따라 놓인다.
//     (나는 왼쪽 아래, 오른쪽 사람은 오른쪽 아래, 위 사람은 오른쪽 위, 왼쪽 사람은 왼쪽 위)
//     그래서 2인은 캐릭터가 대각선(왼쪽 아래 ↔ 오른쪽 위)에 오고, 누가 어느 줄의 주인인지 캐릭터와 줄이 'ㄴ'자로 이어져 보인다.
//   - 타일은 그 사람 기준으로 작은 수부터: 아래 줄은 왼→오, 위 줄은 오→왼, 왼쪽 줄은 위→아래, 오른쪽 줄은 아래→위.
//   - 옆자리(왼쪽·오른쪽) 타일은 가로로 눕힌 모양이지만 숫자는 바로 서 있어서 고개를 돌리지 않고 읽을 수 있다.
//  가운데 판: 검정·흰색 더미(남은 수), 이번에 뽑은 타일, 소식, 숫자 버튼.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../protocol/models.dart';
import '../avatar.dart';
import '../theme.dart';
import 'tile_widget.dart';

enum Side { bottom, right, top, left }

/// 인원에 따른 자리. 0번이 나(아래)이고 그다음은 차례 순서.
List<Side> sidesFor(int count) => switch (count) {
  <= 2 => const [Side.bottom, Side.top],
  3 => const [Side.bottom, Side.right, Side.top],
  _ => const [Side.bottom, Side.right, Side.top, Side.left],
};

/// 자리 하나에 앉은 사람 (대기 중 빈자리는 member가 null)
class Seat {
  final Side side;
  final int order; // 나부터 셌을 때 몇 번째인지 (캐릭터 색)
  final Member? member;
  const Seat(this.side, this.order, this.member);
}

/// 나를 0번으로 돌려서 자리를 만든다. 대기 중이면 방 최대 인원만큼 자리를 만들고 빈자리를 남긴다.
List<Seat> buildSeats(List<Member> players, int myId, int seatCount) {
  final k = players.indexWhere((p) => p.id == myId);
  final rotated = k < 0 ? players : [...players.sublist(k), ...players.sublist(0, k)];
  final sides = sidesFor(seatCount);
  return [for (var i = 0; i < sides.length; i++) Seat(sides[i], i, i < rotated.length ? rotated[i] : null)];
}

class TableView extends StatelessWidget {
  final AppState app;
  const TableView({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    final game = app.game;
    final room = app.room;
    final players = app.seatedPlayers;
    final seatCount = game != null ? players.length : (room?.max ?? players.length);
    final seats = buildSeats(players, app.myId, seatCount.clamp(2, 4));

    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth, h = c.maxHeight;
        final cs = ((w < h ? w : h) * 0.2).clamp(118.0, 150.0);
        const rowBottom = 92.0, rowTop = 72.0, colSide = 64.0;

        final children = <Widget>[
          // 바깥 띠 (밝은 청회색)
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Palette.table, Palette.tableDark],
                ),
                border: Border.all(color: Palette.frame, width: 3),
              ),
            ),
          ),
          // 가운데 판 (무늬)
          Positioned(
            left: colSide + 22,
            right: colSide + 22,
            top: rowTop + 18,
            bottom: rowBottom + 18,
            child: Container(
              decoration: BoxDecoration(
                color: Palette.felt,
                border: Border.all(color: Palette.tableLine, width: 2),
                boxShadow: const [BoxShadow(color: Color(0x33000000), offset: Offset(2, 2))],
              ),
              child: CustomPaint(painter: _CloudPainter()),
            ),
          ),
          // 가운데 내용
          Positioned(
            left: cs,
            right: cs,
            top: rowTop + 24,
            bottom: rowBottom + 22,
            child: _Center(app: app),
          ),
        ];

        for (final s in seats) {
          final seatState = s.member == null ? null : game?.seat(s.member!.id);
          if (seatState != null) {
            switch (s.side) {
              case Side.bottom:
                children.add(
                  Positioned(left: cs, right: cs, bottom: 8, height: rowBottom, child: _row(s, seatState, 54, false)),
                );
              case Side.top:
                children.add(
                  Positioned(left: cs, right: cs, top: 8, height: rowTop, child: _row(s, seatState, 42, true)),
                );
              case Side.left:
                children.add(
                  Positioned(left: 10, top: cs, bottom: cs, width: colSide, child: _column(s, seatState, false)),
                );
              case Side.right:
                children.add(
                  Positioned(right: 10, top: cs, bottom: cs, width: colSide, child: _column(s, seatState, true)),
                );
            }
          }
          children.add(_cornerCard(s, cs));
        }
        return Stack(clipBehavior: Clip.none, children: children);
      },
    );
  }

  // ---------------------------------------------------------------- 타일 줄

  /// 위·아래 줄. reversed면 오른쪽 끝(캐릭터 쪽)부터 작은 수.
  Widget _row(Seat s, SeatState st, double maxW, bool reversed) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = st.tiles.length;
        const gap = 3.0;
        final tw = n == 0 ? maxW : ((c.maxWidth - gap * (n - 1)) / n).clamp(18.0, maxW);
        final th = tw * 1.42;
        final tiles = [for (var i = 0; i < n; i++) _tile(s, st, i, tw, th)];
        return Row(
          mainAxisAlignment: reversed ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: reversed ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: _spaced(reversed ? tiles.reversed.toList() : tiles, gap, true),
        );
      },
    );
  }

  /// 왼쪽·오른쪽 줄 (타일을 가로로 눕힘). reversed면 아래쪽(캐릭터 쪽)부터 작은 수.
  Widget _column(Seat s, SeatState st, bool reversed) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = st.tiles.length;
        const gap = 3.0;
        final th = n == 0 ? 34.0 : ((c.maxHeight - gap * (n - 1)) / n).clamp(14.0, 34.0);
        final tw = th * 1.42;
        final tiles = [for (var i = 0; i < n; i++) _tile(s, st, i, tw, th)];
        return Column(
          mainAxisAlignment: reversed ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: _spaced(reversed ? tiles.reversed.toList() : tiles, gap, false),
        );
      },
    );
  }

  Widget _tile(Seat s, SeatState st, int i, double w, double h) {
    final t = st.tiles[i];
    final mine = s.side == Side.bottom;
    final game = app.game!;
    bool clickable;
    if (mine) {
      clickable = app.myTurn && game.phase == 'REVEAL_SELF' && !t.revealed;
    } else {
      clickable = app.myTurn && (game.phase == 'GUESS' || game.phase == 'CONTINUE') && st.alive && !t.revealed;
    }
    return TileWidget(
      key: ValueKey('tile-${st.id}-$i'),
      tile: t,
      width: w,
      height: h,
      mine: mine,
      selected: app.targetId == st.id && app.targetIndex == i,
      clickable: clickable,
      onTap: clickable ? () => mine ? app.revealMine(i) : app.selectTarget(st.id, i) : null,
    );
  }

  static List<Widget> _spaced(List<Widget> items, double gap, bool horizontal) {
    final out = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      if (i > 0) out.add(horizontal ? SizedBox(width: gap) : SizedBox(height: gap));
      out.add(items[i]);
    }
    return out;
  }

  // ---------------------------------------------------------------- 귀퉁이 캐릭터

  Widget _cornerCard(Seat s, double cs) {
    final top = s.side == Side.top || s.side == Side.left;
    final card = SizedBox(
      width: cs,
      height: cs,
      child: _SeatCard(app: app, seat: s, top: top),
    );
    return switch (s.side) {
      Side.bottom => Positioned(left: 0, bottom: 0, child: card),
      Side.right => Positioned(right: 0, bottom: 0, child: card),
      Side.top => Positioned(right: 0, top: 0, child: card),
      Side.left => Positioned(left: 0, top: 0, child: card),
    };
  }
}

/// 가운데 판의 구름 무늬 (참고 화면의 바탕 무늬 느낌)
class _CloudPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Palette.feltLight.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    const step = 120.0;
    for (var y = 30.0; y < size.height; y += step * 0.7) {
      for (var x = (y ~/ (step * 0.7)).isEven ? 40.0 : 100.0; x < size.width; x += step) {
        final c = Offset(x, y);
        for (final r in [22.0, 14.0, 7.0]) {
          canvas.drawArc(Rect.fromCircle(center: c, radius: r), math.pi, math.pi * 1.5, false, p);
        }
        canvas.drawArc(Rect.fromCircle(center: c.translate(30, 6), radius: 14), math.pi * 1.1, math.pi * 1.3, false, p);
      }
    }
  }

  @override
  bool shouldRepaint(_CloudPainter old) => false;
}

/// 귀퉁이의 캐릭터와 이름표
class _SeatCard extends StatelessWidget {
  final AppState app;
  final Seat seat;
  final bool top; // 위쪽 귀퉁이면 캐릭터 아래에 이름표
  const _SeatCard({required this.app, required this.seat, required this.top});

  @override
  Widget build(BuildContext context) {
    final m = seat.member;
    if (m == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0x33FFFFFF),
                border: Border.all(color: Palette.tableLine),
              ),
              child: Text('빈 자리', style: txt(12, color: Palette.inkSoft)),
            ),
          ],
        ),
      );
    }
    final game = app.game;
    final st = game?.seat(m.id);
    final turn = game != null && !game.over && game.turnId == m.id;
    final out = st != null && !st.alive;
    final isMe = m.id == app.myId;

    String sub;
    if (st != null) {
      sub = out ? '탈락' : (game!.over ? '승리!' : '숨은 타일 ${st.hiddenCount}개');
    } else if (app.room?.hostId == m.id) {
      sub = '방장';
    } else {
      sub = m.ready ? '준비 완료' : '대기 중';
    }

    final character = Avatar(index: seat.order, color: Palette.seats[seat.order % 4], size: 56, dim: out);
    final plate = _NamePlate(
      mark: '${seat.order + 1}',
      name: isMe ? '${m.name}(나)' : m.name,
      sub: sub,
      turn: turn,
      out: out,
      ready: st == null && m.ready,
    );

    final body = FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: top ? [character, const SizedBox(height: 2), plate] : [plate, const SizedBox(height: 2), character],
      ),
    );

    if (!app.emoteVisible(m.id)) return Center(child: body);
    final label = emojiLabels[app.emotes[m.id]!.code.clamp(0, emojiLabels.length - 1)];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Center(child: body),
        Positioned(
          top: top ? 2 : null,
          bottom: top ? null : 52,
          right: 2,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.black87),
            ),
            child: Text(label, style: txt(12, bold: true)),
          ),
        ),
      ],
    );
  }
}

/// 두 줄짜리 이름표: 위 = [자리 번호] 닉네임, 아래 = 상태 (참고 화면의 "東 netmarble / 20,000원")
class _NamePlate extends StatelessWidget {
  final String mark, name, sub;
  final bool turn, out, ready;
  const _NamePlate({
    required this.mark,
    required this.name,
    required this.sub,
    required this.turn,
    required this.out,
    required this.ready,
  });

  @override
  Widget build(BuildContext context) {
    final topColors = turn
        ? const [Color(0xFFFFD36B), Color(0xFFF09A2A)]
        : const [Color(0xFF6E95BE), Color(0xFF41698F)];
    return Container(
      width: 112,
      decoration: BoxDecoration(border: Border.all(color: const Color(0xFF14273F))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 19,
            decoration: BoxDecoration(gradient: LinearGradient(colors: topColors)),
            child: Row(
              children: [
                Container(
                  width: 17,
                  height: 17,
                  margin: const EdgeInsets.all(1),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0xFFC0392B), width: 1.5),
                  ),
                  child: Text(mark, style: txt(11, bold: true, color: const Color(0xFFC0392B))),
                ),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    turn ? '▶$name' : name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: txt(12, bold: true, color: turn ? Palette.ink : Colors.white),
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 17,
            color: Palette.navy,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Text(
              sub,
              maxLines: 1,
              style: txt(
                11,
                bold: true,
                color: out ? const Color(0xFFFF8A80) : (ready || turn ? Palette.turn : Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 가운데: 더미, 뽑은 타일, 소식, 숫자 버튼. 대기 중이면 준비/시작 안내.
class _Center extends StatelessWidget {
  final AppState app;
  const _Center({required this.app});

  @override
  Widget build(BuildContext context) {
    final game = app.game;
    if (game == null) return _waiting(context);

    final canDraw = app.myTurn && game.phase == 'DRAW';
    return Column(
      children: [
        SizedBox(
          height: 24,
          child: app.banner.isEmpty
              ? null
              : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  decoration: BoxDecoration(
                    color: Palette.navy,
                    border: Border.all(color: Colors.white70),
                  ),
                  child: Text(app.banner, style: txt(13, bold: true, color: Palette.turn)),
                ),
        ),
        const Spacer(),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Pile(
              key: const ValueKey('pile-B'),
              black: true,
              count: game.blackLeft,
              enabled: canDraw && game.blackLeft > 0,
              onTap: () => app.draw(true),
            ),
            const SizedBox(width: 22),
            _Pile(
              key: const ValueKey('pile-W'),
              black: false,
              count: game.whiteLeft,
              enabled: canDraw && game.whiteLeft > 0,
              onTap: () => app.draw(false),
            ),
            if (game.drawn != null) ...[
              const SizedBox(width: 36),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TileWidget(tile: game.drawn!, width: 42, height: 60, mine: game.turnId == app.myId),
                  const SizedBox(height: 4),
                  _tag(game.turnId == app.myId ? '내가 뽑은 타일' : '${app.nameOf(game.turnId)}님이 뽑은 타일'),
                ],
              ),
            ],
          ],
        ),
        const Spacer(),
        _ActionBar(app: app),
      ],
    );
  }

  Widget _waiting(BuildContext context) {
    final room = app.room;
    if (room == null) return const SizedBox();
    final me = room.member(app.myId);
    final others = room.members.where((m) => m.id != room.hostId);
    final allReady = room.members.length >= 2 && others.every((m) => m.ready);
    final each = room.members.length >= 4 ? 3 : 4;
    return Center(
      child: RetroWindow(
        title: '대기 중 - ${room.title}',
        width: 330,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '인원 ${room.members.length} / ${room.max}명    제한시간 ${room.timeLimit == 0 ? '없음' : '${room.timeLimit}초'}',
              style: txt(12),
            ),
            const SizedBox(height: 6),
            Text('※ 2·3인은 4개씩, 4인은 3개씩 받아요 (지금 인원이면 $each개)', style: txt(12, color: Palette.notice)),
            const SizedBox(height: 12),
            if (app.isHost)
              RetroButton(
                allReady ? '게임 시작' : '모두 준비하면 시작할 수 있어요',
                primary: allReady,
                height: 30,
                width: 230,
                onPressed: allReady ? app.startGame : null,
              )
            else
              RetroButton(
                me?.ready == true ? '준비 취소' : '준비하기',
                primary: me?.ready != true,
                height: 30,
                width: 150,
                onPressed: () => app.setReady(!(me?.ready ?? false)),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _tag(String text) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
  color: const Color(0xCC1E3B63),
  child: Text(text, style: txt(11, color: Colors.white)),
);

/// 더미: 패를 쌓아 놓은 벽 모양
class _Pile extends StatelessWidget {
  final bool black;
  final int count;
  final bool enabled;
  final VoidCallback onTap;
  const _Pile({super.key, required this.black, required this.count, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shown = count.clamp(0, 4);
    final stack = SizedBox(
      width: 66,
      height: 86,
      child: Stack(
        children: [
          for (var i = 0; i < shown; i++)
            Positioned(
              left: 6.0 + i * 3,
              top: 18.0 - i * 5,
              child: TileWidget(tile: TileView(black, null, false), width: 44, height: 62),
            ),
          if (enabled)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(border: Border.all(color: Palette.turn, width: 3)),
              ),
            ),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: GestureDetector(onTap: enabled ? onTap : null, child: stack),
        ),
        const SizedBox(height: 4),
        _tag('${black ? '검정' : '흰색'} $count개'),
      ],
    );
  }
}

/// 내 줄 바로 위의 안내와 숫자 버튼 (참고 화면의 ④ 버튼 자리)
class _ActionBar extends StatelessWidget {
  final AppState app;
  const _ActionBar({required this.app});

  @override
  Widget build(BuildContext context) {
    final game = app.game!;
    final phase = game.phase;
    String text;
    var numbers = false, stop = false;
    if (game.over) {
      text = '게임이 끝났습니다.';
    } else if (!app.myTurn) {
      text =
          '${app.nameOf(game.turnId)}님 차례입니다. ${switch (phase) {
            'DRAW' => '(타일을 뽑는 중)',
            'REVEAL_SELF' => '(자기 타일을 공개하는 중)',
            _ => '(추리하는 중)',
          }}';
    } else if (phase == 'DRAW') {
      text = '내 차례! 가운데 검정이나 흰색 더미를 눌러 한 장 뽑으세요.';
    } else if (phase == 'REVEAL_SELF') {
      text = '더미가 비었습니다. 공개할 내 숨은 타일을 누르세요.';
    } else {
      numbers = true;
      stop = phase == 'CONTINUE';
      text = app.targetId == null
          ? (stop ? '맞혔습니다! 더 추리하려면 상대 타일을 고르고, 아니면 [멈추기]' : '추리할 상대의 숨은 타일을 누르세요.')
          : '${app.nameOf(app.targetId!)}님의 작은 쪽에서 ${app.targetIndex! + 1}번째 타일: 숫자를 고르세요.';
    }
    final secs = app.secondsLeft;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
      decoration: BoxDecoration(
        color: const Color(0xE6EEF3F8),
        border: Border.all(color: Palette.tableLine),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(text, textAlign: TextAlign.center, style: txt(12, bold: true)),
              ),
              if (secs > 0 && !game.over) ...[
                const SizedBox(width: 8),
                Text('남은 $secs초', style: txt(12, bold: true, color: secs <= 5 ? Palette.revealed : Palette.notice)),
              ],
            ],
          ),
          if (numbers) ...[
            const SizedBox(height: 5),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 3,
              runSpacing: 3,
              children: [
                for (var n = 0; n <= 11; n++)
                  RetroButton(
                    '$n',
                    key: ValueKey('num-$n'),
                    width: 32,
                    height: 26,
                    fontSize: 13,
                    onPressed: app.targetId == null ? null : () => app.guess(n),
                  ),
                if (stop)
                  RetroButton(
                    '멈추기',
                    key: const ValueKey('stop'),
                    primary: true,
                    width: 64,
                    height: 26,
                    onPressed: app.stop,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
