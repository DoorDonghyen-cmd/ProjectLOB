"""탄환 v3 카드 원화 (2026-11-30, 아트 마감 3번 '장약과 탄두가 그림으로 구분되지 않는다', 사용자 "1번부터 진행해 줘").

Hand-placed pixels, no generation: 장약 share one form — a tied powder bag, not a cartridge — and differ
by the cord colour (the card's family colour, muted) and the stencil on the label. 희귀 장약 wear brass
cord and band; 희귀 탄두 are cartridges with brass casings. Palette from ammo_parts_style_20261122.

  python tools/draw_v3_card_art.py [out_dir]     # default: the game folder
  python tools/draw_v3_card_art.py --sheet <png>  # enlarged comparison with the art they replace
"""
from pathlib import Path
import hashlib
import json
import sys
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "새-게임-프로젝트"
OUT = GAME / "assets/art/ammo_parts_style_20261122"

BASE = {
    "K": "282620", "D": "3a3428", "S": "4e4230",
    "c": "5c5240", "C": "766a54", "L": "8c8068", "H": "a29478",
    "W": "b2a68e", "w": "948a74",
    "B": "605040", "b": "907050", "y": "b09060", "Y": "c8a878",
    "R": "6e3a30", "r": "8c4a38", "o": "a86048",
    "I": "4a4a48", "i": "6e6c68", "j": "9a968e",
}
## Card family colours (special_round_face.gd FAMILY), muted into the cord and the stencil.
FAMILY = {"amp": "c07ee0", "twin": "f0c050", "brake": "7aa8ff", "jam": "d65f5f", "mark": "d65f5f", "echo": "d9b45a"}


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def luma(h):
    r, g, b = rgb(h)
    return 0.299 * r + 0.587 * g + 0.114 * b


def mix(a, b, t):
    a, b = rgb(a), rgb(b)
    return "%02x%02x%02x" % tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


BAG_CARD = [
    "..............",
    "..............",
    "..............",
    "....K.KK.K....",
    "...KHKLcKcK...",
    "...KHLLCCcK...",
    "....KLCCcK....",
    ".....KFFK.....",
    "....KfFyfK....",
    "...KHLCCccK...",
    "..KHLCCCCccK..",
    ".KHLCCCCCCccK.",
    ".KHLWWWWWwccK.",
    ".KHLW1234wccK.",
    ".KHLW5678wccK.",
    ".KHLW90pqwccK.",
    ".KHLWstuvwccK.",
    ".KHLwwwwwwccK.",
    ".KHLCCCCCCccK.",
    ".KHLCCCcCCccK.",
    ".KSSSSSSSSSSK.",
    ".KHLCCCCCCccK.",
    ".KLCCCCCCcccK.",
    ".KLCCCCCCcccK.",
    "..KKLCCCcKK...",
    "....KKKKK.....",
    "..............",
    "..............",
]
BAG_SMALL = [
    "............",
    "............",
    "............",
    "...K.KK.K...",
    "..KHKLcKcK..",
    "..KHLCCccK..",
    "...KLCcK....",
    "....KFFK....",
    "...KfFyfK...",
    "..KHLCCccK..",
    ".KHLCCCCccK.",
    ".KHWWWWWwcK.",
    ".KHW1234wcK.",
    ".KHW5678wcK.",
    ".KHW90pqwcK.",
    ".KHWstuvwcK.",
    ".KHwwwwwwcK.",
    ".KHLCCCCccK.",
    ".KSSSSSSSSK.",
    ".KLCCCCCccK.",
    ".KLCCCCCccK.",
    "..KKLCCcKK..",
    "....KKKK....",
    "............",
]
## 4×4 stencils, read row by row into the 1..g cells. "e" = family ink.
STENCIL = {
    "amp": [".ee.", "eeee", ".ee.", ".ee."],      # up: the next round hits harder
    "twin": ["e..e", "e..e", "e..e", "e..e"],     # two strokes: hits twice
    "brake": ["eeee", "eee.", "ee..", "e..."],    # a falling gauge: slows
    "jam": ["e..e", ".ee.", ".ee.", "e..e"],      # a cross: blocks
    "mark": [".ee.", "e..e", "e..e", ".ee."],     # a ring: the target
    "echo": ["e.e.", ".e.e", ".e.e", "e.e."],     # two chevrons: fires again
}
CELLS = "1234567890pqstuv"

## 희귀 탄두: brass casings. 기폭 = a squat red shell with a striker pin; 추격 = a slim steel dart with fins.
DETONATE_CARD = [
    "..............",
    "..............",
    "......KK......",
    "......jK......",
    ".....KjiK.....",
    "....KKyBKK....",
    "...KorrrRRK...",
    "..KorrrrrRRK..",
    "..KrrrrrrRRK..",
    "..KrrrrrRRRK..",
    "...KRRRRRRK...",
    "...KKKKKKKK...",
    "...KYyyybBK...",
    "...KybbbbBK...",
    "...KybbbBBK...",
    "...KybbbbBK...",
    "...KybbbBBK...",
    "...KBBBBBBK...",
    "...KYyyybBK...",
    "...KybbbbBK...",
    "...KybbbBBK...",
    "...KybbbbBK...",
    "..KKKKKKKKKK..",
    "..KYyyyybbBK..",
    "..KKKKKKKKKK..",
    "..............",
    "..............",
    "..............",
]
DETONATE_SMALL = [
    "............",
    "............",
    ".....KK.....",
    ".....jK.....",
    "....KyBK....",
    "...KorrRK...",
    "..KorrrrRK..",
    "..KrrrrRRK..",
    "...KRRRRK...",
    "..KKKKKKKK..",
    "..KYyyybBK..",
    "..KybbbbBK..",
    "..KybbbBBK..",
    "..KBBBBBBK..",
    "..KYyyybBK..",
    "..KybbbbBK..",
    "..KybbbBBK..",
    ".KKKKKKKKKK.",
    ".KYyyyybbBK.",
    ".KKKKKKKKKK.",
    "............",
    "............",
    "............",
    "............",
]
CHASE_CARD = [
    "..............",
    "..............",
    "......KK......",
    "......jK......",
    ".....KjiK.....",
    ".....KjiK.....",
    ".....KjiK.....",
    "....KjjiIK....",
    "....KjiiIK....",
    "...KiKjiKIK...",
    "..KiiKjiKIIK..",
    "..KKKKKKKKKK..",
    "...KYyyybBK...",
    "...KybbbbBK...",
    "...KybbbBBK...",
    "...KybbbbBK...",
    "...KybbbBBK...",
    "...KBBBBBBK...",
    "...KYyyybBK...",
    "...KybbbbBK...",
    "...KybbbBBK...",
    "...KybbbbBK...",
    "..KKKKKKKKKK..",
    "..KYyyyybbBK..",
    "..KKKKKKKKKK..",
    "..............",
    "..............",
    "..............",
]
CHASE_SMALL = [
    "............",
    "............",
    ".....KK.....",
    ".....jK.....",
    "....KjiK....",
    "....KjiK....",
    "...KjjiIK...",
    "..KiKjiKIK..",
    ".KiiKjiKIIK.",
    ".KKKKKKKKKK.",
    "..KYyyybBK..",
    "..KybbbbBK..",
    "..KybbbBBK..",
    "..KBBBBBBK..",
    "..KYyyybBK..",
    "..KybbbbBK..",
    "..KybbbBBK..",
    ".KKKKKKKKKK.",
    ".KYyyyybbBK.",
    ".KKKKKKKKKK.",
    "............",
    "............",
    "............",
    "............",
]


def paint(rows, palette):
    h, w = len(rows), len(rows[0])
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        assert len(row) == w, (y, row)
        for x, ch in enumerate(row):
            if ch != ".":
                img.putpixel((x, y), rgb(palette[ch]) + (255,))
    return img


def bag(rows, family, rare=False):
    # The stencil ink keeps its family hue but is darkened until it reads on the pale label
    # (luma ≤ 110; 연타's yellow and 연발's brass were lost at 0.25).
    t = 0.25
    while luma(mix(FAMILY[family], "282620", t)) > 110:
        t += 0.05
    ink = mix(FAMILY[family], "282620", t)
    palette = dict(BASE)
    if rare:
        palette.update({"F": BASE["y"], "f": BASE["b"], "S": BASE["b"]})
    else:
        palette.update({"F": mix(FAMILY[family], "5a5040", 0.35), "f": mix(FAMILY[family], "3a3428", 0.6)})
    stencil = "".join(STENCIL[family])
    out = []
    for row in rows:
        line = ""
        for ch in row:
            if ch in CELLS:
                line += "e" if stencil[CELLS.index(ch)] == "e" else "W"
            else:
                line += ch
        out.append(line)
    palette["e"] = ink
    img = paint(out, palette)
    if rare:
        # A brass band under the tie and a brass label rim mark the rare bag (파츠 에픽의 황동).
        px = img.load()
        for y in range(img.height):
            for x in range(img.width):
                if out[y][x] in "Ww" and (y == min(i for i, r in enumerate(out) if "W" in r) ):
                    px[x, y] = rgb(BASE["y"]) + (255,)
    return img


def echo(rows):
    """연발: the bag and its dark twin just behind, up and to the right — the round fires again."""
    front = bag(rows, "echo", True)
    w, h = front.size
    back = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y in range(h):
        for x in range(w):
            p = front.getpixel((x, y))
            if p[3]:
                q = rgb(BASE["K"]) if sum(p[:3]) / 3 < 50 else rgb(BASE["S"])
                back.putpixel((x, y), q + (255,))
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    canvas.alpha_composite(back, (1, -1))
    canvas.alpha_composite(front, (-1, 1))
    return canvas


def build():
    art = {}
    for family, key in [("amp", "v3_amp"), ("twin", "v3_twin"), ("brake", "v3_brake"), ("jam", "v3_jam")]:
        art[key + "_card"] = bag(BAG_CARD, family)
        art[key + "_small"] = bag(BAG_SMALL, family)
    art["v3_mark_card"] = bag(BAG_CARD, "mark", True)
    art["v3_mark_small"] = bag(BAG_SMALL, "mark", True)
    art["v3_echo_card"] = echo(BAG_CARD)
    art["v3_echo_small"] = echo(BAG_SMALL)
    art["v3_detonate_card"] = paint(DETONATE_CARD, BASE)
    art["v3_detonate_small"] = paint(DETONATE_SMALL, BASE)
    art["v3_chase_card"] = paint(CHASE_CARD, BASE)
    art["v3_chase_small"] = paint(CHASE_SMALL, BASE)
    return art


## Card → (new art, the art it borrowed before).
CARDS = [
    ("증폭", "v3_amp", "charge"), ("연타", "v3_twin", "precise"), ("감속", "v3_brake", "cool"),
    ("차단", "v3_jam", "disrupt"), ("연발", "v3_echo", "sequence"), ("표식", "v3_mark", "charge_hot"),
    ("기폭", "v3_detonate", "detonate"), ("추격", "v3_chase", "chase"),
]
## Unchanged 탄두 shown beside them for the family read.
WARHEADS = [("관통", "pierce"), ("전격", "arc"), ("소이", "bore"), ("충격", "push")]


def sheet(target):
    art = build()
    font = ImageFont.truetype("C:/Windows/Fonts/malgun.ttf", 14)
    cols = len(CARDS)
    board = Image.new("RGB", (cols * 120, 560), "#171817")
    d = ImageDraw.Draw(board)
    def put(img, x, y, scale):
        big = img.resize((img.width * scale, img.height * scale), Image.NEAREST)
        board.paste(big, (x, y), big)
    for i, (name, new, old) in enumerate(CARDS):
        x = i * 120
        d.text((x + 10, 4), name, font=font, fill="#ddd2b8")
        put(Image.open(OUT / f"{old}_card.png").convert("RGBA"), x + 4, 26, 4)
        put(art[new + "_card"], x + 60, 26, 4)
        put(Image.open(OUT / f"{old}_small.png").convert("RGBA"), x + 10, 150, 2)
        put(art[new + "_small"], x + 66, 150, 2)
        put(art[new + "_card"], x + 40, 210, 2)
        put(art[new + "_card"], x + 52, 270, 1)
        d.text((x + 4, 290), "전 / 후", font=font, fill="#8a8270")
    # The hand as it will read: the four 탄두 next to the six 장약 and the two 희귀 탄두, at 2×.
    d.text((10, 320), "손패 판독: 탄두(기존) · 장약 · 희귀", font=font, fill="#ddd2b8")
    row = [Image.open(OUT / f"{k}_card.png").convert("RGBA") for _, k in WARHEADS] + [art[n + "_card"] for _, n, _ in CARDS]
    for i, img in enumerate(row):
        put(img, 10 + i * 40, 350, 2)
        put(img, 10 + i * 40, 420, 1)
    board.save(target)
    print(target)


def write(out):
    out.mkdir(parents=True, exist_ok=True)
    rows = []
    for key, img in build().items():
        path = out / f"{key}.png"
        img.save(path)
        rows.append({"id": key.rsplit("_", 1)[0], "kind": key.rsplit("_", 1)[1], "file": path.relative_to(ROOT).as_posix() if path.is_relative_to(ROOT) else str(path),
                     "size": list(img.size), "tool": "tools/draw_v3_card_art.py (hand-placed pixels, no generation)",
                     "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    (out / "v3_cards.json").write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n", encoding="utf8")
    print("wrote", len(rows), "textures to", out)


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--sheet":
        sheet(Path(sys.argv[2]))
    else:
        write(Path(sys.argv[1]) if len(sys.argv) > 1 else OUT)
