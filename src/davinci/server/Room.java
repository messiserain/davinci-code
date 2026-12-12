package davinci.server;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ScheduledFuture;

/** 방 하나. 대기 중에는 game이 null이고, 시작하면 GameState가 만들어진다. */
final class Room {
    final int id;
    final String title;
    final int max; // 최대 인원 2~4
    final int timeLimit; // 단계당 제한시간(초), 0이면 무제한
    final String password; // 없으면 ""
    final boolean jokers; // 조커 2개를 더해서 할지

    /** 들어온 순서. 첫 사람이 방장이고, 게임을 시작하면 이 순서가 차례 순서가 된다. */
    final List<User> members = new ArrayList<>();
    final Set<Integer> ready = new HashSet<>();
    /** 관전하는 사람. 게임에는 끼지 않고 공개된 것만 본다. */
    final List<User> watchers = new ArrayList<>();

    GameState game; // 대기 중이면 null
    ScheduledFuture<?> timer; // 지금 단계의 제한시간 타이머
    long deadline; // 타이머가 끝나는 시각(ms), 무제한이면 0
    int seq; // 단계가 바뀔 때마다 늘려서, 늦게 도착한 타이머를 무시한다

    Room(int id, String title, int max, int timeLimit, String password, boolean jokers) {
        this.id = id;
        this.title = title;
        this.max = max;
        this.timeLimit = timeLimit;
        this.password = password;
        this.jokers = jokers;
    }

    /** 방 안의 모든 사람: 참가자 + 관전자. 방 안 알림은 모두 여기로 보낸다. */
    List<User> everyone() {
        List<User> all = new ArrayList<>(members);
        all.addAll(watchers);
        return all;
    }

    User host() {
        return members.isEmpty() ? null : members.get(0);
    }

    boolean playing() {
        return game != null;
    }

    boolean locked() {
        return !password.isEmpty();
    }

    User member(int userId) {
        for (User u : members) if (u.id == userId) return u;
        return null;
    }

    /** 남은 초. 무제한이면 0. */
    int secondsLeft() {
        if (deadline == 0) return 0;
        long ms = deadline - System.currentTimeMillis();
        return (int) Math.max(1, (ms + 999) / 1000);
    }

    void cancelTimer() {
        if (timer != null) timer.cancel(false);
        timer = null;
        deadline = 0;
    }
}
