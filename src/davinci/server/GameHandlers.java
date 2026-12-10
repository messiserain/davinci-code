package davinci.server;

import static davinci.common.Proto.encode;

import java.io.IOException;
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

/** 게임 담당 명령어: 대기실과 방(CREATE·ENTER·WATCH·JOIN·READY·START·LEAVE), 게임 진행(DRAW·JOKER·GUESS·STOP·REVEAL), 전적(RANK). */
final class GameHandlers {
    private static final int TITLE_MAX = 20;
    private static final int PW_MAX = 10;

    /** 규칙 판정 하나. */
    private interface Move {
        List<GameEvent> apply(GameState g) throws GameException;
    }

    private final Hub hub;
    private final GameServer server;
    private final Map<Integer, Room> rooms = new LinkedHashMap<>();
    private final Map<Integer, String> names = new HashMap<>(); // 게임에 나온 사람 이름
    private final Random random = new Random();
    private int nextRoomId = 1;

    GameHandlers(Hub hub, GameServer server) {
        this.hub = hub;
        this.server = server;
    }

    void register() {
        hub.on(Proto.CREATE, (u, m) -> create(u, m));
        hub.on(Proto.ENTER, (u, m) -> enter(u, m.i(0, -1), m.s(1)));
        hub.on(Proto.WATCH, (u, m) -> watch(u, m.i(0, -1), m.s(1)));
        hub.on(Proto.JOIN, (u, m) -> sit(u));
        hub.on(Proto.READY, (u, m) -> ready(u, m.i(0, 0) == 1));
        hub.on(Proto.START, (u, m) -> start(u));
        hub.on(Proto.LEAVE, (u, m) -> leave(u, "방에서 나왔어요."));
        hub.on(Proto.DRAW, (u, m) -> play(u, g -> g.draw(u.id, Tile.Color.fromCode(m.s(0)))));
        hub.on(Proto.JOKER, (u, m) -> play(u, g -> g.placeJoker(u.id, m.i(0, -1))));
        hub.on(Proto.GUESS, (u, m) -> guess(u, m));
        hub.on(Proto.STOP, (u, m) -> play(u, g -> g.stop(u.id)));
        hub.on(Proto.REVEAL, (u, m) -> play(u, g -> g.reveal(u.id, m.i(0, -1))));
        hub.on(Proto.RANK, (u, m) -> u.send(rankingLine()));
        hub.onEnter(u -> u.send(lobbyLine())); // 닉네임을 등록하면 방 목록부터 보여 준다
        hub.onLeave(u -> { // 접속이 끊긴 사람: 방에서 빼고 게임 중이면 기권
            if (u.room != null) leave(u, null);
        });
        // 게임 중인 참가자는 끊겨도 바로 기권시키지 않고 잠깐 자리를 지킨다
        hub.keepSeatWhen(u -> u.room != null && u.room.playing() && u.room.members.contains(u)
                && u.room.game.isAlive(u.id));
        hub.onAway(this::away);
        hub.onBack(this::back);
    }

    // 연결이 끊겼다가 돌아오기

    private void away(User u) {
        Room r = u.room;
        sendRoomInfo(r);
        hub.sendTo(r.everyone(), encode(Proto.SYS, u.name + "님의 연결이 끊겼어요. " + hub.awaySeconds()
                + "초 안에 돌아오지 않으면 기권으로 처리해요."));
    }

    /** 다시 연결된 사람에게 지금 있는 곳을 다시 보낸다. 게임 중이면 순서와 지금 상태까지. */
    private void back(User u) {
        Room r = u.room;
        if (r == null) {
            u.send(lobbyLine());
            return;
        }
        sendRoomInfo(r);
        if (r.playing()) {
            u.send(gameStartLine(r));
            sendStateTo(r, u);
        }
        String line = encode(Proto.SYS, u.name + "님이 다시 연결됐어요.");
        for (User o : r.everyone()) if (o != u) o.send(line);
    }

    // 대기실과 방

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
        boolean jokers = m.i(4, 0) == 1;
        Room r = new Room(nextRoomId++, title, max, time, Proto.clean(m.s(2), PW_MAX), jokers);
        rooms.put(r.id, r);
        server.log("방 생성: #" + r.id + " " + r.title + " (" + max + "인, " + (time == 0 ? "무제한" : time + "초")
                + (jokers ? ", 조커" : "") + ")");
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

    /** 관전: 게임 중이어도 들어갈 수 있고, 게임 중이면 순서와 지금 상태(공개된 숫자만)를 바로 보낸다. */
    private void watch(User u, int roomId, String pw) {
        Room r = rooms.get(roomId);
        if (u.room != null) {
            u.send(Hub.error("IN_ROOM", "이미 방에 들어가 있어요."));
        } else if (r == null) {
            u.send(Hub.error("NO_ROOM", "없어진 방이에요."));
        } else if (r.locked() && !r.password.equals(Proto.clean(pw, PW_MAX))) {
            u.send(Hub.error("WRONG_PW", "비밀번호가 맞지 않아요."));
        } else {
            r.watchers.add(u);
            u.room = r;
            sendRoomInfo(r);
            hub.sendTo(r.everyone(), encode(Proto.SYS, u.name + "님이 관전하러 왔어요."));
            if (r.playing()) {
                u.send(gameStartLine(r));
                sendStateTo(r, u);
            }
            server.log("관전: " + u.name + " → 방 #" + r.id);
            hub.broadcastUsers();
        }
    }

    /** 관전하던 방에 참가자로 들어간다. 게임이 끝나 대기 중이고 자리가 남아 있어야 한다. */
    private void sit(User u) {
        Room r = u.room;
        if (r == null || !r.watchers.contains(u)) {
            u.send(Hub.error("BAD_MOVE", "관전 중일 때만 참가할 수 있어요."));
        } else if (r.playing()) {
            u.send(Hub.error("ROOM_PLAYING", "게임이 끝나면 참가할 수 있어요."));
        } else if (r.members.size() >= r.max) {
            u.send(Hub.error("ROOM_FULL", "방이 꽉 찼어요."));
        } else {
            r.watchers.remove(u);
            r.members.add(u);
            sendRoomInfo(r);
            hub.sendTo(r.everyone(), encode(Proto.SYS, u.name + "님이 관전을 마치고 참가했어요."));
            server.log("참가: " + u.name + " (관전 → 방 #" + r.id + ")");
            sendLobby();
        }
    }

    private void join(User u, Room r) {
        r.members.add(u);
        u.room = r;
        sendRoomInfo(r);
        hub.sendTo(r.everyone(), encode(Proto.SYS, u.name + "님이 방에 들어왔어요."));
        sendLobby();
        hub.broadcastUsers();
    }

    private void ready(User u, boolean on) {
        Room r = u.room;
        if (r == null || r.playing() || r.watchers.contains(u)) {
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
        r.game = GameState.start(ids, random, r.jokers);
        int each = GameState.startingTiles(ids.size());
        server.log("게임 시작: 방 #" + r.id + " " + ids.size() + "명, " + each + "개씩" + (r.jokers ? ", 조커 포함" : ""));
        hub.sendTo(r.everyone(), encode(Proto.GAMESTART, Proto.list(order)));
        hub.sendTo(r.everyone(), encode(Proto.SYS, "게임을 시작해요! " + ids.size() + "명이라 " + each + "개씩 받았어요."
                + (r.jokers ? " 조커 2개가 더미에 섞여 있어요." : "")));
        armTimer(r);
        sendState(r);
        hub.sendTo(r.everyone(), encode(Proto.TURN, r.game.currentPlayerId()));
        sendLobby();
    }

    /** 방에서 나간다. text가 null이면 접속이 끊긴 경우라 본인에게는 보내지 않는다. */
    private void leave(User u, String text) {
        Room r = u.room;
        if (r == null) {
            if (text != null) u.send(Hub.error("NO_ROOM", "방에 들어가 있지 않아요."));
            return;
        }
        if (r.watchers.remove(u)) {
            u.room = null;
            if (text != null) {
                u.send(encode(Proto.LEFT, "관전을 그만뒀어요."));
                u.send(lobbyLine());
            }
            sendRoomInfo(r);
            hub.sendTo(r.everyone(), encode(Proto.SYS, u.name + "님이 관전을 그만뒀어요."));
            hub.broadcastUsers();
            return;
        }
        List<GameEvent> events = null;
        if (r.playing() && r.game.isAlive(u.id)) {
            events = r.game.forfeit(u.id);
            String why = text == null ? "접속이 끊겼어요." : "방에서 나갔어요.";
            hub.sendTo(r.everyone(), encode(Proto.FORFEIT, u.id, why));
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
            for (User w : r.watchers) {
                w.room = null;
                w.send(encode(Proto.LEFT, "방이 없어졌어요."));
                w.send(lobbyLine());
            }
            r.watchers.clear();
            server.log("방 없어짐: #" + r.id);
        } else {
            if (events != null) afterMove(r, events);
            sendRoomInfo(r);
            hub.sendTo(r.everyone(), encode(Proto.SYS, u.name + "님이 방에서 나갔어요."));
        }
        sendLobby();
        hub.broadcastUsers();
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
    private void afterMove(Room r, List<GameEvent> events) {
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
        sendRoomInfo(r);
        sendLobby();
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

    /** 게임 순서(ID,닉네임). 게임 중에 들어온 관전자와 다시 연결된 사람에게 보낸다. */
    private String gameStartLine(Room r) {
        List<String> order = new ArrayList<>();
        for (int id : r.game.playerIds()) order.add(Proto.record(id, names.get(id)));
        return encode(Proto.GAMESTART, Proto.list(order));
    }

    private String lobbyLine() {
        List<String> list = new ArrayList<>();
        for (Room r : rooms.values()) {
            list.add(Proto.record(r.id, r.members.size(), r.max, r.playing() ? "PLAY" : "WAIT", r.locked() ? 1 : 0, r.title,
                    r.jokers ? 1 : 0));
        }
        return encode(Proto.LOBBY, Proto.list(list));
    }

    /** 랭킹: 승이 많은 순으로 Records.TOP명까지 */
    private String rankingLine() {
        List<String> list = new ArrayList<>();
        for (Records.Row k : server.records.top(Records.TOP)) list.add(Proto.record(k.rank(), k.name(), k.wins(), k.losses()));
        return encode(Proto.RANKING, Proto.list(list));
    }

    /** 로비에 있는 사람들에게 방 목록을 보낸다. */
    private void sendLobby() {
        String line = lobbyLine();
        for (User u : hub.users()) if (u.room == null) u.send(line);
    }

    private void sendRoomInfo(Room r) {
        List<String> list = new ArrayList<>();
        for (User u : r.members) list.add(Proto.record(u.id, u.name, r.ready.contains(u.id) ? 1 : 0, u.away ? 1 : 0));
        List<String> watching = new ArrayList<>();
        for (User u : r.watchers) watching.add(Proto.record(u.id, u.name));
        User host = r.host();
        hub.sendTo(r.everyone(), encode(Proto.ROOM, r.id, host == null ? 0 : host.id, r.max, r.timeLimit,
                Proto.list(list), r.title, r.jokers ? 1 : 0, Proto.list(watching)));
    }
}
