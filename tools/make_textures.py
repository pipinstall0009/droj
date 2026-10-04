# -*- coding: utf-8 -*-
"""Генерирует процедурные текстуры для «ВЕДМАК 90» в assets/textures/gen/."""
import os
import math
from PIL import Image, ImageDraw

BASE = os.path.join(os.path.dirname(__file__), "..", "assets", "textures", "gen")
os.makedirs(BASE, exist_ok=True)

W, H = 160, 200


def new_canvas():
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def shade(c, f):
    return (max(0, min(255, int(c[0] * f))), max(0, min(255, int(c[1] * f))), max(0, min(255, int(c[2] * f))), c[3])


def limb(d, cx, top, bottom, w_top, w_bot, color):
    """Конечность с суставом: два сужающихся сегмента."""
    mid = (top + bottom) // 2
    d.polygon([(cx - w_top, top), (cx + w_top, top), (cx + w_bot + 2, mid), (cx - w_bot - 2, mid)], fill=color)
    d.ellipse([cx - w_bot - 3, mid - w_bot - 3, cx + w_bot + 3, mid + w_bot + 3], fill=shade(color, 0.85))
    d.polygon([(cx - w_bot - 2, mid), (cx + w_bot + 2, mid), (cx + w_top - 4, bottom), (cx - w_top + 4, bottom)], fill=shade(color, 1.08))
    d.ellipse([cx - w_top - 1, bottom - w_top, cx + w_top + 1, bottom + w_top], fill=shade(color, 0.8))


def save(img, name):
    img.save(os.path.join(BASE, name))
    print("gen:", name)


# ---------------------------------------------------------------- игрок
def make_player():
    img, d = new_canvas()
    skin = (224, 178, 138, 255)
    coat = (52, 54, 60, 255)
    pants = (40, 40, 46, 255)
    # ноги
    limb(d, 66, 122, 184, 9, 7, pants)
    limb(d, 96, 122, 184, 9, 7, pants)
    # ботинки
    d.polygon([(52, 182), (82, 182), (84, 196), (46, 196)], fill=(25, 25, 28, 255))
    d.polygon([(84, 182), (112, 182), (118, 196), (82, 196)], fill=(28, 28, 32, 255))
    # пальто (торс)
    d.polygon([(50, 52), (110, 52), (116, 128), (44, 128)], fill=coat)
    d.polygon([(54, 52), (74, 52), (66, 128), (46, 128)], fill=shade(coat, 1.18))  # лацкан
    d.line([(80, 56), (80, 126)], fill=shade(coat, 0.7), width=3)  # застёжка
    # ремень
    d.rectangle([(45, 112), (115, 120)], fill=(30, 24, 20, 255))
    d.rectangle([(76, 111), (86, 121)], fill=(170, 150, 80, 255))
    # руки
    limb(d, 40, 58, 118, 8, 6, coat)
    limb(d, 120, 58, 118, 8, 6, coat)
    d.ellipse([32, 116, 48, 132], fill=skin)   # кисти
    d.ellipse([112, 116, 128, 132], fill=skin)
    # шея
    d.rectangle([(72, 40), (88, 56)], fill=shade(skin, 0.85))
    # голова
    d.ellipse([54, 4, 106, 52], fill=skin)
    d.polygon([(60, 30), (100, 30), (96, 44), (64, 44)], fill=shade(skin, 0.55))  # щетина
    # волосы
    d.pieslice([52, 2, 108, 46], 180, 360, fill=(46, 34, 26, 255))
    d.rectangle([52, 22, 60, 34], fill=(46, 34, 26, 255))
    d.rectangle([100, 22, 108, 34], fill=(46, 34, 26, 255))
    # глаза
    d.ellipse([66, 24, 74, 31], fill=(250, 250, 250, 255))
    d.ellipse([86, 24, 94, 31], fill=(250, 250, 250, 255))
    d.ellipse([69, 26, 73, 30], fill=(40, 30, 25, 255))
    d.ellipse([89, 26, 93, 30], fill=(40, 30, 25, 255))
    d.line([(64, 21), (76, 22)], fill=(46, 34, 26, 255), width=2)  # брови
    d.line([(84, 22), (96, 21)], fill=(46, 34, 26, 255), width=2)
    save(img, "player.png")


# ---------------------------------------------------------------- нож
def make_knife():
    img = Image.new("RGBA", (90, 30), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(18, 12), (62, 4), (78, 11), (62, 16), (18, 17)], fill=(205, 212, 222, 255))  # клинок
    d.polygon([(20, 12), (62, 6), (76, 11), (62, 10), (20, 13)], fill=(240, 245, 252, 255))  # блик
    d.rectangle([(6, 9), (20, 20)], fill=(60, 42, 28, 255))  # рукоять
    d.line([(8, 12), (18, 12)], fill=(90, 66, 44, 255), width=2)
    save(img, "knife.png")


# ---------------------------------------------------------------- ведьмак
def make_ghoul():
    img, d = new_canvas()
    body = (84, 96, 68, 255)
    # ноги
    limb(d, 64, 126, 186, 10, 7, shade(body, 0.8))
    limb(d, 98, 126, 186, 10, 7, shade(body, 0.8))
    # стопа
    d.polygon([(46, 184), (80, 184), (76, 196), (42, 196)], fill=shade(body, 0.6))
    d.polygon([(86, 184), (118, 184), (124, 196), (84, 196)], fill=shade(body, 0.6))
    # туловище сутулое
    d.polygon([(48, 46), (112, 52), (118, 130), (42, 130)], fill=body)
    d.polygon([(52, 60), (108, 66), (104, 122), (56, 122)], fill=shade(body, 0.75))  # впадина
    # рёбра
    for i in range(4):
        y = 74 + i * 11
        d.line([(60, y), (100, y + 3)], fill=shade(body, 1.25), width=2)
    # руки длинные, свисают
    limb(d, 36, 54, 132, 9, 6, body)
    limb(d, 126, 58, 128, 9, 6, body)
    # когтистые кисти
    for cx, cy in [(36, 136), (126, 132)]:
        d.ellipse([cx - 8, cy - 8, cx + 8, cy + 8], fill=shade(body, 1.15))
        for k in range(3):
            ox = -6 + k * 6
            d.polygon([(cx + ox, cy + 4), (cx + ox + 3, cy + 18), (cx + ox - 2, cy + 16)], fill=(210, 200, 160, 255))
    # шея
    d.polygon([(70, 34), (90, 36), (88, 52), (72, 52)], fill=shade(body, 0.9))
    # голова скошенная
    d.polygon([(52, 24), (74, 2), (108, 12), (110, 38), (86, 48), (58, 42)], fill=shade(body, 1.05))
    # пасть
    d.polygon([(64, 32), (100, 36), (96, 44), (66, 40)], fill=(20, 16, 14, 255))
    for t in range(5):
        tx = 68 + t * 7
        d.polygon([(tx, 33), (tx + 4, 34), (tx + 2, 39)], fill=(220, 210, 170, 255))
    # глаза светящиеся
    d.ellipse([66, 18, 78, 28], fill=(240, 236, 210, 255))
    d.ellipse([90, 20, 102, 30], fill=(240, 236, 210, 255))
    d.ellipse([70, 21, 75, 26], fill=(120, 30, 25, 255))
    d.ellipse([94, 23, 99, 28], fill=(120, 30, 25, 255))
    # ухи
    d.polygon([(52, 14), (36, 2), (54, 6)], fill=shade(body, 0.9))
    d.polygon([(108, 10), (126, 0), (112, 20)], fill=shade(body, 0.9))
    save(img, "ghoul.png")


# ---------------------------------------------------------------- коготь
def make_claw():
    img = Image.new("RGBA", (60, 60), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([16, 16, 44, 44], fill=(90, 100, 72, 255))
    for k in range(3):
        ang = math.radians(-30 + k * 45)
        x1, y1 = 30 + math.cos(ang) * 12, 30 + math.sin(ang) * 12
        x2, y2 = 30 + math.cos(ang) * 28, 30 + math.sin(ang) * 28
        d.polygon([(x1 - 3, y1), (x2, y2), (x1 + 3, y1)], fill=(215, 205, 165, 255))
    save(img, "claw.png")


# ---------------------------------------------------------------- торговка
def make_trader():
    img, d = new_canvas()
    skin = (228, 184, 146, 255)
    dress = (120, 66, 52, 255)
    # юбка
    d.polygon([(48, 88), (112, 88), (124, 188), (36, 188)], fill=dress)
    d.polygon([(48, 88), (80, 88), (74, 188), (36, 188)], fill=shade(dress, 1.15))
    d.ellipse([40, 184, 68, 196], fill=(45, 35, 30, 255))  # башмаки
    d.ellipse([94, 184, 122, 196], fill=(45, 35, 30, 255))
    # лиф
    d.polygon([(56, 50), (104, 50), (112, 92), (48, 92)], fill=shade(dress, 0.8))
    # фартук
    d.polygon([(64, 70), (96, 70), (102, 150), (58, 150)], fill=(200, 190, 165, 255))
    # руки в платочке
    limb(d, 44, 56, 110, 8, 6, shade(dress, 0.9))
    limb(d, 116, 56, 110, 8, 6, shade(dress, 0.9))
    d.ellipse([36, 108, 52, 124], fill=skin)
    d.ellipse([108, 108, 124, 124], fill=skin)
    # голова
    d.ellipse([58, 6, 102, 52], fill=skin)
    d.ellipse([68, 24, 76, 31], fill=(250, 250, 250, 255))
    d.ellipse([86, 24, 94, 31], fill=(250, 250, 250, 255))
    d.ellipse([70, 26, 74, 30], fill=(60, 45, 30, 255))
    d.ellipse([88, 26, 92, 30], fill=(60, 45, 30, 255))
    d.arc([70, 34, 90, 44], 10, 170, fill=(150, 70, 60, 255), width=2)  # улыбка
    # платок
    d.pieslice([54, 0, 106, 40], 180, 360, fill=(150, 90, 70, 255))
    d.polygon([(54, 20), (44, 44), (56, 34)], fill=(150, 90, 70, 255))
    d.polygon([(106, 20), (116, 44), (104, 34)], fill=(150, 90, 70, 255))
    save(img, "trader.png")


# ---------------------------------------------------------------- монеты
def make_coin():
    img = Image.new("RGBA", (44, 44), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([4, 4, 40, 40], fill=(180, 140, 50, 255))
    d.ellipse([8, 8, 36, 36], fill=(230, 190, 80, 255))
    d.ellipse([14, 14, 30, 30], fill=(190, 150, 60, 255))
    d.line([(22, 16), (22, 28)], fill=(120, 90, 30, 255), width=3)
    d.line([(17, 20), (27, 20)], fill=(120, 90, 30, 255), width=2)
    save(img, "coin.png")


# ---------------------------------------------------------------- гильза-патрон
def make_cartridge():
    img = Image.new("RGBA", (28, 64), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(8, 6), (20, 6), (22, 16), (6, 16)], fill=(200, 160, 70, 255))  # пуля
    d.rectangle([(5, 16), (23, 54)], fill=(170, 130, 55, 255))  # гильза
    d.rectangle([(4, 54), (24, 60)], fill=(140, 105, 45, 255))  # рант
    d.line([(8, 20), (8, 52)], fill=(215, 180, 100, 255), width=2)  # блик
    save(img, "cartridge.png")


make_player()
make_knife()
make_ghoul()
make_claw()
make_trader()
make_coin()
make_cartridge()


# ---------------------------------------------------------------- деревья
def make_tree():
    img = Image.new("RGBA", (140, 180), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # ствол
    d.polygon([(62, 178), (78, 178), (74, 96), (66, 96)], fill=(84, 62, 42, 255))
    d.polygon([(62, 178), (68, 178), (67, 96), (66, 96)], fill=(60, 44, 30, 255))
    # ветки
    d.line([(70, 110), (46, 88)], fill=(84, 62, 42, 255), width=5)
    d.line([(70, 122), (98, 98)], fill=(84, 62, 42, 255), width=5)
    # крона
    for cx, cy, r, c in [(44, 84, 26, (58, 92, 48, 255)), (98, 92, 24, (66, 102, 52, 255)),
                         (70, 62, 32, (74, 112, 58, 255)), (52, 58, 22, (88, 126, 66, 255)),
                         (92, 66, 20, (52, 84, 44, 255)), (70, 40, 20, (96, 134, 72, 255))]:
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=c)
    save(img, "tree.png")


def make_moon():
    img = Image.new("RGBA", (120, 120), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([10, 10, 110, 110], fill=(210, 216, 235, 60))
    d.ellipse([22, 22, 98, 98], fill=(226, 230, 244, 255))
    for cx, cy, r in [(48, 50, 9), (70, 66, 6), (58, 78, 5), (76, 44, 4)]:
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(196, 202, 222, 255))
    save(img, "moon.png")


def make_star():
    img = Image.new("RGBA", (24, 24), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.polygon([(12, 2), (14, 10), (22, 12), (14, 14), (12, 22), (10, 14), (2, 12), (10, 10)], fill=(225, 230, 250, 255))
    save(img, "star.png")


def make_lamp():
    img = Image.new("RGBA", (60, 220), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # столб
    d.rectangle([(26, 40), (34, 216)], fill=(40, 40, 44, 255))
    d.polygon([(18, 216), (42, 216), (46, 220), (14, 220)], fill=(30, 30, 34, 255))
    # кронштейн и лампа
    d.line([(30, 44), (44, 30)], fill=(40, 40, 44, 255), width=5)
    d.polygon([(36, 26), (52, 26), (48, 16), (40, 16)], fill=(50, 50, 56, 255))
    d.ellipse([36, 24, 52, 40], fill=(250, 226, 140, 255))
    d.ellipse([30, 18, 58, 46], fill=(250, 226, 140, 40))
    save(img, "lamp.png")


# ---------------------------------------------------------------- вызов процедурных текстур
make_tree()
make_moon()
make_star()
make_lamp()
print("done")
