package davinci.common;

import java.util.Collection;

/**
 * 클라이언트와 서버가 함께 쓰는 통신 규약. 자세한 표는 docs/PROTOCOL.md에 있다.
 *
 * 메시지 하나 = 명령어 + 탭 + 값 + 탭 + 값 …  을 writeUTF 한 번으로 보낸다 (수업 코드와 같은 방식).
 * 값을 공백이 아니라 탭으로 나누는 이유: 닉네임·채팅·방 제목에 공백이 들어가기 때문이다.
 * 여러 개를 담는 값(목록)은 항목을 RS(\u001E), 항목 안의 값을 US(\u001F)로 나눈다.
 * 사용자가 입력한 글자는 {@link #clean}으로 제어 문자를 지워서 구분자와 절대 섞이지 않게 한다.
 * Flutter 클라이언트(flutter_client/lib/net/protocol.dart)도 같은 이름과 구분자를 쓴다.
 */
public final class Proto {
    private Proto() { }

    public static final int PORT = 30000;

    public static final char FS = '\t';     // 값 구분
    public static final char RS = '\u001E'; // 목록의 항목 구분
    public static final char US = '\u001F'; // 항목 안의 값 구분

    // ---- 접속과 채팅 ----
    public static final String HELLO = "HELLO";     // C→S 닉네임, 캐릭터
    public static final String WELCOME = "WELCOME"; // S→C 내ID, 닉네임, 캐릭터
    public static final String ERROR = "ERROR";     // S→C 코드, 안내문구
    public static final String USERS = "USERS";     // S→C 접속자 목록 (ID,닉네임,있는곳,캐릭터)
    public static final String SYS = "SYS";         // S→C 안내문구 (같은 곳에 있는 사람에게만)
    public static final String CHAT = "CHAT";       // C→S 내용 / S→C 보낸ID, 닉네임, 내용
    public static final String WHISPER = "WHISPER"; // C→S 받는닉네임, 내용 / S→C 보낸ID, 보낸닉네임, 받는닉네임, 내용
    public static final String AVATAR = "AVATAR";   // C→S 캐릭터 (바꾸면 서버가 모두에게 USERS를 다시 보낸다)

    /** 고를 수 있는 캐릭터 수 (0 ~ AVATARS-1). 클라이언트의 ui/characters.dart 목록과 개수가 같아야 한다. */
    public static final int AVATARS = 24;

    // ---- 대기실과 방 ----
    public static final String LOBBY = "LOBBY";     // S→C 방목록 (방번호,현재인원,최대인원,상태,잠김,제목)
    public static final String CREATE = "CREATE";   // C→S 최대인원, 제한시간, 비밀번호, 제목
    public static final String ENTER = "ENTER";     // C→S 방번호, 비밀번호
    public static final String ROOM = "ROOM";       // S→C 방번호, 방장ID, 최대인원, 제한시간, 참가자목록(ID,닉네임,준비), 제목
    public static final String READY = "READY";     // C→S 준비여부(1/0)
    public static final String START = "START";     // C→S
    public static final String LEAVE = "LEAVE";     // C→S
    public static final String LEFT = "LEFT";       // S→C 안내문구

    // ---- 게임 ----
    public static final String GAMESTART = "GAMESTART"; // S→C 순서목록 (ID,닉네임)
    public static final String STATE = "STATE";         // S→C 단계, 차례ID, 검정더미, 흰더미, 남은초, 뽑은타일, 자리목록(ID,생존,타일들)
    public static final String TURN = "TURN";           // S→C 플레이어ID
    public static final String DRAW = "DRAW";           // C→S 색(B/W)
    public static final String GUESS = "GUESS";         // C→S 대상ID, 자리번호, 숫자
    public static final String GUESSED = "GUESSED";     // S→C 추리자ID, 대상ID, 자리번호, 숫자, OK/NO
    public static final String STOP = "STOP";           // C→S
    public static final String REVEAL = "REVEAL";       // C→S 자리번호
    public static final String PLACED = "PLACED";       // S→C 플레이어ID, 자리번호, 공개여부
    public static final String ELIM = "ELIM";           // S→C 플레이어ID
    public static final String TIMEOUT = "TIMEOUT";     // S→C 플레이어ID, 단계
    public static final String FORFEIT = "FORFEIT";     // S→C 플레이어ID, 사유
    public static final String GAMEOVER = "GAMEOVER";   // S→C 순위목록 (순위,ID,닉네임)

    /** 명령어와 값들을 탭으로 이어 한 줄로 만든다. */
    public static String encode(String cmd, Object... fields) {
        StringBuilder sb = new StringBuilder(cmd);
        for (Object f : fields) sb.append(FS).append(f == null ? "" : f.toString());
        return sb.toString();
    }

    /** 목록의 항목 하나 (값들을 US로 잇는다). */
    public static String record(Object... values) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < values.length; i++) {
            if (i > 0) sb.append(US);
            sb.append(values[i]);
        }
        return sb.toString();
    }

    /** 항목들을 RS로 잇는다. */
    public static String list(Collection<String> records) {
        return String.join(String.valueOf(RS), records);
    }

    /** 사용자 입력에서 제어 문자(탭·줄바꿈·구분자 포함)를 공백으로 바꾸고, 앞뒤 공백을 지우고, 길이를 자른다. */
    public static String clean(String s, int maxLen) {
        if (s == null) return "";
        StringBuilder sb = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            sb.append(c < 0x20 || c == 0x7F ? ' ' : c);
        }
        String r = sb.toString().trim();
        return r.length() > maxLen ? r.substring(0, maxLen).trim() : r;
    }

    /** 로그에서 보기 좋게 탭을 ⇥로, 목록 구분자를 │ , 로 바꾼다. */
    public static String pretty(String line) {
        return line.replace(FS, '⇥').replace(RS, '│').replace(US, ',');
    }
}
