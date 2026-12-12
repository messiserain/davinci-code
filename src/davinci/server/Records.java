package davinci.server;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * 닉네임별 전적(승·패). 서버를 켤 때 파일에서 읽고, 게임이 끝날 때마다 파일에 다시 쓴다.
 * 파일은 한 줄에 한 사람: "닉네임⇥승⇥패" (UTF-8). 게임 로직 스레드에서만 쓴다.
 */
final class Records {
    /** 랭킹에 보낼 사람 수 */
    static final int TOP = 20;

    /** 랭킹 한 줄 */
    record Row(int rank, String name, int wins, int losses) { }

    private static final class Entry {
        String name;
        int wins;
        int losses;

        Entry(String name) {
            this.name = name;
        }
    }

    /** 승이 많은 순, 같으면 패가 적은 순, 그것도 같으면 닉네임 순 */
    private static final Comparator<Entry> ORDER = Comparator.<Entry>comparingInt(e -> -e.wins)
            .thenComparingInt(e -> e.losses)
            .thenComparing(e -> e.name);

    private final Path file;
    private final Map<String, Entry> entries = new LinkedHashMap<>(); // 소문자 닉네임 → 전적

    Records(Path file) {
        this.file = file;
    }

    Path file() {
        return file.toAbsolutePath();
    }

    /** 파일에서 읽고 몇 명인지 돌려준다. 파일이 없으면 빈 기록으로 시작한다. 형식이 틀린 줄은 건너뛴다. */
    int load() throws IOException {
        entries.clear();
        if (!Files.exists(file)) return 0;
        for (String line : Files.readAllLines(file, StandardCharsets.UTF_8)) {
            String[] f = line.split("\t");
            if (f.length < 3 || f[0].isBlank()) continue;
            try {
                int wins = Integer.parseInt(f[1].trim());
                int losses = Integer.parseInt(f[2].trim());
                Entry e = entry(f[0].trim());
                e.wins = Math.max(0, wins);
                e.losses = Math.max(0, losses);
            } catch (NumberFormatException ignore) {
                // 숫자가 아닌 줄
            }
        }
        return entries.size();
    }

    /** 한 판의 결과: 1등은 승, 나머지는 모두 패(기권도 패). */
    void addGame(String winner, List<String> losers) {
        entry(winner).wins++;
        for (String n : losers) entry(n).losses++;
    }

    /** 파일에 다시 쓴다. 쓰는 도중에 서버가 꺼져도 예전 파일이 남도록 임시 파일에 쓴 뒤 바꿔 넣는다. */
    void save() throws IOException {
        List<String> lines = new ArrayList<>();
        for (Entry e : sorted()) lines.add(e.name + "\t" + e.wins + "\t" + e.losses);
        Path target = file();
        Path tmp = target.resolveSibling(target.getFileName() + ".tmp");
        Files.write(tmp, lines, StandardCharsets.UTF_8);
        Files.move(tmp, target, StandardCopyOption.REPLACE_EXISTING);
    }

    /** 랭킹 앞에서 n명. 승·패가 같으면 같은 순위이고, 다음 순위는 그만큼 건너뛴다 (1, 1, 3). */
    List<Row> top(int n) {
        List<Entry> all = sorted();
        List<Row> rows = new ArrayList<>();
        int rank = 0;
        for (int i = 0; i < all.size() && i < n; i++) {
            Entry e = all.get(i);
            Entry prev = i == 0 ? null : all.get(i - 1);
            if (prev == null || prev.wins != e.wins || prev.losses != e.losses) rank = i + 1;
            rows.add(new Row(rank, e.name, e.wins, e.losses));
        }
        return rows;
    }

    private List<Entry> sorted() {
        List<Entry> all = new ArrayList<>(entries.values());
        all.sort(ORDER);
        return all;
    }

    /** 닉네임은 대소문자를 가리지 않고 같은 사람으로 본다. 보여 주는 이름은 마지막에 쓴 대로. */
    private Entry entry(String name) {
        Entry e = entries.computeIfAbsent(name.toLowerCase(Locale.ROOT), k -> new Entry(name));
        e.name = name;
        return e;
    }
}
