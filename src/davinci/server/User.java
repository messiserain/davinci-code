package davinci.server;

import java.util.ArrayDeque;
import java.util.concurrent.ScheduledFuture;

/** 닉네임을 등록한 접속자 한 명 */
final class User {
    final int id;
    final String name;
    /** 다시 접속할 때 본인인지 확인하는 값. WELCOME으로 본인에게만 보낸다 */
    final String key;
    /** 지금 연결. 게임 중에 끊겨 자리를 지키는 동안에는 null. 게임 로직 스레드에서만 쓴다 */
    Connection conn;
    /** 게임 중에 연결이 끊겨 돌아오기를 기다리는 중인지 */
    boolean away;
    /** away일 때, 시간이 지나면 내보내는 타이머 */
    ScheduledFuture<?> awayTimer;
    /** 최근에 보낸 채팅·귓속말 시각. 게임 로직 스레드에서만 쓴다 */
    final ArrayDeque<Long> recent = new ArrayDeque<>();
    /** 들어가 있는 방. 로비에 있으면 null. 게임 로직 스레드에서만 쓴다 */
    Room room;
    /** 고른 캐릭터 번호. 게임 로직 스레드에서만 쓴다 */
    int avatar;

    User(int id, String name, String key, Connection conn) {
        this.id = id;
        this.name = name;
        this.key = key;
        this.conn = conn;
    }

    void send(String line) {
        if (conn != null) conn.send(line);
    }
}
