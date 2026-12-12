// 추리 노트: 내가 본 타일과 정렬 규칙만으로 남의 숨은 타일에 올 수 있는 숫자를 추린다.
// 서버가 보내 준 정보(내 타일, 공개된 타일, 내가 뽑은 타일)만 쓰므로 숨은 숫자를 알아내는 것은 아니다.
import '../../protocol/models.dart';

/// 숨은 타일 하나에 올 수 있는 것
class Candidates {
  final List<int> numbers; // 작은 순
  final bool joker; // 조커일 수도 있는지

  const Candidates(this.numbers, this.joker);

  bool allows(int n) => numbers.contains(n);

  int get count => numbers.length + (joker ? 1 : 0);

  /// 예: "3, 4, 6, 7 또는 조커"
  String get summary {
    if (count == 0) return '없음';
    final nums = numbers.join(', ');
    if (!joker) return nums;
    return nums.isEmpty ? '조커' : '$nums 또는 조커';
  }
}

/// 정렬 순서 값: 숫자가 작은 순, 숫자가 같으면 검정이 먼저
int _order(int n, bool black) => n * 2 + (black ? 0 : 1);

/// playerId의 index번째 숨은 타일에 올 수 있는 숫자. 이미 숫자를 아는 타일이면 null.
///
/// 1. 같은 색 같은 숫자는 한 장뿐이므로, 내가 이미 본 타일(내 타일, 공개된 타일, 내가 뽑은 타일)은 뺀다.
/// 2. 숫자 타일은 작은 순으로 서 있으므로, 양옆에서 가장 가까운 아는 숫자 타일보다 커야(작아야) 한다.
///    조커가 없는 게임이면 그 사이(아는 타일이 없으면 줄 끝까지)의 숨은 타일도 각각 다른 숫자라서 그만큼 더 벌어진다.
Candidates? candidatesFor(GameView game, int playerId, int index, {bool jokers = false}) {
  final seat = game.seat(playerId);
  if (seat == null || index < 0 || index >= seat.tiles.length) return null;
  final target = seat.tiles[index];
  if (target.known || target.revealed) return null;

  final seen = <int>{};
  var jokerSeen = false;
  void see(TileView t) {
    if (t.number != null) seen.add(_order(t.number!, t.black));
    if (t.joker && t.black == target.black) jokerSeen = true;
  }

  for (final s in game.seats) {
    s.tiles.forEach(see);
  }
  if (game.drawn != null) see(game.drawn!);

  // 이 사이(양 끝 제외)의 순서 값만 올 수 있다. 줄 밖 양쪽에 가상의 -1, 24가 있다고 보고 시작한다.
  final n = seat.tiles.length;
  var low = -1 + (jokers ? 0 : index), high = 24 - (jokers ? 0 : n - 1 - index);
  for (var j = index - 1; j >= 0; j--) {
    final t = seat.tiles[j];
    if (t.number == null) continue;
    low = _order(t.number!, t.black) + (jokers ? 0 : index - j - 1);
    break;
  }
  for (var j = index + 1; j < seat.tiles.length; j++) {
    final t = seat.tiles[j];
    if (t.number == null) continue;
    high = _order(t.number!, t.black) - (jokers ? 0 : j - index - 1);
    break;
  }
  final numbers = <int>[];
  for (var k = 0; k <= 11; k++) {
    final o = _order(k, target.black);
    if (o > low && o < high && !seen.contains(o)) numbers.add(k);
  }
  return Candidates(numbers, jokers && !jokerSeen);
}
