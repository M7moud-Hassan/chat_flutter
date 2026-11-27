# -*- coding: utf-8 -*-
"""ورقة مقارنة: كل صف = مكان أيقونة، وكل عمود = شكل مرشّح."""

import os

from PIL import Image, ImageDraw, ImageFont

FONT = r"D:\src\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf"

ROWS = [
    ("التطبيق", [0xF0339, 0xF061A, 0xF41A, 0xF1D2, 0xF3A9]),
    ("اوقات العمل", [0xF012B, 0xF339, 0xEE2D, 0xF4B1, 0xF012B]),
    ("تواصل", [0xF01F5, 0xF403, 0xF0EE, 0xF28C, 0xEF7B]),
    ("الموقع", [0xF884, 0xF193, 0xF2AC, 0xF2A9, 0xF4C6]),
    ("احكامنا", [0xF7AD, 0xF0C0, 0xF05C1, 0xEE32, 0xF1C2]),
]

CELL = 180
PAD = 18
DISC = (31, 44, 51)
BG = (17, 27, 33)


def main():
    cols = max(len(r[1]) for r in ROWS)
    w = PAD + cols * (CELL + PAD)
    h = PAD + len(ROWS) * (CELL + PAD)
    sheet = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(sheet)
    font = ImageFont.truetype(FONT, int(CELL * 0.42))

    for r, (_, codes) in enumerate(ROWS):
        for c, code in enumerate(codes):
            x = PAD + c * (CELL + PAD)
            y = PAD + r * (CELL + PAD)
            d.ellipse((x, y, x + CELL, y + CELL), fill=DISC,
                      outline=(255, 255, 255), width=5)
            d.text((x + CELL // 2, y + CELL // 2), chr(code),
                   font=font, fill=(255, 255, 255), anchor="mm")

    out = os.path.join("assets", "images", "highlights", "_candidates.png")
    sheet.save(out)
    print("saved ->", out)


if __name__ == "__main__":
    main()
