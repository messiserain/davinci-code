// 게임판: 2·3·4인에 따라 자리를 나눠 그린다.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../protocol/models.dart';
import '../profile.dart';
import '../theme.dart';
import 'deduction.dart';
import 'tile_widget.dart';

enum Side { bottom, right, top, left }

/// 인원에 따른 자리. 0번이 나(아래)이고 그다음은 차례 순서.
List<Side> sidesFor(int count) => switch (count) {
  <= 2 => const [Side.bottom, Side.top],
  3 => const [Side.bottom, Side.right, Side.top],
  _ => const [Side.bottom, Side.right, Side.top, Side.left],
};

/// 자리 하나에 앉은 사람
class Seat {
  final Side side;
  final int order; // 나부터 셌을 때 몇 번째인지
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
        // 귀퉁이: 가로로 긴 프로필 카드가 들어가는 칸. 타일 줄은 그 사이에 놓인다.
        final cw = (w * 0.2).clamp(168.0, 220.0);
        const ch = 104.0;
        const rowBottom = 92.0, rowTop = 72.0, colSide = 64.0;

        final children = <Widget>[
          // 바깥 띠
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
          // 가운데 판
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
                  Positioned(left: cw, right: cw, bottom: 8, height: rowBottom, child: _row(s, seatState, 54, top: false)),
                );
              case Side.top:
                children.add(
                  Positioned(left: cw, right: cw, top: 8, height: rowTop, child: _row(s, seatState, 42, top: true)),
                );
              case Side.left:
                children.add(
                  Positioned(left: 10, top: ch, bottom: ch, width: colSide, child: _column(s, seatState, right: false)),
                );
              case Side.right:
                children.add(
                  Positioned(right: 10, top: ch, bottom: ch, width: colSide, child: _column(s, seatState, right: true)),
                );
            }
          }
          children.add(_cornerCard(context, s, cw - 12));
        }
        return Stack(clipBehavior: Clip.none, children: children);
      },
    );
  }

  // 타일 줄

  static const _rackPad = 4.0, _rackBorder = 1.5;
  static const _rackInset = _rackPad + _rackBorder; // 받침 안쪽 여백 + 테두리

  /// 위·아래 줄: 순서는 왼쪽부터 작은 수. 줄은 주인 카드 쪽에 붙인다.
  /// 내가 조커를 놓을 차례면 타일 사이사이와 양 끝에 놓을 자리를 끼운다.
  Widget _row(Seat s, SeatState st, double maxW, {required bool top}) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = st.tiles.length;
        const gap = 3.0, slotRatio = 0.45;
        final placing = st.id == app.myId && app.myTurn && app.game!.phase == 'JOKER';
        final slots = placing ? n + 1 : 0;
        final room = c.maxWidth - _rackInset * 2 - gap * (n + slots - 1);
        final tw = n == 0 ? maxW : (room / (n + slotRatio * slots)).clamp(14.0, maxW);
        final th = tw * 1.42;
        final items = <Widget>[];
        for (var i = 0; i <= n; i++) {
          if (placing) items.add(_jokerSlot(i, tw * slotRatio, th));
          if (i < n) items.add(_tile(s, st, i, tw, th));
        }
        return Align(
          alignment: top ? Alignment.topRight : Alignment.bottomLeft,
          child: _rack(
            s,
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: top ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              children: _spaced(items, gap, true),
            ),
          ),
        );
      },
    );
  }

  /// 조커를 놓을 자리 하나. 누르면 그 자리번호로 JOKER를 보낸다.
  Widget _jokerSlot(int index, double w, double h) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      key: ValueKey('joker-slot-$index'),
      onTap: () => app.placeJoker(index),
      child: Container(
        width: w,
        height: h,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0x66FFC83A),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFFE09A1E), width: 1.5),
        ),
        child: FittedBox(
          child: Text('▼', style: txt(14, bold: true, color: const Color(0xFF8A5A00))),
        ),
      ),
    ),
  );

  /// 왼쪽·오른쪽 줄: 순서는 위부터 작은 수. 줄은 주인 카드 쪽에 붙인다
  Widget _column(Seat s, SeatState st, {required bool right}) {
    return LayoutBuilder(
      builder: (context, c) {
        final n = st.tiles.length;
        const gap = 3.0;
        final room = c.maxHeight - _rackInset * 2;
        final th = n == 0 ? 34.0 : ((room - gap * (n - 1)) / n).clamp(14.0, 34.0);
        final tw = th * 1.42;
        final tiles = [for (var i = 0; i < n; i++) _tile(s, st, i, tw, th)];
        return Align(
          alignment: right ? Alignment.bottomRight : Alignment.topLeft,
          child: _rack(s, Column(mainAxisSize: MainAxisSize.min, children: _spaced(tiles, gap, false))),
        );
      },
    );
  }

  /// 타일 받침: 카드의 차례 번호와 같은 색으로 깔아서 누구 줄인지 한눈에 보이게
  Widget _rack(Seat s, Widget child) {
    final color = Palette.seats[s.order % Palette.seats.length];
    return Container(
      padding: const EdgeInsets.all(_rackPad),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.6), width: _rackBorder),
      ),
      child: child,
    );
  }

  Widget _tile(Seat s, SeatState st, int i, double w, double h) {
    final t = st.tiles[i];
    final mine = st.id == app.myId;
    final game = app.game!;
    bool clickable;
    if (mine) {
      clickable = app.myTurn && game.phase == 'REVEAL_SELF' && !t.revealed;
    } else {
      clickable = app.myTurn && (game.phase == 'GUESS' || game.phase == 'CONTINUE') && st.alive && !t.revealed;
    }
    Widget tile = TileWidget(
      key: ValueKey('tile-${st.id}-$i'),
      tile: t,
      width: w,
      height: h,
      mine: mine,
      selected: app.targetId == st.id && app.targetIndex == i,
      clickable: clickable,
      onTap: clickable ? () => mine ? app.revealMine(i) : app.selectTarget(st.id, i) : null,
    );
    if (app.fxPlayer == st.id && app.fxIndex == i) {
      tile = PopIn(key: ValueKey('fx-${app.fxSeq}'), glow: true, from: 0.75, child: tile);
    }
    // 추리 노트: 남의 숨은 타일에 마우스를 올리면 올 수 있는 숫자를 보여 준다
    final note = mine || game.over || !app.noteOn
        ? null
        : candidatesFor(game, st.id, i, jokers: app.room?.jokers ?? false);
    if (note == null) return tile;
    return Tooltip(
      message: '추리 노트 (${t.colorName}): ${note.summary}',
      waitDuration: const Duration(milliseconds: 250),
      child: tile,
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

  // 귀퉁이 프로필 카드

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
        status = app.room?.member(m.id)?.away == true
            ? '연결 끊김, 기다리는 중'
            : turn
            ? '지금 차례!'
            : '공개 ${st.tiles.length - hidden}개';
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

/// 가운데 판의 구름 무늬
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
    final mine = game.turnId == app.myId;
    return Column(
      children: [
        SizedBox(
          height: 24,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(a),
                child: child,
              ),
            ),
            child: app.banner.isEmpty
                ? const SizedBox(key: ValueKey('no-banner'))
                : Container(
                    key: ValueKey(app.banner),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                    decoration: BoxDecoration(
                      color: Palette.navy,
                      border: Border.all(color: Colors.white70),
                    ),
                    child: Text(app.banner, style: txt(13, bold: true, color: Palette.turn)),
                  ),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _TileSpread(black: game.blackLeft, white: game.whiteLeft, canDraw: canDraw, onDraw: app.draw),
              ),
              const SizedBox(width: 10),
              _DrawnSlot(
                tile: game.drawn,
                mine: mine,
                label: game.drawn == null ? '뽑은 타일' : (mine ? '내가 뽑은 타일' : '${app.nameOf(game.turnId)}님이 뽑음'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        _NumberBoard(jokers: app.room?.jokers ?? false),
        const SizedBox(height: 6),
        _ActionBar(app: app),
      ],
    );
  }

  Widget _waiting(BuildContext context) {
    final room = app.room;
    if (room == null) return const SizedBox();
    if (app.watching) {
      return Center(
        child: RetroWindow(
          title: '관전 중 - ${room.title}',
          width: 330,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('인원 ${room.members.length} / ${room.max}명', style: txt(12)),
              const SizedBox(height: 6),
              Text('게임이 시작되면 여기서 함께 볼 수 있어요.', style: txt(12, color: Palette.notice)),
              Text('숨은 타일은 공개된 것만 숫자가 보여요.', style: txt(12, color: Palette.notice)),
              const SizedBox(height: 12),
              RetroButton(
                app.canJoin ? '참가하기' : '자리가 나면 참가할 수 있어요',
                key: const ValueKey('join'),
                primary: app.canJoin,
                height: 30,
                width: app.canJoin ? 150 : 230,
                onPressed: app.canJoin ? app.joinGame : null,
              ),
            ],
          ),
        ),
      );
    }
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
            if (room.jokers) Text('※ 조커 2개가 더미에 섞여요.', style: txt(12, color: Palette.notice)),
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

/// 가운데 더미: 실제 보드게임처럼 남은 타일을 뒤집어 흩어 놓는다. 아무 타일이나 누르면 그 색으로 한 장 뽑는다.
class _TileSpread extends StatelessWidget {
  final int black;
  final int white;
  final bool canDraw;
  final void Function(bool black) onDraw;
  const _TileSpread({required this.black, required this.white, required this.canDraw, required this.onDraw});

  static const _cols = 9, _rows = 3;

  /// 26자리(조커 포함): 흔들림(dx, dy), 기울기(rot), 색, 사라지는 순서(order)
  static final List<({double dx, double dy, double rot, bool black, double order})> _slots = () {
    final r = math.Random(1128);
    final colors = [for (var i = 0; i < 26; i++) i.isEven]..shuffle(r);
    return [
      for (var i = 0; i < 26; i++)
        (
          dx: r.nextDouble() * 2 - 1,
          dy: r.nextDouble() * 2 - 1,
          rot: r.nextDouble() * 2 - 1,
          black: colors[i],
          order: r.nextDouble(),
        ),
    ];
  }();

  /// 색마다 남은 개수만큼 자리를 고른다
  Set<int> _visible() {
    final out = <int>{};
    for (final b in [true, false]) {
      final idx = [
        for (var i = 0; i < 26; i++)
          if (_slots[i].black == b) i,
      ]..sort((x, y) => _slots[x].order.compareTo(_slots[y].order));
      out.addAll(idx.take(b ? black : white));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) {
              final cw = c.maxWidth / _cols, ch = c.maxHeight / _rows;
              final tw = math.min(cw * 0.66, ch * 0.62 / 1.4).clamp(12.0, 46.0);
              final th = tw * 1.4;
              final shown = _visible();
              var keyB = false, keyW = false;
              final tiles = <Widget>[];
              for (var i = 0; i < 26; i++) {
                if (!shown.contains(i)) continue;
                final sl = _slots[i];
                final x = (i % _cols + 0.5) * cw + sl.dx * (cw - tw) * 0.25;
                final y = (i ~/ _cols + 0.5) * ch + sl.dy * (ch - th) * 0.25;
                Key? key;
                if (sl.black && !keyB) {
                  key = const ValueKey('pile-B');
                  keyB = true;
                } else if (!sl.black && !keyW) {
                  key = const ValueKey('pile-W');
                  keyW = true;
                }
                tiles.add(
                  Positioned(
                    left: x - tw / 2,
                    top: y - th / 2,
                    child: Transform.rotate(
                      angle: sl.rot * 0.15,
                      child: _SpreadTile(
                        key: key,
                        black: sl.black,
                        width: tw,
                        height: th,
                        enabled: canDraw,
                        onTap: () => onDraw(sl.black),
                      ),
                    ),
                  ),
                );
              }
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  ...tiles,
                  if (black + white == 0)
                    Center(child: Text('더미가 비었어요', style: txt(13, bold: true, color: Palette.inkSoft))),
                ],
              );
            },
          ),
        ),
        SizedBox(
          height: 22,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _tag('검정 $black개'),
              const SizedBox(width: 6),
              _tag('흰색 $white개'),
              if (canDraw) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    '아무 타일이나 눌러 가져오세요',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: txt(11, bold: true, color: Palette.navy),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 흩어 놓은 뒷면 타일 하나: 내가 뽑을 차례면 금색으로 빛나고, 마우스를 올리면 살짝 들린다
class _SpreadTile extends StatefulWidget {
  final bool black;
  final double width;
  final double height;
  final bool enabled;
  final VoidCallback onTap;
  const _SpreadTile({
    super.key,
    required this.black,
    required this.width,
    required this.height,
    required this.enabled,
    required this.onTap,
  });

  @override
  State<_SpreadTile> createState() => _SpreadTileState();
}

class _SpreadTileState extends State<_SpreadTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final up = widget.enabled && _hover;
    final tile = Container(
      transform: Matrix4.translationValues(0, up ? -4 : 0, 0),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          if (widget.enabled)
            BoxShadow(color: const Color(0xFFFFC83A).withValues(alpha: up ? 0.95 : 0.45), blurRadius: up ? 10 : 5),
          const BoxShadow(color: Color(0x40000000), blurRadius: 2, offset: Offset(1, 2)),
        ],
      ),
      child: TileWidget(tile: TileView(widget.black, null, false), width: widget.width, height: widget.height),
    );
    if (!widget.enabled) return tile;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(onTap: widget.onTap, child: tile),
    );
  }
}

/// 이번 차례에 뽑은 타일 자리
class _DrawnSlot extends StatelessWidget {
  final TileView? tile;
  final bool mine;
  final String label;
  const _DrawnSlot({required this.tile, required this.mine, required this.label});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 92,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 86,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0x33FFFFFF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tile == null ? const Color(0x885E7C9A) : Palette.turn, width: 2),
            ),
            child: tile == null
                ? const Icon(Icons.help_outline, color: Color(0x885E7C9A), size: 28)
                : PopIn(
                    key: ValueKey('drawn-${tile!.black}-${tile!.number}'),
                    child: TileWidget(tile: tile!, width: 46, height: 66, mine: mine),
                  ),
          ),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: _tag(label)),
        ],
      ),
    );
  }
}

/// 숫자 판: 게임에 쓰는 타일(검정·흰색 0~11, 조커 방이면 J까지)을 늘어놓은 판.
class _NumberBoard extends StatelessWidget {
  final bool jokers;
  const _NumberBoard({required this.jokers});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
      decoration: BoxDecoration(
        color: const Color(0xE6EEF3F8),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Palette.tableLine),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final count = jokers ? 13 : 12;
          final w = ((box.maxWidth - 36) / count - 3).clamp(14.0, 34.0);
          final h = (w * 0.9).clamp(16.0, 24.0);
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final black in [true, false])
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 1.5),
                  child: Row(
                    children: [
                      SizedBox(width: 36, child: Text(black ? '검정' : '흰색', style: txt(11, bold: true))),
                      for (var n = 0; n < count; n++)
                        Padding(
                          padding: const EdgeInsets.only(right: 3),
                          child: Container(
                            width: w,
                            height: h,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: black ? Palette.blackTile : Palette.whiteTile,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: const Color(0xFF3B3F45)),
                            ),
                            child: Text(
                              n == 12 ? 'J' : '$n',
                              style: txt(
                                h * 0.55,
                                bold: true,
                                color: n == 12 ? jokerColor(black) : (black ? Colors.white : Palette.ink),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 내 줄 바로 위의 안내와 숫자 버튼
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
          '${app.watching ? '관전 중 · ' : ''}${app.nameOf(game.turnId)}님 차례입니다. ${switch (phase) {
            'DRAW' => '(타일을 뽑는 중)',
            'JOKER' => '(조커를 놓을 자리를 고르는 중)',
            'REVEAL_SELF' => '(자기 타일을 공개하는 중)',
            _ => '(추리하는 중)',
          }}';
    } else if (phase == 'JOKER') {
      text = '조커를 뽑았어요! 내 줄에서 조커를 놓을 자리(▼)를 누르세요.';
    } else if (phase == 'DRAW') {
      text = '내 차례! 가운데에서 검정이나 흰색 타일을 하나 눌러 가져오세요.';
    } else if (phase == 'REVEAL_SELF') {
      text = '더미가 비었습니다. 공개할 내 숨은 타일을 누르세요.';
    } else {
      numbers = true;
      stop = phase == 'CONTINUE';
      text = app.targetId == null
          ? (stop ? '맞혔습니다! 더 추리하려면 상대 타일을 고르고, 아니면 [멈추기]' : '추리할 상대의 숨은 타일을 누르세요.')
          : '${app.nameOf(app.targetId!)}님의 작은 쪽에서 ${app.targetIndex! + 1}번째 타일: 숫자를 고르세요.';
    }
    // 고른 타일의 추리 노트: 올 수 없는 숫자 버튼은 흐리게
    final note = numbers && app.noteOn && app.targetId != null
        ? candidatesFor(game, app.targetId!, app.targetIndex!, jokers: app.room?.jokers ?? false)
        : null;
    if (note != null) text += ' (추리 노트: ${note.count}가지)';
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
              if (numbers) ...[
                const SizedBox(width: 8),
                RetroButton(
                  app.noteOn ? '노트 켬' : '노트 끔',
                  key: const ValueKey('note'),
                  width: 58,
                  height: 20,
                  fontSize: 11,
                  onPressed: app.toggleNote,
                ),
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
                    faded: note != null && !note.allows(n),
                    onPressed: app.targetId == null ? null : () => app.guess(n),
                  ),
                if (app.room?.jokers == true)
                  RetroButton(
                    '조커',
                    key: const ValueKey('num-J'),
                    width: 48,
                    height: 26,
                    fontSize: 13,
                    faded: note != null && !note.joker,
                    onPressed: app.targetId == null ? null : () => app.guess(AppState.jokerGuess),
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
