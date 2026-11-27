// 게임판: 2·3·4인에 따라 자리를 나눠 그린다.
//
//  자리 정하기
//   - 나는 항상 아래. 다른 사람은 차례 순서대로 반시계 방향(오른쪽 → 위 → 왼쪽)에 앉는다.
//     2인: 아래·위   3인: 아래·오른쪽·위   4인: 아래·오른쪽·위·왼쪽
//   - 아바타는 네 귀퉁이에 둔다. 각 사람의 타일 줄은 자기 아바타가 있는 귀퉁이에서 시작해 테이블 가장자리를 따라 놓인다.
//     (마작 화면처럼: 나는 왼쪽 아래, 오른쪽 사람은 오른쪽 아래, 위 사람은 오른쪽 위, 왼쪽 사람은 왼쪽 위)
//     그래서 2인은 아바타가 대각선(왼쪽 아래 ↔ 오른쪽 위)에 오고, 누가 어느 줄의 주인인지 아바타와 줄이 'ㄴ'자로 이어져 보인다.
//   - 타일은 그 사람 기준으로 작은 수부터: 아래 줄은 왼→오, 위 줄은 오→왼, 왼쪽 줄은 위→아래, 오른쪽 줄은 아래→위.
//   - 옆자리(왼쪽·오른쪽) 타일은 가로로 눕힌 모양이지만 숫자는 바로 서 있어서 고개를 돌리지 않고 읽을 수 있다.
//  가운데: 검정·흰색 더미(남은 수), 이번에 뽑은 타일, 소식, 숫자 버튼.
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
  final int order; // 나부터 셌을 때 몇 번째인지 (아바타 색)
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
        final corner = (w < h ? w : h) * 0.2;
        final cs = corner.clamp(118.0, 150.0);
        const rowBottom = 100.0, rowTop = 78.0, colSide = 64.0;

        final children = <Widget>[
          // 테이블 바닥
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: const RadialGradient(colors: [Palette.table, Palette.tableDark], radius: 1.1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Palette.tableLine, width: 2),
              ),
            ),
          ),
          // 가운데
          Positioned(
            left: cs,
            right: cs,
            top: rowTop + 12,
            bottom: rowBottom + 12,
            child: _Center(app: app),
          ),
        ];

        for (final s in seats) {
          children.add(_cornerCard(s, cs));
          final seatState = s.member == null ? null : game?.seat(s.member!.id);
          if (seatState == null) continue;
          switch (s.side) {
            case Side.bottom:
              children.add(
                Positioned(left: cs, right: cs, bottom: 10, height: rowBottom, child: _row(s, seatState, 58, false)),
              );
            case Side.top:
              children.add(
                Positioned(left: cs, right: cs, top: 10, height: rowTop, child: _row(s, seatState, 44, true)),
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
        return Stack(children: children);
      },
    );
  }

  // ---------------------------------------------------------------- 타일 줄

  /// 위·아래 줄. reversed면 오른쪽 끝(아바타 쪽)부터 작은 수.
  Widget _row(Seat s, SeatState st, double maxW, bool reversed) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = st.tiles.length;
        const gap = 6.0;
        final tw = n == 0 ? maxW : ((c.maxWidth - gap * (n - 1)) / n).clamp(18.0, maxW);
        final th = tw * 1.38;
        final tiles = [for (var i = 0; i < n; i++) _tile(s, st, i, tw, th)];
        return Row(
          mainAxisAlignment: reversed ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: reversed ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: _spaced(reversed ? tiles.reversed.toList() : tiles, gap, true),
        );
      },
    );
  }

  /// 왼쪽·오른쪽 줄 (타일을 가로로 눕힘). reversed면 아래쪽(아바타 쪽)부터 작은 수.
  Widget _column(Seat s, SeatState st, bool reversed) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = st.tiles.length;
        const gap = 5.0;
        final th = n == 0 ? 34.0 : ((c.maxHeight - gap * (n - 1)) / n).clamp(14.0, 34.0);
        final tw = th * 1.38;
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

  // ---------------------------------------------------------------- 귀퉁이 아바타

  Widget _cornerCard(Seat s, double cs) {
    final card = SizedBox(
      width: cs,
      height: cs,
      child: _SeatCard(app: app, seat: s),
    );
    return switch (s.side) {
      Side.bottom => Positioned(left: 0, bottom: 0, child: card),
      Side.right => Positioned(right: 0, bottom: 0, child: card),
      Side.top => Positioned(right: 0, top: 0, child: card),
      Side.left => Positioned(left: 0, top: 0, child: card),
    };
  }
}

/// 귀퉁이의 아바타와 사용자 정보
class _SeatCard extends StatelessWidget {
  final AppState app;
  final Seat seat;
  const _SeatCard({required this.app, required this.seat});

  @override
  Widget build(BuildContext context) {
    final m = seat.member;
    if (m == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white38, width: 2),
              ),
              child: const Icon(Icons.person_add_alt, color: Colors.white38),
            ),
            const SizedBox(height: 6),
            const Text('빈 자리', style: TextStyle(color: Colors.white54, fontSize: 12)),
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

    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: turn ? 0.35 : 0.22),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: turn ? Palette.turn : Colors.white24, width: turn ? 3 : 1),
      ),
      // 귀퉁이가 작아도 넘치지 않게 내용을 통째로 줄여서 맞춘다
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Avatar(color: Palette.seats[seat.order % Palette.seats.length], size: 50, dim: out),
            const SizedBox(height: 6),
            Text(
              isMe ? '${m.name} (나)' : m.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 1,
              style: TextStyle(
                color: out ? const Color(0xFFFF9C9C) : (m.ready && st == null ? Palette.turn : Colors.white70),
                fontSize: 12,
              ),
            ),
            if (turn)
              const Padding(
                padding: EdgeInsets.only(top: 3),
                child: Text(
                  '차례',
                  style: TextStyle(color: Palette.turn, fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
          ],
        ),
      ),
    );

    if (!app.emoteVisible(m.id)) return card;
    final e = emojiIcons[app.emotes[m.id]!.code.clamp(0, emojiIcons.length - 1)];
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: card),
        Positioned(
          top: -4,
          right: -4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 4)],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(e.$1, size: 18, color: Palette.others[0]),
                const SizedBox(width: 4),
                Text(e.$2, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ],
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
          height: 26,
          child: app.banner.isEmpty
              ? null
              : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(14)),
                  child: Text(
                    app.banner,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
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
            const SizedBox(width: 18),
            _Pile(
              key: const ValueKey('pile-W'),
              black: false,
              count: game.whiteLeft,
              enabled: canDraw && game.whiteLeft > 0,
              onTap: () => app.draw(false),
            ),
            if (game.drawn != null) ...[
              const SizedBox(width: 34),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TileWidget(tile: game.drawn!, width: 44, height: 60, mine: game.turnId == app.myId),
                  const SizedBox(height: 4),
                  Text(
                    game.turnId == app.myId ? '내가 뽑은 타일' : '${app.nameOf(game.turnId)}님이 뽑은 타일',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            room.title,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            '${room.members.length} / ${room.max}명 · ${room.timeLimit == 0 ? '시간 제한 없음' : '단계당 ${room.timeLimit}초'}',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 4),
          Text('2·3인은 4개씩, 4인은 3개씩 받아요 (지금 인원이면 $each개)', style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 18),
          if (app.isHost)
            FilledButton.icon(
              onPressed: allReady ? app.startGame : null,
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(allReady ? '게임 시작' : '모두 준비하면 시작할 수 있어요'),
            )
          else
            FilledButton.icon(
              onPressed: () => app.setReady(!(me?.ready ?? false)),
              icon: Icon(me?.ready == true ? Icons.close_rounded : Icons.check_rounded),
              label: Text(me?.ready == true ? '준비 취소' : '준비하기'),
            ),
        ],
      ),
    );
  }
}

class _Pile extends StatelessWidget {
  final bool black;
  final int count;
  final bool enabled;
  final VoidCallback onTap;
  const _Pile({super.key, required this.black, required this.count, required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = black ? Palette.blackTile : Palette.whiteTile;
    final fg = black ? Colors.white : Palette.ink;
    final stack = SizedBox(
      width: 74,
      height: 92,
      child: Stack(
        children: [
          for (var i = 2; i >= 0; i--)
            Positioned(
              left: i * 4.0,
              top: i * 4.0,
              child: Container(
                width: 62,
                height: 80,
                decoration: BoxDecoration(
                  color: count > i ? bg : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: enabled && i == 0 ? Palette.turn : const Color(0x33000000),
                    width: enabled && i == 0 ? 3 : 1,
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            top: 0,
            width: 62,
            height: 80,
            child: Center(
              child: Text(
                '$count',
                style: TextStyle(color: fg, fontSize: 26, fontWeight: FontWeight.w800),
              ),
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
        Text('${black ? '검정' : '흰색'} $count개', style: const TextStyle(color: Colors.white, fontSize: 12)),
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
      text = '게임이 끝났어요.';
    } else if (!app.myTurn) {
      text =
          '${app.nameOf(game.turnId)}님 차례예요. ${switch (phase) {
            'DRAW' => '타일을 뽑는 중…',
            'REVEAL_SELF' => '자기 타일을 공개하는 중…',
            _ => '추리하는 중…',
          }}';
    } else if (phase == 'DRAW') {
      text = '내 차례! 가운데 검정이나 흰색 더미를 눌러 한 장 뽑으세요.';
    } else if (phase == 'REVEAL_SELF') {
      text = '더미가 비어서 내 숨은 타일 하나를 공개해야 해요. 내 타일을 누르세요.';
    } else {
      numbers = true;
      stop = phase == 'CONTINUE';
      text = app.targetId == null
          ? (stop ? '맞혔어요! 더 추리하려면 상대 타일을 고르고, 아니면 멈추세요.' : '추리할 상대의 숨은 타일을 누르세요.')
          : '${app.nameOf(app.targetId!)}님의 작은 쪽에서 ${app.targetIndex! + 1}번째 타일: 숫자를 고르세요.';
    }
    final secs = app.secondsLeft;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(12)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              if (secs > 0 && !game.over) ...[
                const SizedBox(width: 10),
                Text(
                  '$secs초',
                  style: TextStyle(
                    color: secs <= 5 ? const Color(0xFFFF9C9C) : Palette.turn,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ],
          ),
          if (numbers) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 5,
              runSpacing: 5,
              children: [
                for (var n = 0; n <= 11; n++)
                  SizedBox(
                    width: 38,
                    height: 34,
                    child: FilledButton(
                      key: ValueKey('num-$n'),
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: Colors.white,
                        foregroundColor: Palette.ink,
                      ),
                      onPressed: app.targetId == null ? null : () => app.guess(n),
                      child: Text('$n', style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                if (stop)
                  SizedBox(
                    height: 34,
                    child: FilledButton.icon(
                      key: const ValueKey('stop'),
                      style: FilledButton.styleFrom(backgroundColor: Palette.revealed, foregroundColor: Colors.white),
                      onPressed: app.stop,
                      icon: const Icon(Icons.pan_tool_alt_rounded, size: 18),
                      label: const Text('멈추기'),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
