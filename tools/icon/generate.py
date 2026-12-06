#!/usr/bin/env python3
"""App 图标生成：mail-ios TASK-005。

几何只定义一次（GEOMETRY），同时产出 SVG 源码和 1024x1024 PNG，
SVG 与 PNG 不会漂移。设计：扁平极简，纯色底 + 白色几何信封
（矩形框 + 一道折线信封口），线条粗细统一，居中留白充足，
无渐变/发光/3D/阴影。两色以内。

三套变体（iOS 18）：
- 浅色：深靛蓝 #1F3A5F 底 + 白信封
- 深色：同色系更深的 #122639 底 + 白信封
- 着色（tinted）：透明底 + 白信封（系统上色）

依赖只有 Pillow（本机已装；CI 不跑这个脚本，只编译 PNG 成果）。
用法：python3 tools/icon/generate.py
产物：
- tools/icon/icon-light.svg / icon-dark.svg / icon-tinted.svg
- App/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
- App/Assets.xcassets/AppIcon.appiconset/AppIcon-1024-Dark.png
- App/Assets.xcassets/AppIcon.appiconset/AppIcon-1024-Tinted.png
- App/Assets.xcassets/AppIcon.appiconset/Contents.json
"""

import json
import os
from PIL import Image, ImageDraw

SIZE = 1024
SS = 4  # 超采样倍数：4096 画完再缩到 1024，边缘平滑

# --- 几何（1024 坐标系，只定义一次）---
# 信封外框：600 x 360，居中；折线顶点在信封中心偏下。
LEFT, TOP, RIGHT, BOTTOM = 212, 332, 812, 692
APEX = (512, 512)
STROKE = 48
WHITE = "#FFFFFF"

VARIANTS = {
    "light": {"bg": "#1F3A5F", "svg": "icon-light.svg", "png": "AppIcon-1024.png"},
    "dark": {"bg": "#122639", "svg": "icon-dark.svg", "png": "AppIcon-1024-Dark.png"},
    "tinted": {"bg": None, "svg": "icon-tinted.svg", "png": "AppIcon-1024-Tinted.png"},
}

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ICON_DIR = os.path.join(ROOT, "tools", "icon")
APPICONSET = os.path.join(
    ROOT, "App", "Assets.xcassets", "AppIcon.appiconset"
)


def svg_text(bg):
    """从同一套几何生成 SVG。"""
    bg_rect = (
        f'<rect width="{SIZE}" height="{SIZE}" fill="{bg}"/>'
        if bg
        else ""
    )
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" '
        f'viewBox="0 0 {SIZE} {SIZE}">\n'
        f"  {bg_rect}\n"
        f'  <g fill="none" stroke="{WHITE}" stroke-width="{STROKE}" '
        f'stroke-linejoin="round" stroke-linecap="round">\n'
        f'    <rect x="{LEFT}" y="{TOP}" width="{RIGHT - LEFT}" '
        f'height="{BOTTOM - TOP}"/>\n'
        f'    <polyline points="{LEFT},{TOP} {APEX[0]},{APEX[1]} {RIGHT},{TOP}"/>\n'
        f"  </g>\n"
        f"</svg>\n"
    )


def render_png(bg):
    """用 Pillow 按同一套几何画 PNG（超采样后缩回 1024）。"""
    big = SIZE * SS
    img = Image.new(
        "RGBA", (big, big), (0, 0, 0, 0) if bg is None else bg
    )
    d = ImageDraw.Draw(img)
    s = lambda v: v * SS
    w = STROKE * SS
    # 外框：闭合折线，圆角接头；折线：左上 -> 顶点 -> 右上。
    d.line(
        [
            (s(LEFT), s(TOP)),
            (s(RIGHT), s(TOP)),
            (s(RIGHT), s(BOTTOM)),
            (s(LEFT), s(BOTTOM)),
            (s(LEFT), s(TOP)),
        ],
        fill=WHITE,
        width=w,
        joint="curve",
    )
    d.line(
        [(s(LEFT), s(TOP)), (s(APEX[0]), s(APEX[1])), (s(RIGHT), s(TOP))],
        fill=WHITE,
        width=w,
        joint="curve",
    )
    # 圆角：闭合折线的起止顶点 PIL 不画接头圆弧，在四个角和折线顶点
    # 各补一个直径 = 线宽的圆；SVG 里 stroke-linejoin="round" 本来就是
    # 同样的圆角，两边一致。
    r = w // 2
    for cx, cy in [
        (LEFT, TOP),
        (RIGHT, TOP),
        (RIGHT, BOTTOM),
        (LEFT, BOTTOM),
        APEX,
    ]:
        d.ellipse(
            [s(cx) - r, s(cy) - r, s(cx) + r, s(cy) + r], fill=WHITE
        )
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def contents_json():
    """iOS 18 AppIcon Contents.json：小尺寸由 Xcode 从 1024 图自动缩放，
    三套 1024 图分别对应浅色 / 深色 / 着色。"""
    images = []
    for idiom, sizes in (
        ("iphone", ["20x20", "29x29", "40x40", "60x60"]),
        ("ipad", ["20x20", "29x29", "40x40", "76x76", "83.5x83.5"]),
    ):
        for size in sizes:
            if size == "83.5x83.5":
                scales = ["2x"]  # 83.5 只有 2x
            elif idiom == "ipad":
                scales = ["1x", "2x"]
            else:
                scales = ["2x", "3x"]
            for scale in scales:
                images.append(
                    {"idiom": idiom, "scale": scale, "size": size}
                )
    images += [
        {
            "idiom": "universal",
            "scale": "1x",
            "size": "1024x1024",
            "filename": "AppIcon-1024.png",
        },
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "idiom": "universal",
            "scale": "1x",
            "size": "1024x1024",
            "filename": "AppIcon-1024-Dark.png",
        },
        {
            "appearances": [{"appearance": "luminosity", "value": "tinted"}],
            "idiom": "universal",
            "scale": "1x",
            "size": "1024x1024",
            "filename": "AppIcon-1024-Tinted.png",
        },
    ]
    return {"images": images, "info": {"author": "xcode", "version": 1}}


def main():
    os.makedirs(ICON_DIR, exist_ok=True)
    os.makedirs(APPICONSET, exist_ok=True)
    for name, v in VARIANTS.items():
        with open(os.path.join(ICON_DIR, v["svg"]), "w") as f:
            f.write(svg_text(v["bg"]))
        render_png(v["bg"]).save(os.path.join(APPICONSET, v["png"]))
        print(f"{name}: {v['svg']} + {v['png']}")
    with open(os.path.join(APPICONSET, "Contents.json"), "w") as f:
        json.dump(contents_json(), f, indent=2)
        f.write("\n")
    print("Contents.json written")


if __name__ == "__main__":
    main()
