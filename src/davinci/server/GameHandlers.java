package davinci.server;

import static davinci.common.Proto.encode;

import java.io.IOException;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;

import davinci.common.Msg;
import davinci.common.Phase;
import davinci.common.Proto;
import davinci.common.Tile;

/**
 * 게임 진행 담당 명령어: START, DRAW·JOKER·GUESS·STOP·REVEAL. 제한시간, STATE, 결과와 전적 저장.
 * 대기실과 방 명령어는 RoomHandlers에 있고, register에서 함께 등록한다.
 */
final class GameHandlers {
    /** 규칙 판정 하나. */
    private interface Move {
        List<GameEvent> apply(GameState g) throws GameException;
    }

    private final Hub hub;
    private final GameServer server;
    private final RoomHandlers rooms;
    private final Map<Integer, String> names = new HashMap<>(); // 게임에 나온 사람 이름
    private final Random random = new Random();

    GameHandlers(Hub hub, GameServer server) {
        this.hub = hub;
        this.server = server;
        this.rooms = new RoomHandlers(hub, server, this);
    }

    void register() {
        rooms.register();
        hub.on(Proto.START, (u, m) -> start(u));
        hub.on(Proto.DRAW, (u, m) -> play(u, g -> g.draw(u.id, Tile.Color.fromCode(m.s(0)))));
        hub.on(Proto.JOKER, (u, m) -> play(u, g -> g.placeJoker(u.id, m.i(0, -1))));
        hub.on(Proto.GUESS, (u, m) -> guess(u, m));
        hub.on(Proto.STOP, (u, m) -> play(u, g -> g.stop(u.id)));
        hub.on(Proto.REVEAL, (u, m) -> play(u, g -> g.reveal(u.id, m.i(0, -1))));
        // 게임 중인 참가자는 끊겨도 바로 기권시키지 않고 잠깐 자리를 지킨다
        hub.keepSeatWhen(u -> u.room != null && u.room.playing() && u.room.members.contains(u)
                && u.room.game.isAlive(u.id));
    }

    // 게임 시작

    private void start(User u) {
        Room r = u.room;
        if (r == null) {
            u.send(Hub.error("NO_ROOM", "방에 들어가 있지 않아요."));
            return;
        }
        if (r.host() != u) {
            u.send(Hub.error("NOT_HOST", "방장만 시작할 수 있어요."));
            return;
        }
        if (r.playing()) {
            u.send(Hub.error("BAD_MOVE", "이미 게임 중이에요."));
            return;
        }
        boolean allReady = r.members.size() >= 2;
        for (User o : r.members) if (o != u && !r.ready.contains(o.id)) allReady = false;
        if (!allReady) {
            u.send(Hub.error("NOT_READY", "2명 이상 모이고 방장 말고 모두 준비해야 시작할 수 있어요."));
            return;
        }
        List<Integer> ids = new ArrayList<>();
        List<String> order = new ArrayList<>();
        for (User o : r.members) {
            ids.add(o.id);
            order.add(Proto.record(o.id, o.name));
            names.put(o.id, o.name);
        }
        r.game = GameState.start(ids, random, r.jokers);
        int each = GameState.startingTiles(ids.size());
        server.log("게임 시작: 방 #" + r.id + " " + ids.size() + "명, " + each + "개씩" + (r.jokers ? ", 조커 포함" : ""));
        hub.sendTo(r.everyone(), encode(Proto.GAMESTART, Proto.list(order)));
        hub.sendTo(r.everyone(), encode(Proto.SYS, "게임을 시작해요! " + ids.size() + "명이라 " + each + "개씩 받았어요."
                + (r.jokers ? " 조커 2개가 더미에 섞여 있어요." : "")));
        armTimer(r);
        sendState(r);
        hub.sendTo(r.everyone(), encode(Proto.TURN, r.game.currentPlayerId()));
        rooms.sendLobby();
    }

    // RoomHandlers가 부르는 것

    /** 게임 중인 참가자가 방을 나가면 기권시킨다. 게임 중이 아니거나 이미 탈락했으면 null. */
    List<GameEvent> forfeit(Room r, User u, boolean dropped) {
        if (!r.playing() || !r.game.isAlive(u.id)) return null;
        List<GameEvent> events = r.game.forfeit(u.id);
        String why = dropped ? "접속이 끊겼어요." : "방에서 나갔어요.";
        hub.sendTo(r.everyone(), encode(Proto.FORFEIT, u.id, why));
        server.log("기권: " + u.name + " (방 #" + r.id + ", " + why + ")");
        return events;
    }

    /** 게임 중에 들어온 관전자와 다시 연결된 사람에게 순서와 지금 상태를 보낸다. */
    void showGame(Room r, User u) {
        u.send(gameStartLine(r));
        sendStateTo(r, u);
    }

    // 게임 진행

    private void guess(User u, Msg m) {
        int target = m.i(0, -1), index = m.i(1, -1);
        int number = "J".equalsIgnoreCase(m.s(2).trim()) ? Tile.JOKER : m.i(2, -2);
        if (m.size() < 3 || target < 0 || index < 0 || number < Tile.JOKER) {
            u.send(Hub.error("BAD_FORMAT", "추리 형식이 맞지 않아요."));
            return;
        }
        play(u, g -> g.guess(u.id, target, index, number));
    }

    /** 게임 요청을 판정하고, 결과를 방 사람들에게 보낸다. 규칙에 어긋나면 보낸 사람에게만 ERROR. */
    private void play(User u, Move move) {
        Room r = u.room;
        if (r != null && r.watchers.contains(u)) {
            u.send(Hub.error("BAD_MOVE", "관전 중에는 둘 수 없어요."));
            return;
        }
        if (r == null || r.game == null || !r.game.hasPlayer(u.id)) {
            u.send(Hub.error("BAD_MOVE", "게임 중이 아니에요."));
            return;
        }
        try {
            afterMove(r, move.apply(r.game));
        } catch (GameException e) {
            u.send(Hub.error(e.code(), e.getMessage()));
        }
    }

    /** 판정 결과를 차례대로 보내고, 한 사람씩 STATE를 보낸다. GAMEOVER는 마지막 STATE 뒤에 보낸다. */
    void afterMove(Room r, List<GameEvent> events) {
        GameEvent.GameOver over = null;
        for (GameEvent e : events) {
            if (e instanceof GameEvent.GameOver g) over = g;
            String line = eventLine(e);
            if (line != null) hub.sendTo(r.everyone(), line);
        }
        if (over == null) armTimer(r);
        else r.cancelTimer();
        sendState(r);
        if (over != null) finish(r, over);
    }

    /** 판정 결과 → 프로토콜 메시지. 이벤트 종류가 늘면 컴파일러가 빠진 곳을 잡도록 default를 두지 않는다. */
    private String eventLine(GameEvent e) {
        return switch (e) {
            case GameEvent.Guessed g -> encode(Proto.GUESSED, g.guesserId(), g.targetId(), g.index(),
                    g.number() == Tile.JOKER ? "J" : String.valueOf(g.number()), g.correct() ? "OK" : "NO");
            case GameEvent.Placed p -> encode(Proto.PLACED, p.playerId(), p.index(), p.revealed() ? 1 : 0);
            case GameEvent.Eliminated x -> encode(Proto.ELIM, x.playerId());
            case GameEvent.Turn t -> encode(Proto.TURN, t.playerId());
            case GameEvent.GameOver g -> null; // GAMEOVER는 마지막 STATE 뒤에 finish가 보낸다
        };
    }

    /** 방 안 한 사람씩 따로 STATE를 만든다. 남의 숨은 타일은 GameState.stateFor가 색만 넣어 준다. */
    private void sendState(Room r) {
        for (User u : r.everyone()) sendStateTo(r, u);
    }

    /** 관전자는 게임에 없는 ID라서 stateFor가 공개된 타일의 숫자만 넣어 준다. */
    private void sendStateTo(Room r, User u) {
        GameState.StateView v = r.game.stateFor(u.id);
        List<String> seats = new ArrayList<>();
        for (GameState.SeatView s : v.seats()) seats.add(Proto.record(s.playerId(), s.alive() ? 1 : 0, s.tiles()));
        u.send(encode(Proto.STATE, v.phase(), v.turnId(), v.blackLeft(), v.whiteLeft(), r.secondsLeft(),
                v.drawn(), Proto.list(seats)));
    }

    private void finish(Room r, GameEvent.GameOver over) {
        List<String> ranks = new ArrayList<>();
        for (GameEvent.Rank k : over.ranks()) ranks.add(Proto.record(k.rank(), k.playerId(), names.get(k.playerId())));
        hub.sendTo(r.everyone(), encode(Proto.GAMEOVER, Proto.list(ranks)));
        server.log("게임 끝: 방 #" + r.id + " 1등 " + names.get(over.ranks().get(0).playerId()));
        saveRecord(over);
        r.game = null; // 방은 다시 대기 상태로
        r.ready.clear();
        rooms.sendRoomInfo(r);
        rooms.sendLobby();
        for (User u : new ArrayList<>(r.members)) hub.dropAway(u); // 끊긴 채로 게임이 끝난 사람은 이제 내보낸다
    }

    /** 전적 파일에 남긴다: 1등은 승, 나머지는 패. 저장에 실패해도 게임은 계속한다. */
    private void saveRecord(GameEvent.GameOver over) {
        List<String> losers = new ArrayList<>();
        for (GameEvent.Rank k : over.ranks()) if (k.rank() > 1) losers.add(names.get(k.playerId()));
        server.records.addGame(names.get(over.ranks().get(0).playerId()), losers);
        try {
            server.records.save();
        } catch (IOException e) {
            server.log("전적 저장 실패: " + e.getMessage());
        }
    }

    // 제한시간

    /** 단계가 바뀔 때마다 부른다. 제한시간이 있으면 그 시간 뒤에 onTimeout이 실행되게 건다. */
    private void armTimer(Room r) {
        r.cancelTimer();
        r.seq++;
        if (r.timeLimit <= 0 || r.game == null || r.game.isOver()) return;
        int seq = r.seq;
        r.deadline = System.currentTimeMillis() + r.timeLimit * 1000L;
        r.timer = server.schedule(() -> onTimeout(r, seq), r.timeLimit * 1000L);
    }

    private void onTimeout(Room r, int seq) {
        if (seq != r.seq || r.game == null || r.game.isOver()) return; // 그사이 누가 두었으면 무시
        int pid = r.game.currentPlayerId();
        Phase phase = r.game.phase();
        try {
            List<GameEvent> events = r.game.timeout(pid);
            hub.sendTo(r.everyone(), encode(Proto.TIMEOUT, pid, phase));
            server.log("시간 초과: " + names.get(pid) + " (" + phase + ")");
            afterMove(r, events);
        } catch (GameException e) {
            server.log("시간 초과 처리 실패: " + e.getMessage());
        }
    }

    // 보내기

    /** 게임 순서(ID,닉네임) */
    private String gameStartLine(Room r) {
        List<String> order = new ArrayList<>();
        for (int id : r.game.playerIds()) order.add(Proto.record(id, names.get(id)));
        return encode(Proto.GAMESTART, Proto.list(order));
    }
}
