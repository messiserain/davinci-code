package davinci.server;

import static davinci.common.Proto.encode;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;

import davinci.common.Msg;
import davinci.common.Phase;
import davinci.common.Proto;
import davinci.common.Tile;

/**
 * 게임 담당 명령어: 대기실과 방(CREATE·ENTER·READY·START·LEAVE), 게임 진행(DRAW·GUESS·STOP·REVEAL),
 * 이모티콘(EMOJI), 턴 제한시간, 나간 사람 기권 처리.
 *
 * 채팅 담당 코드(Hub)는 고치지 않고 hub.on으로 명령어를 등록한다. 규칙 판정은 GameState가 하고,
 * 여기서는 판정 결과를 메시지로 바꿔 방 사람들에게 보내기만 한다.
 * 모든 메서드는 게임 로직 스레드 하나에서만 실행된다.
 */
final class GameHandlers {
    private static final int TITLE_MAX = 20;
    private static final int PW_MAX = 10;

    /** 규칙 판정 하나 (예외가 나면 상태는 그대로). */
    private interface Move {
        List<GameEvent> apply(GameState g) throws GameException;
    }

    private final Hub hub;
    private final GameServer server;
    private final Map<Integer, Room> rooms = new LinkedHashMap<>();
    private final Map<Integer, String> names = new HashMap<>(); // 게임에 나온 사람 이름 (나간 뒤에도 결과에 쓴다)
    private final Map<Integer, Long> lastEmoji = new HashMap<>();
    private final Random random = new Random();
    private int nextRoomId = 1;

    GameHandlers(Hub hub, GameServer server) {
        this.hub = hub;
        this.server = server;
    }

    void register() {
        hub.on(Proto.CREATE, (u, m) -> create(u, m));
        hub.on(Proto.ENTER, (u, m) -> enter(u, m.i(0, -1), m.s(1)));
        hub.on(Proto.READY, (u, m) -> ready(u, m.i(0, 0) == 1));
        hub.on(Proto.START, (u, m) -> start(u));
        hub.on(Proto.LEAVE, (u, m) -> leave(u, "방에서 나왔어요."));
        hub.on(Proto.DRAW, (u, m) -> play(u, g -> g.draw(u.id, Tile.Color.fromCode(m.s(0)))));
        hub.on(Proto.GUESS, (u, m) -> guess(u, m));
        hub.on(Proto.STOP, (u, m) -> play(u, g -> g.stop(u.id)));
        hub.on(Proto.REVEAL, (u, m) -> play(u, g -> g.reveal(u.id, m.i(0, -1))));
        hub.on(Proto.EMOJI, (u, m) -> emoji(u, m.i(0, -1)));
        hub.onEnter(u -> u.send(lobbyLine()));             // 닉네임을 등록하면 방 목록부터 보여 준다
        hub.onLeave(u -> {                                 // 접속이 끊긴 사람: 방에서 빼고 게임 중이면 기권
            if (u.room != null) leave(u, null);
        });
    }

    // ================================================================ 대기실과 방

    private void create(User u, Msg m) {
        if (u.room != null) {
            u.send(Hub.error("IN_ROOM", "이미 방에 들어가 있어요."));
            return;
        }
        int max = m.i(0, -1);
        int time = m.i(1, -1);
        if (max < 2 || max > 4 || time < 0 || time > 120) {
            u.send(Hub.error("BAD_FORMAT", "인원은 2~4명, 제한시간은 0~120초로 정해 주세요."));
            return;
        }
        String title = Proto.clean(m.s(3), TITLE_MAX);
        if (title.isEmpty()) title = u.name + "님의 방";
        Room r = new Room(nextRoomId++, title, max, time, Proto.clean(m.s(2), PW_MAX));
        rooms.put(r.id, r);
        server.log("방 생성: #" + r.id + " " + r.title + " (" + max + "인, " + (time == 0 ? "무제한" : time + "초") + ")");
        join(u, r);
    }

    private void enter(User u, int roomId, String pw) {
        Room r = rooms.get(roomId);
        if (u.room != null) {
            u.send(Hub.error("IN_ROOM", "이미 방에 들어가 있어요."));
        } else if (r == null) {
            u.send(Hub.error("NO_ROOM", "없어진 방이에요."));
        } else if (r.playing()) {
            u.send(Hub.error("ROOM_PLAYING", "게임 중인 방에는 들어갈 수 없어요."));
        } else if (r.members.size() >= r.max) {
            u.send(Hub.error("ROOM_FULL", "방이 꽉 찼어요."));
        } else if (r.locked() && !r.password.equals(Proto.clean(pw, PW_MAX))) {
            u.send(Hub.error("WRONG_PW", "비밀번호가 맞지 않아요."));
        } else {
            join(u, r);
        }
    }

    private void join(User u, Room r) {
        r.members.add(u);
        u.room = r;
        sendRoomInfo(r);
        hub.sendTo(r.members, encode(Proto.SYS, u.name + "님이 방에 들어왔어요."));
        sendLobby();
        hub.broadcastUsers();
    }

    private void ready(User u, boolean on) {
        Room r = u.room;
        if (r == null || r.playing()) {
            u.send(Hub.error("BAD_MOVE", "지금은 준비를 바꿀 수 없어요."));
            return;
        }
        if (on) r.ready.add(u.id);
        else r.ready.remove(u.id);
        sendRoomInfo(r);
    }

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
        r.game = GameState.start(ids, random);
        int each = GameState.startingTiles(ids.size());
        server.log("게임 시작: 방 #" + r.id + " " + ids.size() + "명, " + each + "개씩");
        hub.sendTo(r.members, encode(Proto.GAMESTART, Proto.list(order)));
        hub.sendTo(r.members, encode(Proto.SYS, "게임을 시작해요! " + ids.size() + "명이라 " + each + "개씩 받았어요."));
        armTimer(r);
        sendState(r);
        hub.sendTo(r.members, encode(Proto.TURN, r.game.currentPlayerId()));
        sendLobby();
    }

    /** 방에서 나간다. text가 null이면 접속이 끊긴 경우라 본인에게는 보내지 않는다. */
    private void leave(User u, String text) {
        Room r = u.room;
        if (r == null) {
            if (text != null) u.send(Hub.error("NO_ROOM", "방에 들어가 있지 않아요."));
            return;
        }
        List<GameEvent> events = null;
        if (r.playing() && r.game.isAlive(u.id)) {
            events = r.game.forfeit(u.id);
            String why = text == null ? "접속이 끊겼어요." : "방에서 나갔어요.";
            hub.sendTo(r.members, encode(Proto.FORFEIT, u.id, why));
            server.log("기권: " + u.name + " (방 #" + r.id + ", " + why + ")");
        }
        r.members.remove(u);
        r.ready.remove(u.id);
        u.room = null;
        if (text != null) {
            u.send(encode(Proto.LEFT, text));
            u.send(lobbyLine());
        }
        if (r.members.isEmpty()) {
            r.cancelTimer();
            rooms.remove(r.id);
            server.log("방 없어짐: #" + r.id);
        } else {
            if (events != null) afterMove(r, events);
            sendRoomInfo(r);
            hub.sendTo(r.members, encode(Proto.SYS, u.name + "님이 방에서 나갔어요."));
        }
        sendLobby();
        hub.broadcastUsers();
    }

    // ================================================================ 게임 진행

    private void guess(User u, Msg m) {
        int target = m.i(0, -1), index = m.i(1, -1), number = m.i(2, -1);
        if (m.size() < 3 || target < 0 || index < 0 || number < 0) {
            u.send(Hub.error("BAD_FORMAT", "추리 형식이 맞지 않아요."));
            return;
        }
        play(u, g -> g.guess(u.id, target, index, number));
    }

    /** 게임 요청을 판정하고, 결과를 방 사람들에게 보낸다. 규칙에 어긋나면 보낸 사람에게만 ERROR. */
    private void play(User u, Move move) {
        Room r = u.room;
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
    private void afterMove(Room r, List<GameEvent> events) {
        GameEvent.GameOver over = null;
        for (GameEvent e : events) {
            if (e instanceof GameEvent.GameOver) over = (GameEvent.GameOver) e;
            else hub.sendTo(r.members, eventLine(e));
        }
        if (over == null) armTimer(r);
        else r.cancelTimer();
        sendState(r);
        if (over != null) finish(r, over);
    }

    private String eventLine(GameEvent e) {
        if (e instanceof GameEvent.Guessed) {
            GameEvent.Guessed g = (GameEvent.Guessed) e;
            return encode(Proto.GUESSED, g.guesserId(), g.targetId(), g.index(), g.number(), g.correct() ? "OK" : "NO");
        }
        if (e instanceof GameEvent.Placed) {
            GameEvent.Placed p = (GameEvent.Placed) e;
            return encode(Proto.PLACED, p.playerId(), p.index(), p.revealed() ? 1 : 0);
        }
        if (e instanceof GameEvent.Eliminated) return encode(Proto.ELIM, ((GameEvent.Eliminated) e).playerId());
        return encode(Proto.TURN, ((GameEvent.Turn) e).playerId());
    }

    /** 방 안 한 사람씩 따로 STATE를 만든다. 남의 숨은 타일은 GameState.stateFor가 색만 넣어 준다. */
    private void sendState(Room r) {
        for (User u : r.members) {
            GameState.StateView v = r.game.stateFor(u.id);
            List<String> seats = new ArrayList<>();
            for (GameState.SeatView s : v.seats()) seats.add(Proto.record(s.playerId(), s.alive() ? 1 : 0, s.tiles()));
            u.send(encode(Proto.STATE, v.phase(), v.turnId(), v.blackLeft(), v.whiteLeft(), r.secondsLeft(),
                    v.drawn(), Proto.list(seats)));
        }
    }

    private void finish(Room r, GameEvent.GameOver over) {
        List<String> ranks = new ArrayList<>();
        for (GameEvent.Rank k : over.ranks()) ranks.add(Proto.record(k.rank(), k.playerId(), names.get(k.playerId())));
        hub.sendTo(r.members, encode(Proto.GAMEOVER, Proto.list(ranks)));
        server.log("게임 끝: 방 #" + r.id + " 1등 " + names.get(over.ranks().get(0).playerId()));
        r.game = null;     // 방은 다시 대기 상태로
        r.ready.clear();
        sendRoomInfo(r);
        sendLobby();
    }

    // ================================================================ 제한시간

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
            hub.sendTo(r.members, encode(Proto.TIMEOUT, pid, phase));
            server.log("시간 초과: " + names.get(pid) + " (" + phase + ")");
            afterMove(r, events);
        } catch (GameException e) {
            server.log("시간 초과 처리 실패: " + e.getMessage());
        }
    }

    // ================================================================ 이모티콘

    private void emoji(User u, int code) {
        if (code < 0 || code > 5) {
            u.send(Hub.error("BAD_FORMAT", "없는 이모티콘이에요."));
            return;
        }
        long now = System.currentTimeMillis();
        Long last = lastEmoji.get(u.id);
        if (last != null && now - last < 800) return; // 너무 자주 누르면 조용히 무시
        lastEmoji.put(u.id, now);
        hub.sendTo(hub.audience(u), encode(Proto.EMOJI, u.id, code));
    }

    // ================================================================ 보내기

    private String lobbyLine() {
        List<String> list = new ArrayList<>();
        for (Room r : rooms.values()) {
            list.add(Proto.record(r.id, r.members.size(), r.max, r.playing() ? "PLAY" : "WAIT", r.locked() ? 1 : 0, r.title));
        }
        return encode(Proto.LOBBY, Proto.list(list));
    }

    /** 로비에 있는 사람들에게 방 목록을 보낸다. */
    private void sendLobby() {
        String line = lobbyLine();
        for (User u : hub.users()) if (u.room == null) u.send(line);
    }

    private void sendRoomInfo(Room r) {
        List<String> list = new ArrayList<>();
        for (User u : r.members) list.add(Proto.record(u.id, u.name, r.ready.contains(u.id) ? 1 : 0));
        User host = r.host();
        hub.sendTo(r.members, encode(Proto.ROOM, r.id, host == null ? 0 : host.id, r.max, r.timeLimit,
                Proto.list(list), r.title));
    }
}
