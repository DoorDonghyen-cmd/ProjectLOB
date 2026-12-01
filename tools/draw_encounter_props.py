"""조우 소품 7점 (2026-11-30, 아트 마감 4번 '조우 7종이 같은 배경·같은 자세다', 사용자 "다음 작업 진행해 줘").

One prop per encounter scene, standing on the corridor floor between the hero and the story panel
(samples/event_review/preview.gd). Hand-placed pixels from boxes, rivets and lines, no generation; one
prop pixel is drawn at the hero's apparent pixel size. Palette: the corridors' cold iron and the
warm lamp/brass accents the hero and the 정비 places already use.

  python tools/draw_encounter_props.py [out_dir]
  python tools/draw_encounter_props.py --sheet <png> [backdrop.png]
"""
from pathlib import Path
import hashlib
import json
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "새-게임-프로젝트/assets/art/encounter_props_20261130"

P = {
    "O": "121517", "k": "0c0e10", "d": "222a2e", "m": "333d42", "l": "4b575b", "h": "6a7673", "H": "8a948e",
    "r": "4e2f22", "R": "7a4a2e", "w": "3e3024", "W": "5c4834", "V": "755c40",
    "p": "8e846e", "q": "b4aa90", "s": "84382a", "S": "b0503a",
    "b": "7a5e34", "B": "a8864a", "a": "d89a40", "g": "e9c27f", "t": "4f9890", "T": "7cc4b8",
}


def c(key):
    h = P[key]
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


class Pix:
    def __init__(self, w, h):
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def rect(self, x, y, w, h, key):
        if w > 0 and h > 0:
            self.d.rectangle([x, y, x + w - 1, y + h - 1], fill=c(key))

    def px(self, x, y, key):
        if 0 <= x < self.img.width and 0 <= y < self.img.height:
            self.img.putpixel((x, y), c(key))

    def box(self, x, y, w, h, fill, light, dark, outline="O"):
        """Outlined block lit from the upper left, like the corridor art."""
        self.rect(x, y, w, h, outline)
        self.rect(x + 1, y + 1, w - 2, h - 2, fill)
        self.rect(x + 1, y + 1, w - 2, 1, light)
        self.rect(x + 1, y + 1, 1, h - 2, light)
        self.rect(x + w - 2, y + 2, 1, h - 3, dark)
        self.rect(x + 2, y + h - 2, w - 3, 1, dark)

    def disc(self, cx, cy, r, key):
        self.d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c(key))

    def wheel(self, cx, cy, r):
        self.disc(cx, cy, r, "O")
        self.disc(cx, cy, r - 1, "d")
        self.disc(cx, cy, r - 2, "m")
        self.px(cx - 1, cy - 2, "h")
        self.rect(cx - 1, cy - 1, 2, 2, "h")


def siphon():
    """문 너머의 발소리: a shut ration door, lamplight leaking under it."""
    p = Pix(32, 46)
    p.box(0, 0, 4, 46, "l", "h", "d")
    p.box(28, 0, 4, 46, "l", "h", "d")
    p.box(0, 0, 32, 5, "l", "h", "d")
    p.box(10, 1, 12, 3, "b", "B", "b")
    for x in (12, 14, 17, 19):
        p.px(x, 2, "O")
    p.box(4, 5, 24, 39, "m", "l", "d")
    for y in (12, 24, 36):
        p.rect(5, y, 22, 2, "l")
        p.rect(5, y + 2, 22, 1, "O")
        p.px(6, y, "H"); p.px(25, y, "H")
    p.box(10, 16, 12, 4, "k", "k", "k")
    p.rect(11, 17, 10, 1, "d")
    p.box(22, 27, 4, 5, "b", "B", "b")
    p.rect(4, 44, 24, 1, "a")
    p.rect(6, 44, 20, 1, "g")
    p.rect(2, 45, 28, 1, "O")
    return p.img


def archive():
    """봉인된 유실물: a supply locker with a paper seal and a red stamp across the lid."""
    p = Pix(30, 26)
    p.box(1, 8, 28, 18, "m", "l", "d")
    p.box(0, 3, 30, 7, "l", "h", "m")
    for x in (3, 26):
        p.rect(x, 11, 1, 12, "O")
    for x, y in ((3, 6), (26, 6), (4, 13), (25, 13), (4, 21), (25, 21)):
        p.px(x, y, "H")
    p.box(12, 1, 6, 22, "p", "q", "p")
    p.disc(15, 9, 3, "s")
    p.px(14, 8, "S"); p.px(15, 8, "S")
    p.box(13, 16, 4, 5, "b", "B", "b")
    p.px(14, 14, "B"); p.px(15, 14, "B"); p.px(13, 15, "B"); p.px(16, 15, "B")
    p.rect(6, 15, 4, 1, "q"); p.rect(6, 17, 3, 1, "q")
    p.rect(20, 15, 4, 1, "q"); p.rect(21, 17, 3, 1, "q")
    return p.img


def salvage():
    """멈춘 보급 수레: a flatbed cart with an ammo crate, a scrap of iron jammed under a wheel."""
    p = Pix(46, 26)
    p.box(0, 2, 3, 13, "l", "h", "d")
    p.rect(0, 2, 6, 2, "O"); p.rect(1, 2, 4, 1, "h")
    p.box(2, 12, 42, 5, "W", "V", "w")
    for x in range(8, 40, 8):
        p.rect(x, 13, 1, 3, "w")
    p.box(15, 3, 21, 10, "m", "l", "d")
    p.rect(16, 6, 19, 2, "b"); p.rect(16, 6, 19, 1, "B")
    for x in (15, 34):
        p.box(x, 3, 2, 10, "b", "B", "b", "O")
    p.rect(22, 9, 7, 1, "q")
    p.rect(8, 17, 4, 2, "O"); p.rect(34, 17, 4, 2, "O")
    p.wheel(10, 21, 4)
    p.wheel(36, 21, 4)
    p.rect(39, 22, 2, 1, "h"); p.rect(40, 23, 4, 1, "l"); p.rect(41, 24, 5, 1, "H"); p.rect(39, 25, 7, 1, "O")
    return p.img


def lift():
    """멈춘 화물 승강기: a cage caught between floors, a ration crate slipping out under its floor."""
    p = Pix(36, 56)
    p.box(0, 0, 3, 56, "l", "h", "d")
    p.box(33, 0, 3, 56, "l", "h", "d")
    p.box(0, 0, 36, 4, "l", "h", "d")
    p.disc(17, 5, 3, "O"); p.disc(17, 5, 2, "h"); p.px(17, 5, "O")
    p.rect(17, 8, 1, 12, "O")
    p.rect(18, 8, 1, 12, "d")
    p.box(3, 19, 30, 3, "l", "h", "d")
    for x in range(5, 32, 4):
        p.rect(x, 22, 1, 15, "d")
        p.px(x, 22, "l")
    p.rect(4, 22, 28, 15, "k") if False else None
    p.box(3, 36, 30, 4, "l", "h", "d")
    for x in range(4, 32, 4):
        p.rect(x, 38, 2, 1, "a")
    p.box(8, 28, 10, 8, "W", "V", "w")
    p.rect(9, 31, 8, 1, "b")
    # The crate through the broken floor: tipped, half below the car.
    for i, (x, y) in enumerate(((22, 40), (23, 41), (24, 42))):
        pass
    p.box(21, 39, 11, 9, "W", "V", "w")
    p.rect(22, 43, 9, 1, "b")
    p.px(30, 47, "O"); p.px(21, 47, "O")
    p.rect(3, 55, 30, 1, "O")
    return p.img


def repair():
    """불 꺼진 수리소: a workbench with a vise, a prosthetic leg and a rifle, the lamp unlit."""
    p = Pix(44, 34)
    p.rect(22, 0, 1, 4, "O")
    p.box(17, 3, 11, 4, "d", "m", "O")
    p.rect(19, 7, 7, 1, "O")
    p.rect(20, 7, 5, 1, "m")
    p.box(0, 15, 44, 4, "W", "V", "w")
    p.box(2, 18, 3, 16, "w", "W", "O")
    p.box(39, 18, 3, 16, "w", "W", "O")
    p.box(4, 26, 36, 2, "w", "W", "O")
    p.box(3, 10, 7, 5, "l", "h", "d")
    p.rect(5, 8, 3, 2, "l"); p.rect(4, 8, 5, 1, "O")
    # Prosthetic leg: brass shin, a knee joint, a foot plate.
    p.box(12, 11, 11, 3, "b", "B", "b")
    p.disc(23, 12, 2, "O"); p.disc(23, 12, 1, "h")
    p.box(11, 10, 3, 5, "l", "h", "d")
    # A rifle laid across the bench.
    p.rect(26, 12, 15, 2, "O"); p.rect(27, 12, 13, 1, "m")
    p.rect(26, 13, 5, 2, "w"); p.rect(36, 11, 2, 1, "l")
    p.box(10, 22, 6, 4, "m", "l", "d")
    p.box(28, 23, 8, 3, "R", "R", "r")
    return p.img


def memorial():
    """이름이 적힌 벽: a slab scratched with names, a candle and coins left at its foot."""
    p = Pix(38, 46)
    p.box(0, 0, 38, 41, "m", "l", "d")
    p.box(12, 2, 14, 4, "b", "B", "b")
    widths = [22, 26, 18, 24, 20, 27, 16, 23, 25, 19, 22]
    for i, w in enumerate(widths):
        y = 9 + i * 3
        x = 4 + (i * 5) % 6
        p.rect(x, y, min(w, 33 - x), 1, "p")
        for gap in range(x + 5, x + w - 2, 7):
            p.px(gap, y, "m")
    p.rect(6, 15, 14, 1, "s")
    p.rect(9, 27, 12, 1, "s")
    p.rect(0, 41, 38, 1, "O")
    p.rect(8, 40, 3, 4, "q"); p.rect(8, 44, 3, 1, "O")
    p.px(9, 39, "g"); p.px(9, 38, "a")
    for x in (22, 25, 27):
        p.rect(x, 43, 2, 1, "B"); p.rect(x, 44, 2, 1, "b")
    p.rect(2, 45, 34, 1, "O")
    return p.img


def wreck():
    """쓰러진 순찰 기계: a patrol machine on its side, its magazine half out, one lamp blinking."""
    p = Pix(56, 30)
    # One leg still in the air, the other folded on the floor.
    p.box(9, 0, 4, 12, "l", "h", "d")
    p.rect(6, 0, 10, 2, "O"); p.rect(7, 0, 8, 1, "m"); p.px(6, 2, "O"); p.px(15, 2, "O")
    p.disc(11, 12, 3, "O"); p.disc(11, 12, 2, "h"); p.px(11, 12, "d")
    # Capsule hull.
    for r, key in ((8, "O"), (7, "m")):
        p.disc(12, 17, r, key); p.disc(38, 17, r, key)
        p.rect(12, 17 - r, 27, 2 * r + 1, key)
    p.rect(8, 11, 32, 1, "l"); p.rect(10, 10, 28, 1, "h")
    p.rect(8, 22, 34, 1, "d"); p.rect(10, 23, 30, 1, "d")
    for x in (19, 27, 35):
        p.rect(x, 11, 1, 12, "d"); p.px(x + 1, 12, "H")
    # Sensor head with a dim lens and the slow amber lamp.
    p.disc(48, 15, 7, "O"); p.disc(48, 15, 6, "d"); p.disc(47, 14, 5, "m")
    p.disc(48, 15, 3, "O"); p.disc(48, 15, 2, "k")
    p.px(48, 15, "a"); p.px(47, 14, "g")
    p.rect(42, 13, 2, 5, "O")
    # The magazine drawer, half out, rounds showing.
    p.box(18, 22, 14, 7, "b", "B", "b")
    for x in (20, 23, 26, 29):
        p.rect(x, 24, 2, 3, "B"); p.px(x, 23, "q")
    p.box(36, 24, 14, 4, "l", "h", "d")
    p.rect(2, 29, 52, 1, "O")
    return p.img


def weather(img, seed):
    """Grime, wear and a little rust on the flat faces, so the props carry the corridors' texture."""
    import random
    rnd = random.Random(seed)
    px = img.load()
    out = img.copy()
    q = out.load()
    dark = c("O")[:3]
    for y in range(img.height):
        for x in range(img.width):
            r, g, b, a = px[x, y]
            if not a or (r, g, b) == dark or (r, g, b) in (c("g")[:3], c("a")[:3], c("k")[:3]):
                continue
            roll = rnd.random()
            low = y > img.height * 0.6
            if roll < 0.14:
                q[x, y] = (int(r * 0.82), int(g * 0.82), int(b * 0.82), a)
            elif roll < 0.19:
                q[x, y] = (min(255, int(r * 1.12)), min(255, int(g * 1.12)), min(255, int(b * 1.12)), a)
            elif low and roll < 0.27 and b > r:
                q[x, y] = (int(r * 0.6 + 0x6a * 0.4), int(g * 0.6 + 0x3e * 0.4), int(b * 0.6 + 0x28 * 0.4), a)
    return out


DRAW = {"siphon": siphon, "archive": archive, "salvage": salvage, "lift": lift,
        "repair": repair, "memorial": memorial, "wreck": wreck}
NAMES = {"siphon": "문 너머의 발소리", "archive": "봉인된 유실물", "salvage": "멈춘 보급 수레", "lift": "멈춘 화물 승강기",
         "repair": "불 꺼진 수리소", "memorial": "이름이 적힌 벽", "wreck": "쓰러진 순찰 기계"}


def write(out):
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    for key, fn in DRAW.items():
        img = weather(fn(), key)
        path = out / f"{key}.png"
        img.save(path)
        rows.append({"id": key, "scene": NAMES[key], "file": path.relative_to(ROOT).as_posix() if path.is_relative_to(ROOT) else str(path),
                     "size": list(img.size), "tool": "tools/draw_encounter_props.py (hand-placed pixels, no generation)",
                     "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    (out / "props.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    print("wrote", len(rows), "props to", out)


def sheet(target, backdrop=None):
    font = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 14)
    unit = 6
    cols = 4
    board = Image.new("RGB", (cols * 330, 2 * 400), "#101314")
    d = ImageDraw.Draw(board)
    bg = Image.open(backdrop).convert("RGB") if backdrop else None
    for i, (key, fn) in enumerate(DRAW.items()):
        x, y = i % cols * 330, i // cols * 400
        if bg is not None:
            crop = bg.crop((560, 420, 560 + 320, 420 + 380))
            board.paste(crop, (x, y + 10))
        img = weather(fn(), key)
        big = img.resize((img.width * unit, img.height * unit), Image.NEAREST)
        board.paste(big, (x + 160 - big.width // 2, y + 10 + 340 - big.height), big)
        d.text((x + 8, y + 360), NAMES[key], font=font, fill="#ddd2b8")
    board.save(target)
    print(target)


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--sheet":
        sheet(Path(sys.argv[2]), Path(sys.argv[3]) if len(sys.argv) > 3 else None)
    else:
        write(Path(sys.argv[1]) if len(sys.argv) > 1 else OUT)
