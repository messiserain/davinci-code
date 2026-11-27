// 게임판: 2·3·4인에 따라 자리를 나눠 그린다. (참고: 넷마블 마작 화면 배치)
//
//  자리 정하기
//   - 나는 항상 아래. 다른 사람은 차례 순서대로 반시계 방향(오른쪽 → 위 → 왼쪽)에 앉는다.
//     2인: 아래·위   3인: 아래·오른쪽·위   4인: 아래·오른쪽·위·왼쪽
//   - 프로필 카드(캐릭터 얼굴·이름·숨은 타일 수)는 네 귀퉁이에 둔다. 각 사람의 타일 줄은 자기 캐릭터가 있는 귀퉁이에서 시작해 테이블 가장자리를 따라 놓인다.
//     (나는 왼쪽 아래, 오른쪽 사람은 오른쪽 아래, 위 사람은 오른쪽 위, 왼쪽 사람은 왼쪽 위)
//     그래서 2인은 캐릭터가 대각선(왼쪽 아래 ↔ 오른쪽 위)에 오고, 누가 어느 줄의 주인인지 캐릭터와 줄이 'ㄴ'자로 이어져 보인다.
//   - 타일은 그 사람 기준으로 작은 수부터: 아래 줄은 왼→오, 위 줄은 오→왼, 왼쪽 줄은 위→아래, 오른쪽 줄은 아래→위.
//   - 옆자리(왼쪽·오른쪽) 타일은 가로로 눕힌 모양이지만 숫자는 바로 서 있어서 고개를 돌리지 않고 읽을 수 있다.
//  가운데 판: 검정·흰색 더미(남은 수), 이번에 뽑은 타일, 소식, 숫자 버튼.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../protocol/models.dart';
import '../profile.dart';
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
        final w = c.maxWidth;
        // 귀퉁이: 가로로 긴 프로필 카드가 들어가는 칸 (cw × ch). 타일 줄은 그 사이에 놓인다.
        final cw = (w * 0.2).clamp(168.0, 220.0);
        const ch = 104.0;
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
            left: cw,
            right: cw,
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
                  Positioned(left: cw, right: cw, bottom: 8, height: rowBottom, child: _row(s, seatState, 54, false)),
                );
              case Side.top:
                children.add(
                  Positioned(left: cw, right: cw, top: 8, height: rowTop, child: _row(s, seatState, 42, true)),
                );
              case Side.left:
                children.add(
                  Positioned(left: 10, top: ch, bottom: ch, width: colSide, child: _column(s, seatState, false)),
                );
              case Side.right:
                children.add(
                  Positioned(right: 10, top: ch, bottom: ch, width: colSide, child: _column(s, seatState, true)),
                );
            }
          }
          children.add(_cornerCard(context, s, cw - 12));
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

  // ---------------------------------------------------------------- 귀퉁이 프로필 카드

  Widget _cornerCard(BuildContext context, Seat s, double width) {
    // 오른쪽 귀퉁이(오른쪽 사람, 위 사람)는 얼굴이 오른쪽에 오게 뒤집는다
    final mirrored = s.side == Side.right || s.side == Side.top;
    final card = _seatCard(context, s, width, mirrored);
    return switch (s.side) {
      Side.bottom => Positioned(left: 6, bottom: 6, child: card),
      Side.right => Positioned(right: 6, bottom: 6, child: card),
      Side.top => Positioned(right: 6, top: 6, child: card),
      Side.left => Positioned(left: 6, top: 6, child: card),
    };
  }

  Widget _seatCard(BuildContext context, Seat s, double width, bool mirrored) {
    final m = s.member;
    if (m == null) return EmptySeatCard(mirrored: mirrored, width: width);
    final game = app.game;
    final st = game?.seat(m.id);
    final turn = game != null && !game.over && game.turnId == m.id;
    final out = st != null && !st.alive;
    final isMe = m.id == app.myId;
    final number = app.seatedPlayers.indexWhere((p) => p.id == m.id) + 1;

    String label, stat, status;
    var colors = const [Color(0xFFFFF6C2), Color(0xFFFFD447), Color(0xFFF09A1E)];
    const red = [Color(0xFFFFC2B8), Color(0xFFFF6B57), Color(0xFFC62828)];
    const green = [Color(0xFFD8FFD0), Color(0xFF7BE07B), Color(0xFF2E9E46)];
    const grey = [Color(0xFFF2F5FA), Color(0xFFC3CCD9), Color(0xFF8E9AAD)];
    if (st != null) {
      final hidden = st.hiddenCount;
      final rank = app.result?.where((r) => r.id == m.id).firstOrNull?.rank;
      if (rank != null) {
        label = '순위';
        stat = '$rank위';
        if (rank > 1) colors = grey;
        status = rank == 1 ? '승리!' : '탈락';
      } else if (out) {
        label = '숨은 타일';
        stat = '탈락';
        colors = red;
        status = '타일이 모두 공개됨';
      } else {
        label = '숨은 타일';
        stat = '$hidden';
        status = turn ? '지금 차례!' : '공개 ${st.tiles.length - hidden}개';
      }
    } else if (app.room?.hostId == m.id) {
      label = '상태';
      stat = '방장';
      status = '모두 준비하면 시작';
    } else {
      label = '상태';
      stat = m.ready ? '준비' : '대기';
      colors = m.ready ? green : grey;
      status = m.ready ? '준비 완료' : '준비하는 중';
    }
    final limit = app.room?.timeLimit ?? 0;
    return ProfileCard(
      key: ValueKey('seat-${m.id}'),
      avatar: app.avatarOf(m.id),
      name: isMe ? '${m.name} (나)' : m.name,
      tag: '${number < 1 ? s.order + 1 : number}P',
      color: Palette.seats[s.order % Palette.seats.length],
      mirrored: mirrored,
      turn: turn,
      out: out,
      me: isMe,
      statLabel: label,
      stat: stat,
      statColors: colors,
      status: status,
      time: turn && limit > 0 && app.playing ? app.secondsLeft / limit : null,
      onTap: isMe ? () => showCharacterPicker(context, app) : null,
      width: width,
    );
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
