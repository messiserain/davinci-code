package davinci.server;

import java.io.DataOutputStream;
import java.io.IOException;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketException;
import java.nio.file.Path;
import java.time.LocalTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.concurrent.Executors;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

import davinci.common.Proto;

/** 게임 서버. 수업 코드처럼 AcceptServer 스레드가 접속을 받고, 접속마다 Connection(읽기·쓰기 스레드)을 만든다. */
public final class GameServer {
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("HH:mm:ss");
    /** 동시에 받을 수 있는 접속 수. 넘으면 ERROR FULL을 보내고 바로 닫는다 */
    static final int MAX_CONNECTIONS = 200;

    private final int port;
    final Records records; // 전적. Hub보다 먼저 만든다
    private final Hub hub;
    private final ScheduledExecutorService logic = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "logic");
        t.setDaemon(true);
        return t;
    });
    private final AtomicInteger connections = new AtomicInteger();
    private ServerSocket serverSocket;
    private volatile boolean running;
    private volatile int idleMs = 30_000; // 이 시간 동안 아무 메시지도 없으면 끊긴 것으로 본다

    /** 전적은 실행한 폴더의 records.txt에 저장한다. */
    public GameServer(int port) {
        this(port, Path.of("records.txt"));
    }

    public GameServer(int port, Path recordFile) {
        this.port = port;
        this.records = new Records(recordFile);
        this.hub = new Hub(this);
    }

    /** 서버를 열고 실제로 열린 포트를 돌려준다. */
    public int start() throws IOException {
        try {
            log("전적 파일: " + records.file() + " (" + records.load() + "명)");
        } catch (IOException e) {
            log("전적 파일을 읽지 못했어요. 빈 기록으로 시작해요: " + e.getMessage());
        }
        serverSocket = new ServerSocket(port);
        running = true;
        new AcceptServer().start();
        log("서버 시작: 포트 " + serverSocket.getLocalPort());
        List<String> lan = lanAddresses();
        if (lan.isEmpty()) {
            log("네트워크에 연결돼 있지 않아요. 이 PC에서만 127.0.0.1로 접속할 수 있어요.");
        } else {
            log("다른 PC는 접속 화면의 주소에 이 중 하나를 넣어요 (포트 " + serverSocket.getLocalPort() + "):");
            for (String a : lan) log("    " + a);
        }
        return serverSocket.getLocalPort();
    }

    /** 다른 PC가 접속할 때 쓸 이 PC의 IPv4 주소들 (루프백, 169.254.x.x 제외) */
    static List<String> lanAddresses() {
        List<String> out = new ArrayList<>();
        try {
            for (NetworkInterface ni : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                if (!ni.isUp() || ni.isLoopback() || ni.isVirtual()) continue;
                for (InetAddress a : Collections.list(ni.getInetAddresses())) {
                    if (a instanceof Inet4Address && !a.isLinkLocalAddress()) {
                        out.add(a.getHostAddress() + "  (" + ni.getDisplayName() + ")");
                    }
                }
            }
        } catch (SocketException e) {
            // 주소를 못 읽어도 서버는 그대로 연다
        }
        return out;
    }

    /** 접속 요청을 기다렸다가 클라이언트마다 Connection을 만든다. */
    private final class AcceptServer extends Thread {
        AcceptServer() {
            super("accept");
        }

        @Override
        public void run() {
            while (running) {
                try {
                    Socket s = serverSocket.accept();
                    if (connections.incrementAndGet() > MAX_CONNECTIONS) {
                        reject(s);
                        continue;
                    }
                    try {
                        new Connection(s, GameServer.this, hub).start();
                    } catch (IOException e) {
                        closed();
                        s.close();
                    }
                } catch (IOException e) {
                    if (running) log("accept 오류: " + e.getMessage());
                }
            }
        }
    }

    /** 접속이 너무 많을 때: 이유를 보내고 닫는다. */
    private void reject(Socket s) {
        connections.decrementAndGet();
        log("접속 거절 (최대 " + MAX_CONNECTIONS + "명): " + s.getInetAddress().getHostAddress());
        try (s) {
            s.setSoTimeout(1000);
            DataOutputStream out = new DataOutputStream(s.getOutputStream());
            out.writeUTF(Proto.encode(Proto.ERROR, "FULL", "서버에 사람이 너무 많아요. 잠시 뒤에 다시 접속해 주세요."));
            out.flush();
        } catch (IOException ignore) {
            // 이미 끊김
        }
    }

    /** 연결 하나가 닫혔을 때 Connection이 부른다. */
    void closed() {
        connections.decrementAndGet();
    }

    int idleMs() {
        return idleMs;
    }

    /** 시험용: 응답 없음으로 볼 시간(ms). 이후에 들어오는 접속부터 적용된다. */
    public void setIdleLimit(int ms) {
        idleMs = ms;
    }

    /** 시험용: 게임 중에 끊긴 사람의 자리를 지켜 주는 시간(ms). */
    public void setAwayLimit(long ms) {
        post(() -> hub.setAway(ms));
    }

    /** 게임 로직 스레드에서 실행한다. 처리 중 예외가 나도 서버 전체가 멈추지 않게 잡아서 로그만 남긴다. */
    void post(Runnable r) {
        try {
            logic.execute(() -> {
                try {
                    r.run();
                } catch (RuntimeException e) {
                    log("처리 중 오류: " + e);
                }
            });
        } catch (RejectedExecutionException e) {
            // 서버를 끈 뒤에 도착한 메시지·접속 끊김은 버린다
        }
    }

    /** ms 뒤에 게임 로직 스레드에서 실행한다. 돌려받은 값으로 취소할 수 있다. */
    ScheduledFuture<?> schedule(Runnable r, long ms) {
        return logic.schedule(() -> {
            try {
                r.run();
            } catch (RuntimeException e) {
                log("타이머 처리 중 오류: " + e);
            }
        }, ms, TimeUnit.MILLISECONDS);
    }

    /** 도배 기준: ms 안에 count개까지. 게임 로직 스레드에서 바꾼다. */
    public void setFloodLimit(int count, long ms) {
        post(() -> hub.setFlood(count, ms));
    }

    public void stop() {
        running = false;
        try {
            serverSocket.close();
        } catch (IOException ignore) {
            // 이미 닫힘
        }
        logic.shutdown();
        log("서버 종료");
    }

    public synchronized void log(String text) {
        System.out.println(LocalTime.now().format(TIME) + "  " + text);
    }

    public static void main(String[] args) throws IOException {
        int port = args.length > 0 ? Integer.parseInt(args[0]) : Proto.PORT;
        Path recordFile = Path.of(args.length > 1 ? args[1] : "records.txt");
        new GameServer(port, recordFile).start();
    }
}
