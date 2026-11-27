# -*- coding: utf-8 -*-
"""
توليد أيقونات الهايلايتس بألوان التطبيق.

المخرجات في assets/images/highlights:
  - أيقونات دائرية بخلفية شفافة 1024x1024  (للاستخدام داخل التطبيق / المواقع)
  - story/ : مقاس 1080x1920 جاهزة كأغلفة هايلايتس إنستقرام
  - preview.png : صورة مجمعة لمعاينة الشكل

التشغيل:  python tool/gen_highlight_icons.py
"""

import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FLUTTER_FONT = r"D:\src\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf"
OUT_DIR = os.path.join("assets", "images", "highlights")
STORY_DIR = os.path.join(OUT_DIR, "story")

# الباليت: كحلي (من صورة المستخدم) + أبيض
INK_LIGHT = (33, 61, 91)      # #213D5B كحلي فاتح
INK_DARK = (21, 47, 73)       # #152F49 كحلي داكن (من الصورة)
RING_A = (255, 255, 255)      # أبيض
RING_B = (255, 255, 255)      # أبيض
RING_C = (255, 255, 255)      # أبيض
GLYPH_TOP = (255, 255, 255)   # أبيض
GLYPH_BOTTOM = (255, 255, 255) # أبيض

ICONS = [
    ("01_app", 0xF061A),        # install_mobile_outlined - التطبيق
    ("02_hours", 0xF339),       # schedule_outlined       - أوقات العمل
    ("03_contact", 0xF28C),     # phone_in_talk_outlined  - تواصل معنا
    ("04_location", 0xF2AC),    # place_outlined          - مقر المكتب
    ("05_rulings", 0xF05C1),    # balance_outlined        - أحكامنا
]

SS = 2  # معامل التنعيم (supersampling)


def linear_gradient(size, stops, diagonal=True):
    """تدرج خطي بسيط عبر صورة صغيرة ثم تكبيرها."""
    w = h = 128
    img = Image.new("RGB", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            t = ((x + y) / (w + h - 2)) if diagonal else (y / (h - 1))
            # إيجاد الشريحة المناسبة بين الـ stops
            seg = t * (len(stops) - 1)
            i = min(int(seg), len(stops) - 2)
            f = seg - i
            c0, c1 = stops[i], stops[i + 1]
            px[x, y] = (
                int(c0[0] + (c1[0] - c0[0]) * f),
                int(c0[1] + (c1[1] - c0[1]) * f),
                int(c0[2] + (c1[2] - c0[2]) * f),
            )
    return img.resize(size, Image.LANCZOS)


def circle_mask(size, bbox):
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).ellipse(bbox, fill=255)
    return mask


def glyph_layer(size, codepoint, box, stops):
    """يرسم أيقونة الماتيريال ويلوّنها بتدرج."""
    font_size = int(box)
    font = ImageFont.truetype(FLUTTER_FONT, font_size)
    mask = Image.new("L", size, 0)
    ImageDraw.Draw(mask).text(
        (size[0] // 2, size[1] // 2),
        chr(codepoint),
        font=font,
        fill=255,
        anchor="mm",
    )
    colored = linear_gradient(size, stops, diagonal=False)
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    layer.paste(colored, (0, 0), mask)
    return layer


def ring_mask_from(size, bbox, width):
    """قناع حلقة: دائرة خارجية ناقص دائرة داخلية."""
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    d.ellipse(bbox, fill=255)
    d.ellipse(
        (bbox[0] + width, bbox[1] + width, bbox[2] - width, bbox[3] - width),
        fill=0,
    )
    return mask


def build_badge(px, ring_width_ratio=0.026, gap_ratio=0.034, glyph_ratio=0.40):
    """حلقة رفيعة + فراغ + قرص داكن + خط شعري داخلي + الأيقونة."""
    size = (px, px)
    out = Image.new("RGBA", size, (0, 0, 0, 0))

    ring_w = px * ring_width_ratio
    gap = px * gap_ratio
    pad = px * 0.02

    # 1) الحلقة الخارجية الرفيعة
    ring_grad = linear_gradient(size, [RING_A, RING_B, RING_C, RING_A])
    outer = (pad, pad, px - pad, px - pad)
    out.paste(ring_grad, (0, 0), ring_mask_from(size, outer, ring_w))

    # 2) القرص الداكن بعد فراغ شفاف
    inset = pad + ring_w + gap
    disc = (inset, inset, px - inset, px - inset)
    disc_grad = linear_gradient(size, [INK_LIGHT, INK_DARK])
    out.paste(disc_grad, (0, 0), circle_mask(size, disc))

    # 3) خط شعري داخل القرص يعطي إحساس الطبقات
    hair_in = px * 0.055
    hair = (
        disc[0] + hair_in,
        disc[1] + hair_in,
        disc[2] - hair_in,
        disc[3] - hair_in,
    )
    hair_layer = Image.new("RGBA", size, (0, 0, 0, 0))
    hair_layer.paste(
        Image.new("RGB", size, RING_A),
        (0, 0),
        ring_mask_from(size, hair, max(1.0, px * 0.004)),
    )
    out.alpha_composite(Image.blend(Image.new("RGBA", size, (0, 0, 0, 0)),
                                    hair_layer, 0.34))

    # 4) الأيقونة
    out.alpha_composite(
        glyph_layer(size, CURRENT_CODE, px * glyph_ratio, [GLYPH_TOP, GLYPH_BOTTOM])
    )
    return out


def build_story(badge, w=1080, h=1920):
    """خلفية داكنة بمقاس الستوري مع الدائرة في المنتصف."""
    bg = linear_gradient((w, h), [INK_LIGHT, INK_DARK]).convert("RGBA")

    # هالة ناعمة خلف الدائرة
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    r = 470
    ImageDraw.Draw(glow).ellipse(
        (w // 2 - r, h // 2 - r, w // 2 + r, h // 2 + r),
        fill=(255, 255, 255, 60),
    )
    bg.alpha_composite(glow.filter(ImageFilter.GaussianBlur(70)))

    badge_px = 820
    b = badge.resize((badge_px, badge_px), Image.LANCZOS)
    bg.alpha_composite(b, ((w - badge_px) // 2, (h - badge_px) // 2))
    return bg


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(STORY_DIR, exist_ok=True)

    global CURRENT_CODE
    badges = []
    for name, code in ICONS:
        CURRENT_CODE = code
        big = build_badge(1024 * SS)
        badge = big.resize((1024, 1024), Image.LANCZOS)
        badge.save(os.path.join(OUT_DIR, name + ".png"))
        build_story(badge).save(os.path.join(STORY_DIR, name + ".png"))
        badges.append((name, badge))
        print("  ok ->", name)

    # معاينة مجمعة
    cell, padding = 260, 40
    pw = padding + len(badges) * (cell + padding)
    preview = Image.new("RGBA", (pw, cell + padding * 2), (17, 27, 33, 255))
    for i, (_, b) in enumerate(badges):
        preview.alpha_composite(
            b.resize((cell, cell), Image.LANCZOS),
            (padding + i * (cell + padding), padding),
        )
    preview.save(os.path.join(OUT_DIR, "preview.png"))
    print("done ->", OUT_DIR)


if __name__ == "__main__":
    main()
