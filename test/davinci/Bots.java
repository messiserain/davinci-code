package davinci;

import java.io.BufferedInputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.util.Random;

import davinci.common.Msg;
import davinci.common.Proto;

/** 혼자 시험할 때 쓰는 자동 플레이어. 대기 중인 방을 찾아 들어가 준비하고 자동으로 둔다. */
public final class Bots {
    private static int think = 700;

    /** 인자: 포트, 봇 수, 생각하는 시간(ms), 서버 주소 */
    public static void main(String[] args) throws Exception {
        int port = args.length > 0 ? Integer.parseInt(args[0]) : Proto.PORT;
        int count = args.length > 1 ? Integer.parseInt(args[1]) : 1;
        think = args.length > 2 ? Integer.parseInt(args[2]) : 700;
        String host = args.length > 3 ? args[3] : "127.0.0.1";
        for (int i = 1; i <= count; i++) {
            int n = i;
            Thread t = new Thread(() -> run(host, port, "봇" + n, n), "bot-" + n);
            t.start();
            Thread.sleep(300);
        }
    }

    private static void run(String host, int port, String name, int seed) {
        Random rnd = new Random(seed * 31L + System.nanoTime());
        try (Socket s = new Socket(host, port)) {
            DataOutputStream out = new DataOutputStream(s.getOutputStream());
            DataInputStream in = new DataInputStream(new BufferedInputStream(s.getInputStream()));
            send(out, Proto.HELLO, name, rnd.nextInt(Proto.AVATARS)); // 캐릭터는 아무거나
            Thread ping = new Thread(() -> { // 클라이언트처럼 10초마다 연결 확인
                try {
                    while (true) {
                        Thread.sleep(10_000);
                        send(out, Proto.PING);
                    }
                } catch (IOException | InterruptedException e) {
                    // 연결이 끝남
                }
            }, "ping-" + name);
            ping.setDaemon(true);
            ping.start();
            int myId = -1;
            boolean inRoom = false, entering = false, jokers = false;
            long readyAt = 0;
            while (true) {
                Msg m = Msg.parse(in.readUTF());
                switch (m.cmd) {
                    case Proto.WELCOME -> myId = m.i(0, -1);
                    case Proto.LOBBY -> {
                        if (inRoom || entering) break;
                        for (String[] r : m.list(0)) { // 방번호,현재인원,최대인원,상태,잠김,제목
                            if (r[3].equals("WAIT") && r[4].equals("0") && Integer.parseInt(r[1]) < Integer.parseInt(r[2])) {
                                send(out, Proto.ENTER, r[0], "");
                                entering = true; // ROOM이나 ERROR가 올 때까지 다시 들어가지 않는다
                                break;
                            }
                        }
                    }
                    case Proto.ROOM -> {
                        inRoom = true;
                        entering = false;
                        jokers = m.s(6).equals("1");
                        boolean ready = false;
                        for (String[] p : m.list(4)) if (p[0].equals(String.valueOf(myId))) ready = p[2].equals("1");
                        if (!ready && m.i(1, -1) != myId && System.currentTimeMillis() - readyAt > 2000) {
                            Thread.sleep(600);
                            send(out, Proto.READY, 1);
                            readyAt = System.currentTimeMillis();
                        }
                    }
                    case Proto.LEFT -> inRoom = false;
                    case Proto.ERROR -> entering = false;
                    case Proto.GAMEOVER -> readyAt = 0; // 다음 판에 다시 준비
                    case Proto.STATE -> {
                        if (m.i(1, -1) == myId && !m.s(0).equals("OVER")) {
                            Thread.sleep(think + rnd.nextInt(think / 2 + 1)); // 사람처럼 잠깐 생각
                            act(out, m, myId, rnd, jokers);
                        }
                    }
                    default -> { }
                }
            }
        } catch (IOException | InterruptedException e) {
            System.out.println(name + " 끝: " + e.getMessage());
        }
    }

    private static void act(DataOutputStream out, Msg st, int myId, Random rnd, boolean jokers) throws IOException {
        switch (st.s(0)) {
            case "DRAW" -> send(out, Proto.DRAW, st.i(2, 0) > 0 && (st.i(3, 0) == 0 || rnd.nextBoolean()) ? "B" : "W");
            case "JOKER" -> send(out, Proto.JOKER, rnd.nextInt(tilesOf(st, myId).length + 1));
            case "CONTINUE" -> send(out, Proto.STOP);
            case "REVEAL_SELF" -> {
                String[] mine = tilesOf(st, myId);
                for (int i = 0; i < mine.length; i++) {
                    if (!mine[i].endsWith("*")) {
                        send(out, Proto.REVEAL, i);
                        return;
                    }
                }
            }
            case "GUESS" -> {
                for (String[] seat : st.list(6)) {
                    if (seat[0].equals(String.valueOf(myId)) || !seat[1].equals("1")) continue;
                    String[] t = seat[2].split("-");
                    for (int i = 0; i < t.length; i++) {
                        if (t[i].endsWith("?")) {
                            Object guess = jokers && rnd.nextInt(13) == 0 ? "J" : guessNumber(t, i, rnd);
                            send(out, Proto.GUESS, seat[0], i, guess);
                            return;
                        }
                    }
                }
            }
            default -> { }
        }
    }

    /** 정렬 규칙을 조금 써서, 양옆에 공개된 숫자 사이에서 고른다 */
    private static int guessNumber(String[] tiles, int i, Random rnd) {
        int lo = 0, hi = 11;
        for (int k = i - 1; k >= 0; k--) {
            if (tiles[k].endsWith("*") && !tiles[k].contains("J")) {
                lo = Integer.parseInt(tiles[k].replaceAll("[^0-9]", ""));
                break;
            }
        }
        for (int k = i + 1; k < tiles.length; k++) {
            if (tiles[k].endsWith("*") && !tiles[k].contains("J")) {
                hi = Integer.parseInt(tiles[k].replaceAll("[^0-9]", ""));
                break;
            }
        }
        return lo + rnd.nextInt(Math.max(1, hi - lo + 1));
    }

    private static String[] tilesOf(Msg st, int id) {
        for (String[] seat : st.list(6)) if (seat[0].equals(String.valueOf(id))) return seat[2].split("-");
        return new String[0];
    }

    private static void send(DataOutputStream out, String cmd, Object... f) throws IOException {
        synchronized (out) { // 게임 스레드와 PING 스레드가 함께 쓴다
            out.writeUTF(Proto.encode(cmd, f));
            out.flush();
        }
    }
}
