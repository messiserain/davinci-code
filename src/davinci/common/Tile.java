package davinci.common;

/** 타일 하나. 색과 숫자는 처음부터 정해져 있고, 공개 여부만 바뀐다. */
public final class Tile implements Comparable<Tile> {

    public static final int MIN_NUMBER = 0;
    public static final int MAX_NUMBER = 11;
    /** 조커의 숫자 자리 값. 조커는 숫자가 없고 주인이 고른 자리에 놓인다. */
    public static final int JOKER = -1;

    /** 타일 색. 숫자가 같으면 검정이 왼쪽에 온다(선언 순서). */
    public enum Color {
        BLACK('B'), WHITE('W');

        private final char code;

        Color(char code) {
            this.code = code;
        }

        public char code() {
            return code;
        }

        /** "B" 또는 "W"를 색으로 바꾼다. 다른 값이면 null. */
        public static Color fromCode(String s) {
            if ("B".equals(s)) return BLACK;
            if ("W".equals(s)) return WHITE;
            return null;
        }
    }

    private final Color color;
    private final int number;
    private boolean revealed;

    public Tile(Color color, int number) {
        if (color == null) throw new IllegalArgumentException("색이 없습니다.");
        if (number != JOKER && (number < MIN_NUMBER || number > MAX_NUMBER)) {
            throw new IllegalArgumentException("타일 숫자는 0~11입니다: " + number);
        }
        this.color = color;
        this.number = number;
    }

    public Color color() {
        return color;
    }

    public int number() {
        return number;
    }

    public boolean isJoker() {
        return number == JOKER;
    }

    public boolean isRevealed() {
        return revealed;
    }

    public void reveal() {
        revealed = true;
    }

    /** 정렬 규칙: 숫자가 작은 것이 왼쪽, 숫자가 같으면 검정이 왼쪽. */
    @Override
    public int compareTo(Tile o) {
        if (number != o.number) return Integer.compare(number, o.number);
        return color.compareTo(o.color);
    }

    /** 프로토콜의 타일 표기. 예: B5, W11*, B?, 조커는 BJ, WJ*. */
    public String code(boolean knowNumber) {
        StringBuilder sb = new StringBuilder(4).append(color.code);
        String face = isJoker() ? "J" : String.valueOf(number);
        if (revealed) {
            sb.append(face).append('*');
        } else if (knowNumber) {
            sb.append(face);
        } else {
            sb.append('?');
        }
        return sb.toString();
    }

    /** 디버그용. 숫자를 모두 드러내므로 메시지에 쓰지 않는다. */
    @Override
    public String toString() {
        return code(true);
    }
}
