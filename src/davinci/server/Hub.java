package davinci.server;

import static davinci.common.Proto.encode;

import java.security.SecureRandom;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Consumer;
import java.util.function.Predicate;

import davinci.common.Msg;
import davinci.common.Proto;

/** 받은 메시지를 명령어별로 처리하고, 한 명에게(WriteOne) 또는 모두에게(WriteAll) 보낸다. */
final class Hub {
    private static final int NAME_MAX = 10;
    private static final int CHAT_MAX = 200;

    /** 명령어 하나를 처리하는 방법. 닉네임을 등록한 사람(u)의 메시지만 넘어온다. */
    interface Handler {
        void handle(User u, Msg m);
    }

    private final GameServer server;
    private final Map<Integer, User> users = new LinkedHashMap<>(); // 들어온 순서를 지킨다
    private final Map<String, Handler> handlers = new HashMap<>();
    private final List<Consumer<User>> leaveListeners = new ArrayList<>();
    private final List<Consumer<User>> enterListeners = new ArrayList<>();
    private final List<Consumer<User>> awayListeners = new ArrayList<>();
    private final List<Consumer<User>> backListeners = new ArrayList<>();
    private final SecureRandom keys = new SecureRandom();
    private Predicate<User> keepSeat = u -> false;
    private long awayMs = 60_000; // 게임 중에 끊긴 사람의 자리를 지켜 주는 시간
    private int nextId = 1;
    private int floodCount = 5; // floodMs 안에 이만큼 보냈으면
    private long floodMs = 3000; // 다음 채팅은 거절한다

    Hub(GameServer server) {
        this.server = server;
        // 채팅 담당 명령어
        on(Proto.CHAT, (u, m) -> chat(u, m.s(0)));
        on(Proto.WHISPER, (u, m) -> whisper(u, m.s(0), m.s(1)));
        on(Proto.HELLO, (u, m) -> u.send(error("ALREADY", "이미 접속해 있어요.")));
        on(Proto.AVATAR, (u, m) -> avatar(u, m.i(0, -1)));
        // 방·게임 담당 명령어는 GameHandlers에서 등록한다 (대기실과 방은 그 안의 RoomHandlers)
        new GameHandlers(this, server).register();
    }

    /** 명령어 처리 방법을 등록한다. 같은 명령어를 두 번 등록하면 실수이므로 바로 알린다. */
    void on(String cmd, Handler h) {
        if (handlers.putIfAbsent(cmd, h) != null) throw new IllegalStateException("이미 등록된 명령어: " + cmd);
    }

    void setFlood(int count, long ms) {
        floodCount = count;
        floodMs = ms;
    }

    void setAway(long ms) {
        awayMs = ms;
    }

    /** 자리를 지켜 주는 시간(초, 올림) */
    long awaySeconds() {
        return (awayMs + 999) / 1000;
    }

    /** 연결이 끊겼을 때 바로 내보내지 않고 자리를 지켜 줄 사람인지 정하는 조건 (게임 중인 참가자). */
    void keepSeatWhen(Predicate<User> p) {
        keepSeat = p;
    }

    /** 게임 중에 연결이 끊겨 자리를 지키기 시작했을 때 알려 달라고 등록한다. */
    void onAway(Consumer<User> l) {
        awayListeners.add(l);
    }

    /** 끊겼던 사람이 다시 연결됐을 때 알려 달라고 등록한다. */
    void onBack(Consumer<User> l) {
        backListeners.add(l);
    }

    /** 누군가 나갔을 때 알려 달라고 등록한다. */
    void onLeave(Consumer<User> l) {
        leaveListeners.add(l);
    }

    /** 누군가 닉네임을 등록했을 때 알려 달라고 등록한다. */
    void onEnter(Consumer<User> l) {
        enterListeners.add(l);
    }

    void onConnect(Connection c) {
        server.log("연결: " + c.remote);
    }

    void onMessage(Connection c, String line) {
        Msg m = Msg.parse(line);
        if (m.cmd.equals(Proto.PING)) { // 연결 확인은 로그에 남기지 않는다
            c.send(Proto.PONG);
            return;
        }
        String shown = m.cmd.equals(Proto.HELLO) ? Proto.encode(Proto.HELLO, m.s(0), m.s(1)) : line; // 재접속키는 로그에 남기지 않는다
        server.log("[받음] " + (c.user == null ? c.remote : c.user.name) + " : " + Proto.pretty(shown));
        if (c.user == null) {
            // 닉네임을 등록하기 전에는 HELLO만 받는다
            if (m.cmd.equals(Proto.HELLO)) hello(c, m.s(0), m.i(1, 0), m.s(2).trim());
            else c.send(error("NOT_HELLO", "먼저 닉네임을 등록해 주세요."));
            return;
        }
        Handler h = handlers.get(m.cmd);
        if (h == null) c.send(error("UNKNOWN", "알 수 없는 요청이에요: " + m.cmd));
        else h.handle(c.user, m);
    }

    private void hello(Connection c, String raw, int avatar, String key) {
        String name = Proto.clean(raw, 20);
        String why = checkName(name);
        if (why != null) {
            c.send(error("BAD_NAME", why));
            return;
        }
        User old = findByName(name);
        if (old != null && !key.isEmpty() && key.equals(old.key)) {
            resume(c, old); // 같은 사람이 다시 접속: 예전 자리로 돌려보낸다
            return;
        }
        if (old != null) {
            c.send(error("NAME_TAKEN", "이미 접속 중인 닉네임이에요. 다른 닉네임을 써 주세요."));
            return;
        }
        User u = new User(nextId++, name, newKey(), c);
        u.avatar = validAvatar(avatar) ? avatar : 0; // 없는 번호면 0번 캐릭터
        c.user = u;
        users.put(u.id, u);
        u.send(encode(Proto.WELCOME, u.id, u.name, u.avatar, u.key)); // WriteOne
        for (Consumer<User> l : enterListeners) l.accept(u); // 방 목록(LOBBY)
        sendTo(audience(u), encode(Proto.SYS, name + "님이 들어왔어요.")); // 로비에 있는 사람들
        broadcastUsers();
        server.log("입장: " + name + " (ID " + u.id + ", 현재 " + users.size() + "명)");
    }

    /** 재접속키: 추측하기 어려운 16자리 16진수 */
    private String newKey() {
        return String.format("%016x", keys.nextLong());
    }

    /**
     * 다시 접속한 사람을 예전 User에 붙인다. 서버가 아직 끊긴 줄 모르는 예전 연결이 있으면 닫는다.
     * 방에 있었으면 RoomHandlers가 방 정보와 게임 상태를 다시 보낸다.
     */
    private void resume(Connection c, User u) {
        Connection prev = u.conn;
        if (prev != null) {
            prev.user = null;
            prev.close();
        }
        if (u.awayTimer != null) u.awayTimer.cancel(false);
        u.awayTimer = null;
        u.away = false;
        u.conn = c;
        c.user = u;
        u.send(encode(Proto.WELCOME, u.id, u.name, u.avatar, u.key));
        for (Consumer<User> l : backListeners) l.accept(u);
        broadcastUsers();
        server.log("다시 연결: " + u.name + " (" + c.remote + ")");
    }

    private void chat(User u, String raw) {
        String text = Proto.clean(raw, CHAT_MAX); // 채팅 속 탭·줄바꿈이 구분자로 쓰이지 않게 공백으로 바꾼다
        if (text.isEmpty() || flooded(u)) return;
        sendTo(audience(u), encode(Proto.CHAT, u.id, u.name, text)); // 로비면 로비에, 방이면 그 방에만
    }

    /** 귓속말: 받는 사람과 보낸 사람 둘에게만 보낸다. 나머지는 보낸 사실도 모른다. */
    private void whisper(User from, String rawTarget, String raw) {
        String text = Proto.clean(raw, CHAT_MAX);
        if (text.isEmpty()) {
            from.send(error("EMPTY", "귓속말 내용을 입력해 주세요."));
            return;
        }
        User to = findByName(Proto.clean(rawTarget, 20));
        if (to == null) {
            from.send(error("NO_USER", "'" + Proto.clean(rawTarget, 20) + "'님은 지금 접속해 있지 않아요."));
            return;
        }
        if (to == from) {
            from.send(error("SELF", "자기 자신에게는 귓속말을 보낼 수 없어요."));
            return;
        }
        if (flooded(from)) return;
        String line = encode(Proto.WHISPER, from.id, from.name, to.name, text);
        to.send(line);
        from.send(line);
    }

    /** 캐릭터 바꾸기: 번호를 확인하고 모두에게 접속자 목록(USERS)을 다시 보낸다. 방·게임판의 얼굴도 이 목록으로 그린다. */
    private void avatar(User u, int avatar) {
        if (!validAvatar(avatar)) {
            u.send(error("BAD_FORMAT", "없는 캐릭터예요."));
            return;
        }
        if (u.avatar == avatar) return;
        u.avatar = avatar;
        broadcastUsers();
    }

    private static boolean validAvatar(int a) {
        return a >= 0 && a < Proto.AVATARS;
    }

    /** 최근 floodMs 안에 floodCount개를 이미 보냈으면 거절하고 true. 아니면 이번 것을 기록하고 false. */
    private boolean flooded(User u) {
        long now = System.currentTimeMillis();
        while (!u.recent.isEmpty() && now - u.recent.peekFirst() >= floodMs) u.recent.pollFirst(); // 오래된 기록 버리기
        if (u.recent.size() >= floodCount) {
            server.log("도배 거절: " + u.name + " (" + floodMs / 1000 + "초 안에 " + floodCount + "개 넘음)");
            u.send(error("FLOOD", "너무 빨리 보내고 있어요. 잠깐 쉬었다가 보내 주세요."));
            return true;
        }
        u.recent.addLast(now);
        return false;
    }

    void onDisconnect(Connection c) {
        User u = c.user;
        if (u == null) {
            server.log("연결 종료: " + c.remote);
            return;
        }
        c.user = null;
        if (keepSeat.test(u)) {
            goAway(u);
            return;
        }
        drop(u);
    }

    /** 게임 중에 끊긴 사람: awayMs 동안 자리를 지키고, 그때까지 돌아오지 않으면 내보낸다(게임은 기권). */
    private void goAway(User u) {
        u.conn = null;
        u.away = true;
        u.awayTimer = server.schedule(() -> dropAway(u), awayMs);
        server.log("연결 끊김: " + u.name + " (" + awaySeconds() + "초 동안 자리를 지켜요)");
        for (Consumer<User> l : awayListeners) l.accept(u);
    }

    /** 자리를 지키던 사람을 내보낸다. 시간이 다 됐거나, 그사이 게임이 끝났을 때 부른다. */
    void dropAway(User u) {
        if (!u.away) return; // 그사이 돌아왔음
        if (u.awayTimer != null) u.awayTimer.cancel(false);
        u.awayTimer = null;
        u.away = false;
        drop(u);
    }

    private void drop(User u) {
        for (Consumer<User> l : leaveListeners) l.accept(u); // 방에 있었으면 방에서 뺀다
        users.remove(u.id);
        sendTo(audience(u), encode(Proto.SYS, u.name + "님이 나갔어요."));
        broadcastUsers();
        server.log("퇴장: " + u.name + " (현재 " + users.size() + "명)");
    }

    User findByName(String name) {
        for (User u : users.values()) if (u.name.equalsIgnoreCase(name)) return u;
        return null;
    }

    /** 지금 접속한 사람들 */
    Collection<User> users() {
        return Collections.unmodifiableCollection(users.values());
    }

    /** 접속자 목록을 모두에게 보낸다. 있는곳: 0이면 로비, 아니면 방 번호. 방을 드나들 때와 캐릭터를 바꿀 때도 부른다. */
    void broadcastUsers() {
        List<String> recs = new ArrayList<>();
        for (User u : users.values()) recs.add(Proto.record(u.id, u.name, u.room == null ? 0 : u.room.id, u.avatar));
        broadcast(encode(Proto.USERS, Proto.list(recs)));
    }

    /** u와 같은 곳에 있는 사람들: 방에 있으면 그 방 사람들, 아니면 로비에 있는 사람들. */
    List<User> audience(User u) {
        if (u.room != null) return u.room.everyone();
        List<User> lobby = new ArrayList<>();
        for (User o : users.values()) if (o.room == null) lobby.add(o);
        return lobby;
    }

    void sendTo(Collection<User> to, String line) {
        for (User o : to) o.send(line);
    }

    /** 닉네임을 등록한 모든 사람에게 보낸다. */
    void broadcast(String line) {
        for (User u : users.values()) u.send(line);
    }

    static String error(String code, String text) {
        return encode(Proto.ERROR, code, text);
    }

    /** 닉네임 규칙: 2~10글자, 한글·영문·숫자·_ 만. 문제가 없으면 null */
    static String checkName(String n) {
        if (n.isEmpty()) return "닉네임을 입력해 주세요.";
        if (n.length() < 2 || n.length() > NAME_MAX) return "닉네임은 2~10글자로 정해 주세요.";
        if (!n.matches("[가-힣a-zA-Z0-9_]+")) return "닉네임에는 한글, 영문, 숫자, _만 쓸 수 있어요.";
        return null;
    }
}
