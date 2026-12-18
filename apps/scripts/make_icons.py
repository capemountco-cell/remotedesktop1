"""Generates the Desk app icons (iOS single 1024 + macOS size set). Run: python3 scripts/make_icons.py"""
import json, os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def lerp(a, b, t): return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))

def gradient(size, top, bottom):
    w, h = size
    g = Image.new("RGB", size)
    d = ImageDraw.Draw(g)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, bottom, y / max(h - 1, 1)))
    return g

def art(S):
    """Square artwork at size S: a phone split into Mac screen (top) and trackpad (bottom)."""
    img = gradient((S, S), (32, 33, 40), (8, 8, 11))
    d = ImageDraw.Draw(img)
    # phone body
    pw, ph = int(S * 0.56), int(S * 0.74)
    px, py = (S - pw) // 2, (S - ph) // 2
    r = int(S * 0.09)
    shadow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([px, py + S * 0.02, px + pw, py + ph + S * 0.02], r, fill=170)
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.03))
    img.paste((0, 0, 0), mask=shadow)
    d.rounded_rectangle([px, py, px + pw, py + ph], r, fill=(22, 22, 26), outline=(70, 70, 78), width=max(2, S // 170))
    # screen (sunset like the reference wallpaper)
    m = int(S * 0.035)
    sx0, sy0, sx1, sy1 = px + m, py + m, px + pw - m, py + int(ph * 0.47)
    scr = gradient((sx1 - sx0, sy1 - sy0), (255, 149, 64), (124, 92, 255))
    mask = Image.new("L", scr.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, scr.size[0] - 1, scr.size[1] - 1], int(r * 0.6), fill=255)
    img.paste(scr, (sx0, sy0), mask)
    # menu bar + dock hint
    d.rounded_rectangle([sx0 + m * 0.6, sy1 - m * 1.4, sx1 - m * 0.6, sy1 - m * 0.5], int(m * 0.4), fill=(255, 255, 255, 90))
    # toolbar dots
    ty = sy1 + int(ph * 0.06)
    for i, c in enumerate([(255, 255, 255), (255, 69, 58), (10, 132, 255), (255, 255, 255)]):
        cx = sx0 + int((sx1 - sx0) * (0.18 + i * 0.21))
        rr = int(S * 0.016)
        d.ellipse([cx - rr, ty - rr, cx + rr, ty + rr], fill=c)
    # trackpad
    tx0, ty0, tx1, ty1 = sx0, ty + int(ph * 0.06), sx1, py + ph - m
    d.rounded_rectangle([tx0, ty0, tx1, ty1], int(r * 0.6), fill=(14, 14, 17), outline=(60, 60, 68), width=max(2, S // 220))
    # finger touch glow
    gx, gy, gr = (tx0 + tx1) // 2 + int(S * 0.05), (ty0 + ty1) // 2, int(S * 0.045)
    glow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(glow).ellipse([gx - gr * 2, gy - gr * 2, gx + gr * 2, gy + gr * 2], fill=120)
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.02))
    img.paste((10, 132, 255), mask=glow)
    d.ellipse([gx - gr * 0.55, gy - gr * 0.55, gx + gr * 0.55, gy + gr * 0.55], fill=(120, 190, 255))
    return img

def ios():
    out = os.path.join(ROOT, "iOS/Assets.xcassets/AppIcon.appiconset")
    os.makedirs(out, exist_ok=True)
    art(1024).save(os.path.join(out, "icon-1024.png"))
    json.dump({"images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
               "info": {"author": "xcode", "version": 1}}, open(os.path.join(out, "Contents.json"), "w"), indent=2)
    json.dump({"info": {"author": "xcode", "version": 1}}, open(os.path.join(ROOT, "iOS/Assets.xcassets/Contents.json"), "w"), indent=2)

def mac():
    out = os.path.join(ROOT, "macOS/Assets.xcassets/AppIcon.appiconset")
    os.makedirs(out, exist_ok=True)
    big = 1024
    canvas = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    inner = int(big * 0.805)
    a = art(inner).convert("RGBA")
    mask = Image.new("L", (inner, inner), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, inner - 1, inner - 1], int(inner * 0.225), fill=255)
    off = (big - inner) // 2
    sh = Image.new("L", (big, big), 0)
    ImageDraw.Draw(sh).rounded_rectangle([off, off + 12, off + inner, off + inner + 12], int(inner * 0.225), fill=110)
    sh = sh.filter(ImageFilter.GaussianBlur(14))
    canvas.paste((0, 0, 0, 255), mask=sh)
    canvas.paste(a, (off, off), mask)
    images = []
    for pts in [16, 32, 128, 256, 512]:
        for scale in [1, 2]:
            px = pts * scale
            name = f"icon_{pts}x{pts}{'@2x' if scale == 2 else ''}.png"
            canvas.resize((px, px), Image.LANCZOS).save(os.path.join(out, name))
            images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{pts}x{pts}"})
    json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, open(os.path.join(out, "Contents.json"), "w"), indent=2)
    json.dump({"info": {"author": "xcode", "version": 1}}, open(os.path.join(ROOT, "macOS/Assets.xcassets/Contents.json"), "w"), indent=2)
    canvas.resize((512, 512), Image.LANCZOS).save(os.path.join(os.path.dirname(ROOT), "public/desk-icon.png"))

if __name__ == "__main__":
    ios(); mac(); print("icons written")
