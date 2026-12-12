package davinci.server;

import static davinci.common.Proto.encode;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import davinci.common.Msg;
import davinci.common.Proto;

/**
 * 대기실과 방 담당 명령어: CREATE·ENTER·WATCH·JOIN·READY·LEAVE, 랭킹(RANK).
 * 방 목록(LOBBY)과 방 정보(ROOM)를 보낸다. 기권과 게임 화면 보내기는 GameHandlers가 맡는다.
 */
final class RoomHandlers {
    private static final int TITLE_MAX = 20;
    private static final int PW_MAX = 10;

    private final Hub hub;
    private final GameServer server;
    private final GameHandlers game;
    private final Map<Integer, Room> rooms = new LinkedHashMap<>();
    private int nextRoomId = 1;

    RoomHandlers(Hub hub, GameServer server, GameHandlers game) {
        this.hub = hub;
        this.server = server;
        this.game = game;
    }

    void register() {
        hub.on(Proto.CREATE, (u, m) -> create(u, m));
        hub.on(Proto.ENTER, (u, m) -> enter(u, m.i(0, -1), m.s(1)));
        hub.on(Proto.WATCH, (u, m) -> watch(u, m.i(0, -1), m.s(1)));
        hub.on(Proto.JOIN, (u, m) -> sit(u));
        hub.on(Proto.READY, (u, m) -> ready(u, m.i(0, 0) == 1));
        hub.on(Proto.LEAVE, (u, m) -> leave(u, "방에서 나왔어요."));
        hub.on(Proto.RANK, (u, m) -> u.send(rankingLine()));
        hub.onEnter(u -> u.send(lobbyLine())); // 닉네임을 등록하면 방 목록부터 보여 준다
        hub.onLeave(u -> { // 접속이 끊긴 사람: 방에서 빼고 게임 중이면 기권
            if (u.room != null) leave(u, null);
        });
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
        if (r.playing()) game.showGame(r, u);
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
            if (r.playing()) game.showGame(r, u);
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
        List<GameEvent> events = game.forfeit(r, u, text == null);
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
            if (events != null) game.afterMove(r, events);
            sendRoomInfo(r);
            hub.sendTo(r.everyone(), encode(Proto.SYS, u.name + "님이 방에서 나갔어요."));
        }
        sendLobby();
        hub.broadcastUsers();
    }

    // 보내기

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
    void sendLobby() {
        String line = lobbyLine();
        for (User u : hub.users()) if (u.room == null) u.send(line);
    }

    void sendRoomInfo(Room r) {
        List<String> list = new ArrayList<>();
        for (User u : r.members) list.add(Proto.record(u.id, u.name, r.ready.contains(u.id) ? 1 : 0, u.away ? 1 : 0));
        List<String> watching = new ArrayList<>();
        for (User u : r.watchers) watching.add(Proto.record(u.id, u.name));
        User host = r.host();
        hub.sendTo(r.everyone(), encode(Proto.ROOM, r.id, host == null ? 0 : host.id, r.max, r.timeLimit,
                Proto.list(list), r.title, r.jokers ? 1 : 0, Proto.list(watching)));
    }
}
