package davinci;

import java.io.BufferedInputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Socket;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Random;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;

import davinci.common.Msg;
import davinci.common.Proto;
import davinci.server.GameServer;

/** 방과 게임 진행을 실제 소켓으로 검사한다. */
public final class GameServerTest {
    private static int pass, fail;

    static void check(boolean ok, String what) {
        if (ok) pass++;
        else fail++;
        System.out.println((ok ? "  [통과] " : "  [실패] ") + what);
    }

    /** 테스트용 클라이언트: 받은 메시지를 큐에 쌓아 두고, 원하는 명령어가 올 때까지 기다린다. */
    static final class Raw {
        final Socket s;
        final DataOutputStream out;
        final LinkedBlockingQueue<Msg> inbox = new LinkedBlockingQueue<>();
        int id;
        String name;
        String key; // 재접속키
        Msg state; // 마지막으로 받은 STATE

        Raw(int port, String name) throws Exception {
            this(port);
            hello(name, "");
            autoPing();
        }

        /** 실제 클라이언트처럼 5초마다 PING을 보낸다. 서버의 응답 없음 판정에 걸리지 않게 한다. */
        void autoPing() {
            Thread t = new Thread(() -> {
                try {
                    while (true) {
                        Thread.sleep(5000);
                        send(Proto.PING);
                    }
                } catch (IOException | InterruptedException e) {
                    // 연결이 끝남
                }
            });
            t.setDaemon(true);
            t.start();
        }

        /** 접속만 하고 HELLO는 보내지 않는다. */
        Raw(int port) throws Exception {
            s = new Socket("127.0.0.1", port);
            out = new DataOutputStream(s.getOutputStream());
            DataInputStream in = new DataInputStream(new BufferedInputStream(s.getInputStream()));
            Thread t = new Thread(() -> {
                try {
                    while (true) inbox.add(Msg.parse(in.readUTF()));
                } catch (IOException e) {
                    inbox.add(Msg.parse("__CLOSED"));
                }
            });
            t.setDaemon(true);
            t.start();
        }

        void hello(String name, String key) throws Exception {
            this.name = name;
            send(Proto.HELLO, name, 0, key);
            Msg w = expect(Proto.WELCOME);
            id = w.i(0, -1);
            this.key = w.s(3);
        }

        void send(String cmd, Object... f) throws IOException {
            synchronized (out) {
                out.writeUTF(Proto.encode(cmd, f));
                out.flush();
            }
        }

        Msg expect(String cmd) throws InterruptedException {
            long end = System.currentTimeMillis() + 5000;
            while (System.currentTimeMillis() < end) {
                Msg m = inbox.poll(100, TimeUnit.MILLISECONDS);
                if (m != null && m.cmd.equals(cmd)) return m;
            }
            return Msg.parse("__TIMEOUT");
        }

        /** 오류 코드를 기다린다 */
        String error() throws InterruptedException {
            return expect(Proto.ERROR).s(0);
        }

        boolean none(String cmd, long ms) throws InterruptedException {
            long end = System.currentTimeMillis() + ms;
            while (System.currentTimeMillis() < end) {
                Msg m = inbox.poll(50, TimeUnit.MILLISECONDS);
                if (m != null && m.cmd.equals(cmd)) return false;
            }
            return true;
        }
    }

    /** ROOM의 참가자목록에서 그 사람의 끊김 값 */
    static String awayFlag(Msg room, int id) {
        for (String[] p : room.list(4)) if (p[0].equals(String.valueOf(id))) return p.length > 3 ? p[3] : "";
        return "";
    }

    public static void main(String[] args) throws Exception {
        Path recordFile = Files.createTempFile("davinci-records", ".txt");
        Files.delete(recordFile); // 전적 파일이 없는 상태에서 시작
        recordFile.toFile().deleteOnExit();
        GameServer server = new GameServer(0, recordFile);
        int port = server.start();
        server.setAwayLimit(3000); // 끊긴 사람의 자리는 3초만 지킨다

        System.out.println("- 대기실과 방");
        Raw a = new Raw(port, "재윤");
        check(a.expect(Proto.LOBBY).size() == 1, "등록하면 방 목록(LOBBY)을 받음");
        Raw b = new Raw(port, "제윤");
        Raw c = new Raw(port, "민수");
        a.send(Proto.CREATE, 2, 0, "", "초보만 오세요");
        Msg room = a.expect(Proto.ROOM);
        int roomId = room.i(0, -1);
        check(room.i(1, -1) == a.id && room.i(2, -1) == 2 && room.s(5).equals("초보만 오세요"), "방 만들기 → ROOM (방장·인원·제목)");
        c.expect(Proto.LOBBY); // 등록 직후 받은 빈 목록
        Msg lobby = c.expect(Proto.LOBBY);
        check(lobby.list(0).size() == 1 && lobby.list(0).get(0)[3].equals("WAIT"), "로비 사람에게 방 목록 갱신");
        c.send(Proto.CREATE, 9, 0, "", "x");
        check(c.error().equals("BAD_FORMAT"), "인원이 2~4명이 아니면 거절");
        c.send(Proto.CREATE, 3, 30, "1234", "비번방");
        int lockedId = c.expect(Proto.ROOM).i(0, -1);
        b.send(Proto.ENTER, lockedId, "0000");
        check(b.error().equals("WRONG_PW"), "비밀번호가 틀리면 거절");
        b.send(Proto.ENTER, 99, "");
        check(b.error().equals("NO_ROOM"), "없는 방은 거절");
        b.send(Proto.ENTER, roomId, "");
        Msg r2 = a.expect(Proto.ROOM);
        check(r2.list(4).size() == 2, "들어오면 방 사람 모두에게 ROOM (2명)");
        a.send(Proto.START);
        check(a.error().equals("NOT_READY"), "준비 안 했으면 시작 거절");
        b.send(Proto.START);
        check(b.error().equals("NOT_HOST"), "방장이 아니면 시작 거절");

        System.out.println("- 채팅 범위 (방 / 로비)");
        a.send(Proto.CHAT, "방에서 하는 말");
        check(b.expect(Proto.CHAT).s(2).equals("방에서 하는 말"), "같은 방 사람은 받음");
        check(c.none(Proto.CHAT, 400), "다른 방 사람은 받지 않음");
        a.send(Proto.WHISPER, "민수", "귓속말은 어디든");
        check(c.expect(Proto.WHISPER).s(3).equals("귓속말은 어디든"), "귓속말은 다른 방에도 전달");

        System.out.println("- 2인 게임 시작과 정보 은닉");
        b.send(Proto.READY, 1);
        a.expect(Proto.ROOM);
        a.send(Proto.START);
        Msg gs = a.expect(Proto.GAMESTART);
        check(gs.list(0).size() == 2 && gs.list(0).get(0)[0].equals(String.valueOf(a.id)), "GAMESTART: 방장부터 차례 순서");
        Msg sa = a.expect(Proto.STATE);
        Msg sb = b.expect(Proto.STATE);
        check(sa.s(0).equals("DRAW") && sa.i(1, -1) == a.id, "첫 단계는 방장의 DRAW");
        check(sa.i(2, 0) + sa.i(3, 0) == 16, "2인: 더미 16개 (4개씩 나눔)");
        check(tiles(sa, a.id).length == 4 && tiles(sa, b.id).length == 4, "2인: 4개씩");
        check(hidesOthers(sa, a.id) && hidesOthers(sb, b.id), "남의 숨은 타일은 색만 (B? / W?)");
        check(!hasHidden(tiles(sa, a.id)), "내 타일은 숫자까지 보임");
        check(a.expect(Proto.TURN).i(0, -1) == a.id, "TURN 알림");
        c.send(Proto.LEAVE); // 비번방 정리
        c.expect(Proto.LEFT);
        c.send(Proto.ENTER, roomId, "");
        check(c.error().equals("ROOM_PLAYING"), "게임 중인 방에는 못 들어감");

        System.out.println("- 차례 진행 (뽑기 → 추리 → 멈춤 / 틀림)");
        b.send(Proto.DRAW, "B");
        check(b.error().equals("NOT_YOUR_TURN"), "내 차례가 아니면 거절");
        a.send(Proto.DRAW, "B");
        sa = a.expect(Proto.STATE);
        sb = b.expect(Proto.STATE);
        check(sa.s(0).equals("GUESS") && sa.s(5).matches("B\\d+"), "뽑은 사람은 뽑은 타일 숫자를 봄");
        check(sb.s(5).equals("B?"), "다른 사람에게 뽑은 타일은 색만");
        int bNumber = number(tiles(sb, b.id)[0]); // 테스트라서 b의 화면을 보고 정답을 안다
        a.send(Proto.GUESS, b.id, 0, bNumber);
        Msg gd = b.expect(Proto.GUESSED);
        check(gd.s(4).equals("OK") && gd.i(0, -1) == a.id, "맞힘 → 모두에게 GUESSED OK");
        sa = a.expect(Proto.STATE);
        check(sa.s(0).equals("CONTINUE") && tiles(sa, b.id)[0].endsWith("*"), "맞힌 타일 공개, 계속/멈춤 단계");
        a.send(Proto.STOP);
        Msg pl = b.expect(Proto.PLACED);
        check(pl.i(0, -1) == a.id && pl.s(2).equals("0"), "멈춤 → 뽑은 타일을 숨긴 채 넣음 (PLACED 0)");
        check(b.expect(Proto.TURN).i(0, -1) == b.id, "차례가 넘어감");
        sb = b.expect(Proto.STATE);
        check(tiles(sb, a.id).length == 5 && hidesOthers(sb, b.id), "a는 5개, 숨긴 채 넣은 타일은 b에게 안 보임");
        b.send(Proto.DRAW, "W");
        b.expect(Proto.STATE);
        sa = a.expect(Proto.STATE);
        String[] mine = tiles(sa, a.id);
        int wrong = wrongNumber(mine, 0);
        b.send(Proto.GUESS, a.id, 0, wrong);
        check(a.expect(Proto.GUESSED).s(4).equals("NO"), "틀림 → GUESSED NO");
        check(a.expect(Proto.PLACED).s(2).equals("1"), "틀리면 뽑은 타일을 공개해서 넣음 (PLACED 1)");
        check(a.expect(Proto.TURN).i(0, -1) == a.id, "틀리면 차례가 넘어감");

        System.out.println("- 캐릭터 바꾸기, 끊겼다가 다시 연결, 기권");
        a.send(Proto.AVATAR, 7);
        boolean seen = false;
        for (String[] r : b.expect(Proto.USERS).list(0)) if (r[0].equals(String.valueOf(a.id))) seen = r[3].equals("7");
        check(seen, "게임 중에 캐릭터를 바꾸면 모두에게 USERS (캐릭터 7)");
        a.send(Proto.AVATAR, Proto.AVATARS);
        check(a.error().equals("BAD_FORMAT"), "없는 캐릭터 번호는 거절");
        check(b.key.matches("[0-9a-f]{16}"), "WELCOME에 재접속키(16자리)가 옴");
        b.s.close(); // b의 접속이 끊김
        Msg awayRoom = a.expect(Proto.ROOM);
        check(awayFlag(awayRoom, b.id).equals("1"), "게임 중에 끊기면 ROOM에 끊김 표시");
        check(a.expect(Proto.SYS).s(0).contains("연결이 끊겼어요"), "남은 사람에게 기다린다고 알림 (SYS)");
        check(a.none(Proto.FORFEIT, 300), "바로 기권시키지 않음");
        Raw thief = new Raw(port);
        thief.send(Proto.HELLO, "제윤", 0, "0123456789abcdef");
        check(thief.error().equals("NAME_TAKEN"), "재접속키가 틀리면 같은 닉네임으로 들어올 수 없음");
        Raw b2 = new Raw(port);
        b2.hello("제윤", b.key);
        check(b2.id == b.id && b2.key.equals(b.key), "재접속키로 다시 접속하면 같은 ID로 돌아옴");
        Msg backRoom = b2.expect(Proto.ROOM);
        check(backRoom.i(0, -1) == roomId && awayFlag(backRoom, b.id).equals("0"), "돌아온 사람에게 방 정보 (끊김 표시 꺼짐)");
        check(b2.expect(Proto.GAMESTART).list(0).size() == 2, "게임 순서(GAMESTART)를 다시 받음");
        Msg backState = b2.expect(Proto.STATE);
        check(tiles(backState, b.id).length >= 4 && !hasHidden(tiles(backState, b.id)), "내 타일 숫자가 다시 보임 (STATE)");
        check(a.expect(Proto.SYS).s(0).contains("다시 연결됐어요"), "남은 사람에게 돌아왔다고 알림");
        b2.s.close(); // 이번에는 돌아오지 않음
        Msg ff = a.expect(Proto.FORFEIT);
        check(ff.i(0, -1) == b.id, "자리를 지키는 시간(3초)이 지나면 기권 (FORFEIT)");
        Msg go = a.expect(Proto.GAMEOVER);
        check(go.list(0).size() == 2 && go.list(0).get(0)[1].equals(String.valueOf(a.id)), "2인이면 남은 사람이 1등 (GAMEOVER)");
        Msg back = a.expect(Proto.ROOM);
        check(back.list(4).size() == 1, "방은 대기 상태로 돌아오고 1명 남음");

        System.out.println("- 제한시간 (1초)");
        a.send(Proto.LEAVE);
        check(a.expect(Proto.LEFT).cmd.equals(Proto.LEFT), "나가기 → LEFT");
        Raw d = new Raw(port, "하늘");
        a.send(Proto.CREATE, 2, 1, "", "빨리빨리");
        int fastId = a.expect(Proto.ROOM).i(0, -1);
        d.send(Proto.ENTER, fastId, "");
        d.send(Proto.READY, 1);
        d.expect(Proto.ROOM);
        d.expect(Proto.ROOM);
        a.send(Proto.START);
        Msg first = a.expect(Proto.STATE);
        check(first.i(4, 0) >= 1, "STATE에 남은 초가 들어감");
        Msg to1 = d.expect(Proto.TIMEOUT);
        check(to1.i(0, -1) == a.id && to1.s(1).equals("DRAW"), "1초 지나면 TIMEOUT (뽑기 대신 무작위)");
        Msg to2 = d.expect(Proto.TIMEOUT);
        check(to2.s(1).equals("GUESS"), "추리도 안 하면 TIMEOUT (오답 처리)");
        check(d.expect(Proto.PLACED).s(2).equals("1"), "오답 처리라 뽑은 타일을 공개해서 넣음");
        a.send(Proto.LEAVE);
        d.send(Proto.LEAVE);

        for (int n = 3; n <= 4; n++) {
            System.out.println("- " + n + "인 게임을 끝까지");
            List<Raw> ps = new ArrayList<>();
            for (int i = 0; i < n; i++) ps.add(new Raw(port, "p" + n + "_" + i));
            ps.get(0).send(Proto.CREATE, n, 0, "", n + "인방");
            int id = ps.get(0).expect(Proto.ROOM).i(0, -1);
            for (int i = 1; i < n; i++) {
                ps.get(i).send(Proto.ENTER, id, "");
                ps.get(i).send(Proto.READY, 1);
            }
            Thread.sleep(300);
            ps.get(0).send(Proto.START);
            int each = n == 4 ? 3 : 4;
            Msg st = ps.get(1).expect(Proto.STATE);
            boolean counts = true;
            for (Raw p : ps) counts &= tiles(st, p.id).length == each;
            check(counts, n + "인: " + each + "개씩 받음");
            check(st.i(2, 0) + st.i(3, 0) == 24 - each * n, n + "인: 더미 " + (24 - each * n) + "개");
            ps.get(1).state = st;
            Msg over = playOut(ps);
            check(over != null && over.list(0).size() == n, n + "인: 끝까지 가서 순위 " + n + "명");
            for (Raw p : ps) p.s.close();
        }

        System.out.println("- 조커 방과 관전");
        List<Raw> jp = new ArrayList<>();
        for (int i = 0; i < 3; i++) jp.add(new Raw(port, "j" + i));
        jp.get(0).send(Proto.CREATE, 3, 0, "", "조커방", 1);
        Msg jr = jp.get(0).expect(Proto.ROOM);
        int jid = jr.i(0, -1);
        check(jr.s(6).equals("1"), "조커 방: ROOM에 조커 표시");
        Raw w = new Raw(port, "구경꾼");
        boolean lobbyJoker = false;
        for (String[] r : w.expect(Proto.LOBBY).list(0)) if (r[0].equals(String.valueOf(jid))) lobbyJoker = r[6].equals("1");
        check(lobbyJoker, "LOBBY 방 목록에도 조커 표시");
        for (int i = 1; i < 3; i++) {
            jp.get(i).send(Proto.ENTER, jid, "");
            jp.get(i).send(Proto.READY, 1);
        }
        Thread.sleep(300);
        w.send(Proto.WATCH, jid, "");
        Msg wr = w.expect(Proto.ROOM);
        check(wr.list(7).size() == 1 && wr.list(7).get(0)[0].equals(String.valueOf(w.id)), "관전 → ROOM의 관전자 목록에 들어감");
        check(wr.list(4).size() == 3, "관전자는 참가자 수에 안 들어감");
        w.send(Proto.READY, 1);
        check(w.error().equals("BAD_MOVE"), "관전자는 준비할 수 없음");
        jp.get(0).send(Proto.START);
        check(w.expect(Proto.GAMESTART).list(0).size() == 3, "관전자도 GAMESTART를 받음");
        Msg ws = w.expect(Proto.STATE);
        check(hidesOthers(ws, w.id), "관전자의 STATE에는 숨은 숫자가 없음");
        check(ws.i(2, 0) + ws.i(3, 0) == 26 - 12, "조커 방: 더미 14개 (24 + 조커 2 - 12)");
        w.send(Proto.DRAW, "B");
        check(w.error().equals("BAD_MOVE"), "관전자는 둘 수 없음");
        w.send(Proto.JOIN);
        check(w.error().equals("ROOM_PLAYING"), "게임 중에는 관전자가 참가할 수 없음");
        w.send(Proto.CHAT, "구경 왔어요");
        check(jp.get(1).expect(Proto.CHAT).s(2).equals("구경 왔어요"), "관전자 채팅은 방 사람에게 감");
        jokerGame = true;
        Msg jover = playOut(jp);
        jokerGame = false;
        check(jover != null && jover.list(0).size() == 3, "조커 방: 3인 끝까지");
        boolean watcherHides = true, watcherOver = false;
        Msg wm;
        while ((wm = w.inbox.poll(300, TimeUnit.MILLISECONDS)) != null) {
            if (wm.cmd.equals(Proto.STATE) && !wm.s(0).equals("OVER")) watcherHides &= hidesOthers(wm, w.id);
            if (wm.cmd.equals(Proto.GAMEOVER)) watcherOver = true;
        }
        check(watcherHides, "관전자는 끝까지 공개된 숫자만 봄");
        check(watcherOver, "관전자도 결과(GAMEOVER)를 받음");
        w.send(Proto.LEAVE);
        check(w.expect(Proto.LEFT).s(0).contains("관전"), "관전 그만 → LEFT");
        boolean gone = false;
        for (int k = 0; k < 5 && !gone; k++) { // 최신 ROOM까지 읽는다
            Msg rm = jp.get(0).expect(Proto.ROOM);
            if (!rm.cmd.equals(Proto.ROOM)) break;
            gone = rm.list(7).isEmpty();
        }
        check(gone, "남은 사람의 ROOM에서 관전자가 빠짐");

        System.out.println("- 관전하다 참가");
        w.send(Proto.WATCH, jid, "");
        w.expect(Proto.ROOM);
        w.send(Proto.JOIN);
        check(w.error().equals("ROOM_FULL"), "자리가 없으면 참가 거절 (3/3)");
        jp.get(0).send(Proto.JOIN);
        check(jp.get(0).error().equals("BAD_MOVE"), "관전자가 아니면 JOIN 거절");
        jp.get(2).send(Proto.LEAVE);
        jp.get(2).expect(Proto.LEFT); // 서버가 나가기를 처리한 뒤에 참가를 보낸다
        w.send(Proto.JOIN);
        boolean seated = false;
        for (int k = 0; k < 5 && !seated; k++) {
            Msg rm = w.expect(Proto.ROOM);
            if (!rm.cmd.equals(Proto.ROOM)) break;
            List<String[]> ms = rm.list(4);
            seated = ms.size() == 3 && ms.get(2)[0].equals(String.valueOf(w.id)) && rm.list(7).isEmpty();
        }
        check(seated, "자리가 나면 관전자가 참가자 끝에 들어감");
        w.send(Proto.READY, 1);
        boolean readyNow = false;
        for (int k = 0; k < 5 && !readyNow; k++) {
            Msg rm = w.expect(Proto.ROOM);
            if (!rm.cmd.equals(Proto.ROOM)) break;
            for (String[] mm : rm.list(4)) if (mm[0].equals(String.valueOf(w.id))) readyNow = mm[2].equals("1");
        }
        check(readyNow, "참가한 뒤에는 준비할 수 있음");

        System.out.println("- 연결 확인 (PING)");
        server.setIdleLimit(1000); // 1초 동안 아무것도 안 오면 끊긴 것으로 본다
        Raw quiet = new Raw(port, "조용");
        quiet.send(Proto.PING);
        check(quiet.expect(Proto.PONG).cmd.equals(Proto.PONG), "PING을 보내면 PONG");
        check(quiet.expect("__CLOSED").cmd.equals("__CLOSED"), "1초 동안 아무것도 안 보내면 서버가 연결을 끊음");
        Raw alive = new Raw(port, "살아있음");
        boolean stayed = true;
        for (int i = 0; i < 6; i++) {
            alive.send(Proto.PING);
            stayed &= alive.none("__CLOSED", 400);
        }
        check(stayed, "PING을 계속 보내면 2.4초가 지나도 연결이 유지됨");
        alive.s.close();
        server.setIdleLimit(30_000);
        Raw early = new Raw(port);
        early.send(Proto.CHAT, "안녕");
        check(early.error().equals("NOT_HELLO"), "닉네임 등록 전에는 HELLO만 받음");
        early.s.close();
        List<Socket> crowd = new ArrayList<>();
        for (int i = 0; i < 200; i++) crowd.add(new Socket("127.0.0.1", port)); // 최대 200명까지 채운다
        Raw extra = new Raw(port);
        check(extra.error().equals("FULL"), "동시 접속 200명을 넘으면 FULL을 받음");
        check(extra.expect("__CLOSED").cmd.equals("__CLOSED"), "FULL을 보낸 뒤 연결을 끊음");
        for (Socket one : crowd) one.close();
        boolean welcomed = false;
        for (int i = 0; i < 20 && !welcomed; i++) { // 끊긴 연결 수가 줄어들 때까지 잠깐 기다린다
            Thread.sleep(100);
            Raw again = new Raw(port);
            again.send(Proto.HELLO, "다시와요", "0", "");
            Msg m = again.inbox.poll(2, TimeUnit.SECONDS);
            while (m != null && !m.cmd.equals(Proto.WELCOME) && !m.cmd.equals(Proto.ERROR)) {
                m = again.inbox.poll(2, TimeUnit.SECONDS);
            }
            welcomed = m != null && m.cmd.equals(Proto.WELCOME);
            again.s.close();
        }
        check(welcomed, "사람이 나가면 다시 접속할 수 있음");

        System.out.println("- 전적과 랭킹");
        w.send(Proto.RANK);
        Msg rk = w.expect(Proto.RANKING);
        List<String[]> rows = rk.list(0);
        int wins = 0, losses = 0;
        boolean ordered = true;
        for (int i = 0; i < rows.size(); i++) {
            wins += Integer.parseInt(rows.get(i)[2]);
            losses += Integer.parseInt(rows.get(i)[3]);
            if (i > 0 && Integer.parseInt(rows.get(i)[2]) > Integer.parseInt(rows.get(i - 1)[2])) ordered = false;
        }
        check(rows.size() == 13, "게임에 나온 13명이 모두 랭킹에 있음");
        check(wins == 5 && losses == 9, "끝난 5판이 모두 기록됨 (승 5, 패 9, 기권도 패)");
        check(ordered && rows.get(0)[0].equals("1"), "승이 많은 순으로 정렬");
        check(Arrays.asList(rank(rows, "하늘")).equals(List.of("1", "하늘", "1", "0")), "1승 0패는 공동 1위 (하늘)");
        check(Arrays.asList(rank(rows, "재윤")).equals(List.of("5", "재윤", "1", "1")), "1승 1패는 공동 1위 4명 다음이라 5위 (재윤)");
        check(Arrays.asList(rank(rows, "제윤")).equals(List.of("6", "제윤", "0", "1")), "기권도 패: 제윤은 0승 1패로 공동 6위");
        check(Files.readAllLines(recordFile).size() == 13, "전적 파일에 13명이 저장됨");
        for (Raw p : jp) p.s.close();
        w.s.close();
        server.stop();

        GameServer again = new GameServer(0, recordFile);
        Raw z = new Raw(again.start(), "다시");
        z.send(Proto.RANK);
        check(z.expect(Proto.RANKING).s(0).equals(rk.s(0)), "서버를 다시 켜도 파일에서 같은 랭킹을 읽음");
        z.s.close();
        again.stop();
        System.out.println();
        System.out.println("GameServerTest: 통과 " + pass + ", 실패 " + fail);
        System.exit(fail > 0 ? 1 : 0);
    }

    // ---- 자동 대전: 모두가 간단히 둔다 ----

    private static boolean leaked;
    private static boolean jokerGame;

    static Msg playOut(List<Raw> ps) throws Exception {
        Random rnd = new Random(7);
        leaked = false;
        long end = System.currentTimeMillis() + 60_000;
        while (System.currentTimeMillis() < end) {
            for (Raw p : ps) {
                Msg m;
                while ((m = p.inbox.poll()) != null) {
                    if (m.cmd.equals(Proto.GAMEOVER)) {
                        check(!leaked, "자동 대전 내내 남의 숨은 숫자가 한 번도 안 보임");
                        return m;
                    }
                    if (m.cmd.equals(Proto.STATE)) {
                        p.state = m;
                        if (!m.s(0).equals("OVER") && !hidesOthers(m, p.id)) leaked = true;
                        if (m.i(1, -1) == p.id) act(p, m, rnd);
                    }
                }
            }
            Thread.sleep(5);
        }
        return null;
    }

    static void act(Raw p, Msg st, Random rnd) throws IOException {
        switch (st.s(0)) {
            case "DRAW":
                p.send(Proto.DRAW, st.i(2, 0) > 0 ? "B" : "W");
                break;
            case "JOKER":
                p.send(Proto.JOKER, rnd.nextInt(tiles(st, p.id).length + 1));
                break;
            case "CONTINUE":
                p.send(Proto.STOP);
                break;
            case "REVEAL_SELF": {
                String[] mine = tiles(st, p.id);
                for (int i = 0; i < mine.length; i++) {
                    if (!mine[i].endsWith("*")) {
                        p.send(Proto.REVEAL, i);
                        break;
                    }
                }
                break;
            }
            case "GUESS":
                for (String[] seat : st.list(6)) {
                    if (seat[0].equals(String.valueOf(p.id)) || !seat[1].equals("1")) continue;
                    String[] t = seat[2].split("-");
                    for (int i = 0; i < t.length; i++) {
                        if (t[i].endsWith("?")) {
                            Object guess = jokerGame && rnd.nextInt(13) == 0 ? "J" : rnd.nextInt(12);
                            p.send(Proto.GUESS, seat[0], i, guess);
                            return;
                        }
                    }
                }
                break;
            default:
        }
    }

    /** 랭킹에서 그 사람의 줄 (순위, 닉네임, 승, 패) */
    static String[] rank(List<String[]> rows, String name) {
        for (String[] r : rows) if (r[1].equals(name)) return r;
        return new String[] { "", name, "", "" };
    }

    // ---- STATE 읽기 ----

    /** 그 사람의 타일 표기들 */
    static String[] tiles(Msg state, int playerId) {
        for (String[] seat : state.list(6)) {
            if (seat[0].equals(String.valueOf(playerId))) return seat[2].isEmpty() ? new String[0] : seat[2].split("-");
        }
        return new String[0];
    }

    /** viewer가 받은 STATE에서 남의 타일은 공개(*) 아니면 색만(?)인가 */
    static boolean hidesOthers(Msg state, int viewer) {
        for (String[] seat : state.list(6)) {
            if (seat[0].equals(String.valueOf(viewer))) continue;
            for (String t : seat[2].split("-")) if (!t.endsWith("*") && !t.endsWith("?")) return false;
        }
        return true;
    }

    static boolean hasHidden(String[] tiles) {
        for (String t : tiles) if (t.endsWith("?")) return true;
        return false;
    }

    static int number(String tile) {
        return Integer.parseInt(tile.replaceAll("[^0-9]", ""));
    }

    static int wrongNumber(String[] tiles, int index) {
        return (number(tiles[index]) + 1) % 12;
    }
}
