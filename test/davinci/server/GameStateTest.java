package davinci.server;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Random;
import java.util.Set;

import davinci.common.Phase;
import davinci.common.Tile;

/** GameState 규칙 시험. 테스트 프레임워크 없이 main으로 돌린다. */
public final class GameStateTest {

    private static int passed;
    private static final List<String> failures = new ArrayList<>();

    private static final int A = 3;
    private static final int B = 5;
    private static final int C = 7;

    public static void main(String[] args) {
        run("정렬: 숫자 오름차순, 같으면 검정 먼저", GameStateTest::sorting);
        run("시작: 2인 4개씩, 정렬, 더미 16개", GameStateTest::startTwo);
        run("시작: 4인 3개씩, 24개가 모두 다름", GameStateTest::startFour);
        run("정보 은닉: 남의 숨은 타일과 뽑은 타일은 색만", GameStateTest::hiding);
        run("관전자는 공개된 타일만 숫자를 봄", GameStateTest::spectator);
        run("차례·단계가 틀리면 거절, 상태는 그대로", GameStateTest::rejects);
        run("맞힘 → 계속 → 멈춤: 숨긴 채 정렬 자리에 넣음", GameStateTest::correctThenStop);
        run("틀림: 뽑은 타일을 공개해서 넣고 차례 넘김", GameStateTest::wrongPlacesRevealed);
        run("잘못된 추리 대상·숫자 거절", GameStateTest::badGuessTargets);
        run("빈 더미: 차례가 GUESS로 시작, 틀리면 내 타일 공개", GameStateTest::emptyPiles);
        run("빈 더미에서 뽑기 거절", GameStateTest::drawFromEmptyPile);
        run("2인: 모두 공개되면 탈락하고 게임 끝", GameStateTest::twoPlayerGameOver);
        run("3인: 탈락자는 차례에서 빠지고 순위는 늦게 탈락한 순", GameStateTest::threePlayerRanks);
        run("기권: 자기 차례면 다음 사람으로", GameStateTest::forfeitOnTurn);
        run("기권: 2인이면 바로 게임 끝", GameStateTest::forfeitEndsGame);
        run("시간 초과: 뽑기 → 무작위 색, 추리 → 오답처럼 넣음, 계속 → 멈춤", GameStateTest::timeouts);
        run("시간 초과: 더미가 비면 맨 왼쪽 숨은 타일 공개", GameStateTest::timeoutEmptyPiles);
        run("조커: 뽑으면 JOKER 단계, 고른 자리에 넣음", GameStateTest::jokerPlace);
        run("조커: 숫자 타일은 조커를 건너 정렬 자리에", GameStateTest::jokerSkippedOnInsert);
        run("조커: J로 추리해 맞힘, 조커 없는 게임은 거절", GameStateTest::jokerGuess);
        run("조커: 시간 초과면 맨 오른쪽에 놓음", GameStateTest::jokerTimeout);
        run("무작위 게임 1000판(절반은 조커)이 규칙을 어기지 않고 끝나고, 숫자 타일은 늘 정렬", GameStateTest::randomGames);

        System.out.println();
        System.out.println("통과 " + passed + "개, 실패 " + failures.size() + "개");
        for (String f : failures) System.out.println("  실패: " + f);
        if (!failures.isEmpty()) System.exit(1);
    }

    // ---- 시험 ----

    private static void sorting() {
        List<Tile> tiles = new ArrayList<>(List.of(t("W5"), t("B6"), t("B5"), t("W0"), t("B11")));
        java.util.Collections.sort(tiles);
        check("B5 앞에 W0", tiles.toString(), "[W0, B5, W5, B6, B11]");
    }

    private static void startTwo() {
        GameState g = GameState.start(List.of(A, B), new Random(1));
        GameState.StateView v = g.stateFor(A);
        check("단계", v.phase(), Phase.DRAW);
        check("첫 차례", v.turnId(), A);
        check("더미 합", v.blackLeft() + v.whiteLeft(), 16);
        for (GameState.SeatView s : v.seats()) {
            check("타일 수", s.tiles().split("-").length, 4);
        }
        List<Tile> mine = parseOwn(v.seats().get(0).tiles());
        List<Tile> sorted = new ArrayList<>(mine);
        java.util.Collections.sort(sorted);
        check("정렬됨", mine.toString(), sorted.toString());
    }

    private static void startFour() {
        GameState g = GameState.start(List.of(1, 2, 3, 4), new Random(2));
        GameState.StateView v = g.stateFor(-1);
        check("더미 합", v.blackLeft() + v.whiteLeft(), 12);
        Set<String> seen = new HashSet<>();
        int count = 0;
        for (int id : List.of(1, 2, 3, 4)) {
            String tiles = g.stateFor(id).seats().get(id - 1).tiles();
            check("타일 수", tiles.split("-").length, 3);
            for (String code : tiles.split("-")) {
                seen.add(code);
                count++;
            }
        }
        check("겹치는 타일 없음", seen.size(), count);
    }

    private static void hiding() throws GameException {
        GameState g = twoPlayer();
        g.draw(A, Tile.Color.WHITE);
        GameState.StateView forA = g.stateFor(A);
        GameState.StateView forB = g.stateFor(B);
        check("A가 보는 자기 줄", forA.seats().get(0).tiles(), "B0-W3-B7-B9");
        check("A가 보는 B 줄", forA.seats().get(1).tiles(), "W?-B?-B?-W?");
        check("B가 보는 A 줄", forB.seats().get(0).tiles(), "B?-W?-B?-B?");
        check("A가 보는 뽑은 타일", forA.drawn(), "W8");
        check("B가 보는 뽑은 타일", forB.drawn(), "W?");

        g.guess(A, B, 2, 5); // B5 맞힘
        check("공개된 타일은 모두 봄", g.stateFor(A).seats().get(1).tiles(), "W?-B?-B5*-W?");
    }

    private static void spectator() throws GameException {
        GameState g = twoPlayer();
        g.draw(A, Tile.Color.BLACK);
        g.guess(A, B, 2, 5);
        GameState.StateView v = g.stateFor(99);
        check("A 줄", v.seats().get(0).tiles(), "B?-W?-B?-B?");
        check("B 줄", v.seats().get(1).tiles(), "W?-B?-B5*-W?");
        check("뽑은 타일", v.drawn(), "B?");
    }

    private static void rejects() throws GameException {
        GameState g = twoPlayer();
        expect(GameException.NOT_YOUR_TURN, () -> g.draw(B, Tile.Color.WHITE));
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, 0, 1)); // 뽑기 전 추리
        expect(GameException.BAD_MOVE, () -> g.stop(A));
        expect(GameException.BAD_MOVE, () -> g.reveal(A, 0));
        expect(GameException.BAD_MOVE, () -> g.draw(A, null));
        check("거절 뒤 단계 그대로", g.phase(), Phase.DRAW);

        g.draw(A, Tile.Color.WHITE);
        expect(GameException.BAD_MOVE, () -> g.draw(A, Tile.Color.WHITE)); // 두 번 뽑기
        expect(GameException.NOT_YOUR_TURN, () -> g.guess(B, A, 0, 0));
        String before = g.stateFor(A).toString();
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, 2, 12));
        check("거절 뒤 상태 그대로", g.stateFor(A).toString(), before);
    }

    private static void correctThenStop() throws GameException {
        GameState g = twoPlayer();
        g.draw(A, Tile.Color.WHITE); // W8
        List<GameEvent> ev = g.guess(A, B, 2, 5);
        check("이벤트", ev, List.of(new GameEvent.Guessed(A, B, 2, 5, true)));
        check("단계", g.phase(), Phase.CONTINUE);

        ev = g.guess(A, B, 0, 1); // W1 맞힘, 계속
        check("두 번째 맞힘", ev, List.of(new GameEvent.Guessed(A, B, 0, 1, true)));

        ev = g.stop(A);
        check("멈춤 이벤트", ev, List.of(new GameEvent.Placed(A, 3, false), new GameEvent.Turn(B)));
        check("A 줄에 숨긴 채 들어감", g.stateFor(A).seats().get(0).tiles(), "B0-W3-B7-W8-B9");
        check("B에게는 숨김", g.stateFor(B).seats().get(0).tiles(), "B?-W?-B?-W?-B?");
        check("뽑은 타일 비움", g.stateFor(A).drawn(), "");
        check("B 차례 뽑기", g.phase(), Phase.DRAW);
        check("차례", g.currentPlayerId(), B);
    }

    private static void wrongPlacesRevealed() throws GameException {
        GameState g = twoPlayer();
        g.draw(A, Tile.Color.BLACK); // B8
        List<GameEvent> ev = g.guess(A, B, 1, 3); // 실제 B2
        check("이벤트", ev, List.of(new GameEvent.Guessed(A, B, 1, 3, false),
                new GameEvent.Placed(A, 3, true), new GameEvent.Turn(B)));
        check("B가 보는 A 줄", g.stateFor(B).seats().get(0).tiles(), "B?-W?-B?-B8*-B?");
        check("B의 타일은 그대로 숨김", g.stateFor(A).seats().get(1).tiles(), "W?-B?-B?-W?");
    }

    private static void badGuessTargets() throws GameException {
        GameState g = twoPlayer();
        g.draw(A, Tile.Color.BLACK);
        expect(GameException.BAD_MOVE, () -> g.guess(A, A, 0, 0)); // 자기 자신
        expect(GameException.BAD_MOVE, () -> g.guess(A, 42, 0, 0)); // 없는 사람
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, 4, 0)); // 범위 밖
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, -1, 0));
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, 0, -1));
        g.guess(A, B, 2, 5);
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, 2, 5)); // 이미 공개
    }

    private static void timeouts() throws GameException {
        GameState g = twoPlayer();
        expect(GameException.NOT_YOUR_TURN, () -> g.timeout(B));
        List<GameEvent> ev = g.timeout(A);
        check("뽑기 대신: 알림 없음", ev, List.of());
        check("뽑은 뒤 추리 단계", g.phase(), Phase.GUESS);
        check("뽑은 타일이 생김", g.stateFor(A).drawn().isEmpty(), false);

        ev = g.timeout(A);
        check("추리 대신: 공개해서 넣고 차례 넘김", ev.get(ev.size() - 1), new GameEvent.Turn(B));
        check("넣은 타일은 공개", ev.get(0) instanceof GameEvent.Placed && ((GameEvent.Placed) ev.get(0)).revealed(), true);
        check("A 줄 5개", g.stateFor(B).seats().get(0).tiles().split("-").length, 5);

        g.timeout(B); // 남은 더미에서 뽑음
        g.guess(B, A, 0, 0); // A의 B0 맞힘 → CONTINUE
        check("계속 단계", g.phase(), Phase.CONTINUE);
        ev = g.timeout(B);
        check("계속 대신 멈춤: 숨겨서 넣음", ((GameEvent.Placed) ev.get(0)).revealed(), false);
        check("다시 A 차례", g.currentPlayerId(), A);
    }

    private static void timeoutEmptyPiles() throws GameException {
        GameState g = new GameState(List.of(A, B),
                List.of(tiles("B0 W3"), tiles("W1 B2")), List.of(), List.of(), new Random(0));
        List<GameEvent> ev = g.timeout(A);
        check("차례 넘김", ev, List.of(new GameEvent.Turn(B)));
        check("맨 왼쪽 숨은 타일 공개", g.stateFor(B).seats().get(0).tiles(), "B0*-W?");
        g.guess(B, A, 1, 9); // 틀림 → REVEAL_SELF
        ev = g.timeout(B);
        check("REVEAL_SELF 대신 맨 왼쪽 공개", g.stateFor(A).seats().get(1).tiles(), "W1*-B?");
    }

    private static void emptyPiles() throws GameException {
        GameState g = new GameState(List.of(A, B),
                List.of(tiles("B0 W3"), tiles("W1 B2")), List.of(), List.of(), new Random(0));
        check("뽑기 없이 추리부터", g.phase(), Phase.GUESS);
        expect(GameException.BAD_MOVE, () -> g.draw(A, Tile.Color.BLACK));

        List<GameEvent> ev = g.guess(A, B, 0, 4);
        check("틀림만 알림", ev, List.of(new GameEvent.Guessed(A, B, 0, 4, false)));
        check("내 타일 공개 단계", g.phase(), Phase.REVEAL_SELF);
        expect(GameException.BAD_MOVE, () -> g.reveal(A, 2));

        ev = g.reveal(A, 1);
        check("차례 넘김", ev, List.of(new GameEvent.Turn(B)));
        check("공개됨", g.stateFor(B).seats().get(0).tiles(), "B?-W3*");
        expect(GameException.BAD_MOVE, () -> g.stop(B));

        g.guess(B, A, 0, 0); // A의 마지막 숨은 타일을 맞힘
        check("게임 끝", g.phase(), Phase.OVER);
    }

    private static void drawFromEmptyPile() throws GameException {
        GameState g = new GameState(List.of(A, B),
                List.of(tiles("B0 W3"), tiles("W1 B2")), List.of(t("B5")), List.of(), new Random(0));
        expect(GameException.BAD_MOVE, () -> g.draw(A, Tile.Color.WHITE));
        g.draw(A, Tile.Color.BLACK);
        check("검정 더미 0", g.stateFor(A).blackLeft(), 0);
        g.guess(A, B, 0, 1);
        g.stop(A);
        check("두 더미가 비면 B는 GUESS부터", g.phase(), Phase.GUESS);
    }

    private static void twoPlayerGameOver() throws GameException {
        GameState g = new GameState(List.of(A, B),
                List.of(tiles("B0 W3"), tiles("W1 B2")), List.of(t("B5")), List.of(t("W9")), new Random(0));
        g.draw(A, Tile.Color.WHITE);
        g.guess(A, B, 0, 1);
        List<GameEvent> ev = g.guess(A, B, 1, 2);
        check("이벤트 순서", ev, List.of(
                new GameEvent.Guessed(A, B, 1, 2, true),
                new GameEvent.Eliminated(B),
                new GameEvent.GameOver(List.of(new GameEvent.Rank(1, A), new GameEvent.Rank(2, B)))));
        check("단계", g.phase(), Phase.OVER);
        GameState.StateView v = g.stateFor(B);
        check("끝나면 모두 공개", v.seats().get(0).tiles(), "B0*-W3*");
        check("뽑은 타일도 공개", v.drawn(), "W9*");
        check("B 탈락", v.seats().get(1).alive(), false);
        expect(GameException.BAD_MOVE, () -> g.stop(A));
    }

    private static void threePlayerRanks() throws GameException {
        GameState g = new GameState(List.of(A, B, C),
                List.of(tiles("B0 W3"), tiles("W1"), tiles("B2 W2")), List.of(), List.of(), new Random(0));
        List<GameEvent> ev = g.guess(A, B, 0, 1); // B 탈락
        check("B 탈락", ev, List.of(new GameEvent.Guessed(A, B, 0, 1, true), new GameEvent.Eliminated(B)));
        check("계속", g.phase(), Phase.CONTINUE);
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, 0, 1)); // 탈락한 사람
        ev = g.stop(A);
        check("B를 건너뜀", ev, List.of(new GameEvent.Turn(C)));

        g.guess(C, A, 0, 0);
        ev = g.guess(C, A, 1, 3);
        check("C 승리, A 2위, B 3위", ev.get(ev.size() - 1), new GameEvent.GameOver(List.of(
                new GameEvent.Rank(1, C), new GameEvent.Rank(2, A), new GameEvent.Rank(3, B))));
    }

    private static void forfeitOnTurn() throws GameException {
        GameState g = new GameState(List.of(A, B, C),
                List.of(tiles("B0 W3"), tiles("W1"), tiles("B2 W2")), List.of(t("B9")), List.of(), new Random(0));
        g.draw(A, Tile.Color.BLACK);
        List<GameEvent> ev = g.forfeit(A);
        check("다음 차례", ev, List.of(new GameEvent.Turn(B)));
        check("A 탈락, 모두 공개", g.stateFor(B).seats().get(0).tiles(), "B0*-W3*-B9*");
        check("A 탈락", g.isAlive(A), false);
        check("두 번 기권은 무시", g.forfeit(A), List.of());
        check("남의 차례에 기권", g.forfeit(C), List.of(new GameEvent.GameOver(List.of(
                new GameEvent.Rank(1, B), new GameEvent.Rank(2, C), new GameEvent.Rank(3, A)))));
    }

    private static void forfeitEndsGame() {
        GameState g = twoPlayer();
        List<GameEvent> ev = g.forfeit(B);
        check("게임 끝", ev, List.of(new GameEvent.GameOver(List.of(
                new GameEvent.Rank(1, A), new GameEvent.Rank(2, B)))));
        check("단계", g.phase(), Phase.OVER);
    }

    /** 규칙에 맞는 무작위 수만 두어서 게임이 반드시 끝나고, 은닉이 깨지지 않는지 본다. */
    private static void randomGames() throws GameException {
        Random r = new Random(12345);
        for (int game = 0; game < 1000; game++) {
            int n = 2 + r.nextInt(3);
            List<Integer> ids = new ArrayList<>();
            for (int i = 0; i < n; i++) ids.add(10 + i);
            GameState g = GameState.start(ids, new Random(r.nextLong()), game % 2 == 1);
            int steps = 0;
            while (!g.isOver()) {
                if (++steps > 10_000) {
                    fail("게임 " + game + "이 끝나지 않음");
                    return;
                }
                int me = g.currentPlayerId();
                checkHidden(g, ids);
                switch (g.phase()) {
                    case DRAW -> {
                        GameState.StateView v = g.stateFor(me);
                        Tile.Color c = v.blackLeft() == 0 ? Tile.Color.WHITE
                                : v.whiteLeft() == 0 ? Tile.Color.BLACK
                                : r.nextBoolean() ? Tile.Color.BLACK : Tile.Color.WHITE;
                        g.draw(me, c);
                    }
                    case JOKER -> {
                        int size = g.stateFor(me).seats().get(ids.indexOf(me)).tiles().split("-").length;
                        g.placeJoker(me, r.nextInt(size + 1));
                    }
                    case GUESS, CONTINUE -> {
                        if (g.phase() == Phase.CONTINUE && r.nextInt(3) == 0) {
                            g.stop(me);
                            break;
                        }
                        List<int[]> targets = new ArrayList<>();
                        for (GameState.SeatView s : g.stateFor(me).seats()) {
                            if (s.playerId() == me || !s.alive()) continue;
                            String[] codes = s.tiles().split("-");
                            for (int i = 0; i < codes.length; i++) {
                                if (codes[i].endsWith("?")) targets.add(new int[] {s.playerId(), i});
                            }
                        }
                        int[] pick = targets.get(r.nextInt(targets.size()));
                        int guess = g.hasJokers() && r.nextInt(13) == 0 ? Tile.JOKER : r.nextInt(12);
                        g.guess(me, pick[0], pick[1], guess);
                    }
                    case REVEAL_SELF -> {
                        String[] codes = g.stateFor(me).seats().get(ids.indexOf(me)).tiles().split("-");
                        for (int i = 0; i < codes.length; i++) {
                            if (!codes[i].endsWith("*")) {
                                g.reveal(me, i);
                                break;
                            }
                        }
                    }
                    default -> throw new IllegalStateException("예상 밖 단계 " + g.phase());
                }
            }
            int alive = 0;
            for (int id : ids) {
                if (g.isAlive(id)) alive++;
            }
            if (alive != 1) fail("게임 " + game + " 생존자 " + alive + "명");
            for (GameState.SeatView s : g.stateFor(ids.get(0)).seats()) {
                Tile prev = null;
                for (String code : s.tiles().split("-")) {
                    if (code.contains("J")) continue;
                    Tile cur = t(code.replace("*", ""));
                    if (prev != null && prev.compareTo(cur) > 0) fail("게임 " + game + " 정렬 깨짐: " + s.tiles());
                    prev = cur;
                }
            }
        }
    }

    private static GameState jokerGame(String black, String white) {
        return new GameState(List.of(A, B),
                List.of(tiles("B9 B0 W3 B7"), tiles("W10 B5 W1 B2")),
                tiles(black), tiles(white), new Random(0));
    }

    private static void jokerPlace() throws GameException {
        GameState g = jokerGame("BJ", "W8");
        g.draw(A, Tile.Color.BLACK);
        check("조커를 뽑으면 JOKER 단계", g.phase(), Phase.JOKER);
        check("뽑은 사람은 조커를 봄", g.stateFor(A).drawn(), "BJ");
        check("상대는 색만", g.stateFor(B).drawn(), "B?");
        expect(GameException.BAD_MOVE, () -> g.guess(A, B, 0, 1)); // 놓을 자리부터
        expect(GameException.BAD_MOVE, () -> g.placeJoker(A, 5)); // 줄은 4개라 0~4
        expect(GameException.NOT_YOUR_TURN, () -> g.placeJoker(B, 0));
        g.placeJoker(A, 1);
        check("자리를 고르면 GUESS", g.phase(), Phase.GUESS);
        List<GameEvent> ev = g.guess(A, B, 0, 11); // 실제 W1
        check("틀리면 고른 자리에 공개해서 넣음", ev, List.of(new GameEvent.Guessed(A, B, 0, 11, false),
                new GameEvent.Placed(A, 1, true), new GameEvent.Turn(B)));
        check("B가 보는 A 줄", g.stateFor(B).seats().get(0).tiles(), "B?-BJ*-W?-B?-B?");
    }

    private static void jokerSkippedOnInsert() throws GameException {
        GameState g = jokerGame("BJ", "W5 W6");
        g.draw(A, Tile.Color.BLACK);
        g.placeJoker(A, 1);
        g.guess(A, B, 0, 11); // 틀림: A 줄 B0 BJ* W3 B7 B9
        g.draw(B, Tile.Color.WHITE);
        g.guess(B, A, 0, 11); // 틀림
        g.draw(A, Tile.Color.WHITE); // 남은 W5 또는 W6
        List<GameEvent> ev = g.guess(A, B, 0, 11);
        check("W5·W6은 조커 뒤 W3 다음, B7 앞", ev.get(1), new GameEvent.Placed(A, 3, true));
        String[] row = g.stateFor(B).seats().get(0).tiles().split("-");
        check("조커는 그대로 1번 자리", row[1], "BJ*");
        check("3번 자리가 넣은 흰 타일", row[3].startsWith("W") && row[3].endsWith("*"), true);
    }

    private static void jokerGuess() throws GameException {
        GameState g = new GameState(List.of(A, B),
                List.of(tiles("B9 B0 W3 B7"), tiles("W10 WJ W1 B2")),
                List.of(t("B8")), List.of(t("W8")), new Random(0));
        check("B의 조커는 A에게 색만", g.stateFor(A).seats().get(1).tiles(), "W?-W?-B?-W?");
        check("B 본인은 조커를 봄", g.stateFor(B).seats().get(1).tiles(), "WJ-W1-B2-W10");
        g.draw(A, Tile.Color.BLACK);
        List<GameEvent> ev = g.guess(A, B, 0, Tile.JOKER);
        check("J로 맞힘", ev, List.of(new GameEvent.Guessed(A, B, 0, Tile.JOKER, true)));
        check("맞힌 조커는 공개", g.stateFor(A).seats().get(1).tiles(), "WJ*-W?-B?-W?");
        ev = g.guess(A, B, 1, Tile.JOKER);
        check("숫자 타일을 J로 추리하면 틀림", ev.get(0), new GameEvent.Guessed(A, B, 1, Tile.JOKER, false));

        GameState plain = twoPlayer();
        plain.draw(A, Tile.Color.BLACK);
        expect(GameException.BAD_MOVE, () -> plain.guess(A, B, 0, Tile.JOKER));
    }

    private static void jokerTimeout() throws GameException {
        GameState g = jokerGame("BJ", "W8");
        g.draw(A, Tile.Color.BLACK);
        check("JOKER 시간 초과: 알림 없음", g.timeout(A), List.of());
        check("GUESS로 넘어감", g.phase(), Phase.GUESS);
        List<GameEvent> ev = g.timeout(A);
        check("추리도 안 하면 맨 오른쪽에 공개해서 넣음", ev.get(0), new GameEvent.Placed(A, 4, true));
        check("B가 보는 A 줄", g.stateFor(B).seats().get(0).tiles(), "B?-W?-B?-B?-BJ*");
    }

    /** 각 사람이 받는 STATE에 남의 숨은 타일 숫자가 없는지. */
    private static void checkHidden(GameState g, List<Integer> ids) {
        for (int viewer : ids) {
            GameState.StateView v = g.stateFor(viewer);
            for (GameState.SeatView s : v.seats()) {
                if (s.playerId() == viewer) continue;
                for (String code : s.tiles().split("-")) {
                    if (!code.endsWith("*") && !code.endsWith("?")) {
                        fail("은닉 깨짐: " + viewer + "가 " + s.playerId() + "의 " + code + "를 봄");
                    }
                }
            }
            if (viewer != v.turnId() && !v.drawn().isEmpty() && !v.drawn().endsWith("?")) {
                fail("은닉 깨짐: " + viewer + "가 뽑은 타일 " + v.drawn() + "를 봄");
            }
        }
    }

    // ---- 도우미 ----

    /** A: B0 W3 B7 B9 / B: W1 B2 B5 W10 / 더미 검정 B8, 흰 W8. */
    private static GameState twoPlayer() {
        return new GameState(List.of(A, B),
                List.of(tiles("B9 B0 W3 B7"), tiles("W10 B5 W1 B2")),
                List.of(t("B8")), List.of(t("W8")), new Random(0));
    }

    private static Tile t(String code) {
        String n = code.substring(1);
        return new Tile(Tile.Color.fromCode(code.substring(0, 1)), n.equals("J") ? Tile.JOKER : Integer.parseInt(n));
    }

    private static List<Tile> tiles(String codes) {
        List<Tile> list = new ArrayList<>();
        for (String c : codes.split(" ")) list.add(t(c));
        return list;
    }

    private static List<Tile> parseOwn(String tiles) {
        List<Tile> list = new ArrayList<>();
        for (String c : tiles.split("-")) list.add(t(c.replace("*", "")));
        return list;
    }

    private interface Body {
        void run() throws Exception;
    }

    private interface Call {
        Object call() throws GameException;
    }

    private static void run(String name, Body body) {
        int before = failures.size();
        try {
            body.run();
        } catch (Exception e) {
            fail("예외 " + e);
        }
        if (failures.size() == before) {
            passed++;
            System.out.println("[통과] " + name);
        } else {
            System.out.println("[실패] " + name);
            for (int i = before; i < failures.size(); i++) failures.set(i, name + " - " + failures.get(i));
        }
    }

    private static void check(String what, Object actual, Object expected) {
        if (!expected.equals(actual)) fail(what + ": 기대 " + expected + ", 실제 " + actual);
    }

    private static void expect(String code, Call call) {
        try {
            call.call();
            fail(code + " 예외가 나야 하는데 성공함");
        } catch (GameException e) {
            if (!code.equals(e.code())) fail(code + " 대신 " + e.code() + ": " + e.getMessage());
        }
    }

    private static void fail(String message) {
        failures.add(message);
    }
}
