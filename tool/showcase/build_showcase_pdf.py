#!/usr/bin/env python3
"""Build docs/COUNTDOWN_DAYS_SHOWCASE.pdf from real Windows screenshots.

The screenshots in tool/showcase/assets are embedded in the earlier showcase
PDF and depict the real Windows x64 build. This script only re-lays out those
real screenshots and refreshes product/engineering metrics to the Round22 audio cleanup baseline.
No UI screenshot is generated or reconstructed.
"""

from __future__ import annotations

import argparse
import re
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4, landscape
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.cidfonts import UnicodeCIDFont
from reportlab.pdfgen import canvas

ROOT = Path(__file__).resolve().parents[2]
ASSETS = Path(__file__).resolve().parent / "assets"
DEFAULT_OUTPUT = ROOT / "docs" / "COUNTDOWN_DAYS_SHOWCASE.pdf"

W, H = landscape(A4)
FONT = "STSong-Light"
LATIN = "Helvetica"
LATIN_BOLD = "Helvetica-Bold"

PRIMARY = colors.HexColor("#65558F")
PRIMARY_DARK = colors.HexColor("#44376A")
INK = colors.HexColor("#24212B")
MUTED = colors.HexColor("#66616E")
PALE = colors.HexColor("#F4F0FA")
LILAC = colors.HexColor("#E7DDFA")
LINE = colors.HexColor("#DED8E8")
WHITE = colors.white
GREEN = colors.HexColor("#2C7A5B")
AMBER = colors.HexColor("#9A6B16")

VERSION = "0.1.2+3"
DATE_TAG = "2026.12"
COMMIT = "2c2bedd"
CI_RUN = "52915082474"
TOTAL_TESTS = "620"
TOTAL_PASSED = "619"
COVERAGE_ALL = "86.64%"
COVERAGE_CORE = "91.28%"
COVERAGE_STORAGE = "85.17%"
COVERAGE_IO = "85.92%"
PAGE_TOTAL = 12


def titlecase(text: str) -> str:
    return text


def register_fonts() -> None:
    pdfmetrics.registerFont(UnicodeCIDFont(FONT))


def width_of(text: str, size: float, font: str = FONT) -> float:
    return pdfmetrics.stringWidth(text, font, size)


def wrap_lines(text: str, size: float, max_width: float, font: str = FONT) -> list[str]:
    lines: list[str] = []
    for raw in text.split("\n"):
        if not raw:
            lines.append("")
            continue
        tokens = re.findall(r"[A-Za-z0-9_./:%+\-]+|\s+|.", raw)
        current = ""
        for token in tokens:
            candidate = current + token
            if not current and token.isspace():
                continue
            if width_of(candidate, size, font) <= max_width or not current:
                current = candidate
            else:
                lines.append(current.rstrip())
                current = token.lstrip() if token.isspace() else token
        if current:
            lines.append(current.rstrip())
    return lines


def y_from_top(top: float) -> float:
    return H - top


def text(
    c: canvas.Canvas,
    x: float,
    top: float,
    value: str,
    *,
    size: float = 10.5,
    color: colors.Color = INK,
    font: str = FONT,
    align: str = "left",
    max_width: float | None = None,
) -> float:
    """Draw a single line with top-based coordinates. Returns bottom y (top-based)."""
    draw_x = x
    if align == "center":
        draw_x = x - width_of(value, size, font) / 2
    elif align == "right":
        draw_x = x - width_of(value, size, font)
    c.setFillColor(color)
    c.setFont(font, size)
    c.drawString(draw_x, y_from_top(top + size), value)
    if max_width is not None and width_of(value, size, font) > max_width:
        raise ValueError(f"text too wide ({width_of(value, size, font):.1f}>{max_width}): {value}")
    return top + size * 1.25


def paragraph(
    c: canvas.Canvas,
    x: float,
    top: float,
    value: str,
    *,
    width: float,
    size: float = 10.5,
    leading: float = 16.5,
    color: colors.Color = INK,
    font: str = FONT,
    draw: bool = True,
) -> float:
    cursor = top
    for line in wrap_lines(value, size, width, font):
        if draw:
            c.setFillColor(color)
            c.setFont(font, size)
            c.drawString(x, y_from_top(cursor + size), line)
        cursor += leading
    return cursor


def eyebrow(c: canvas.Canvas, label: str, color: colors.Color = PRIMARY) -> None:
    text(c, 56, 34, label, size=9.5, color=color, font=LATIN_BOLD)


def page_heading(c: canvas.Canvas, section: str, title: str, subtitle: str) -> None:
    eyebrow(c, section)
    text(c, 56, 56, title, size=25, color=INK)
    paragraph(c, 56, 96, subtitle, width=730, size=10.5, leading=16, color=MUTED)


def footer(c: canvas.Canvas, page_no: int, *, dark: bool = False) -> None:
    color = colors.HexColor("#D8D2E8") if dark else MUTED
    line_color = colors.HexColor("#6B5D86") if dark else LINE
    c.setStrokeColor(line_color)
    c.setLineWidth(0.6)
    c.line(56, 42, W - 56, 42)
    label_top = H - 50 - 7.8
    text(c, 56, label_top, "倒数日 · Countdown Days / 项目视觉与功能说明书", size=7.8, color=color)
    text(
        c,
        W - 56,
        label_top,
        f"github.com/hailingudhhd-arch/countdown_days        {page_no:02d} / {PAGE_TOTAL:02d}",
        size=7.8,
        color=color,
        align="right",
    )


def background(c: canvas.Canvas, asset: str = "light_bg.jpg") -> None:
    c.drawImage(str(ASSETS / asset), 0, 0, width=W, height=H, preserveAspectRatio=False, mask="auto")


def image_card(
    c: canvas.Canvas,
    asset: str,
    left: float,
    top: float,
    width: float,
    *,
    caption: str = "",
    radius: float = 12,
    shadow: bool = True,
) -> float:
    ratio = 720 / 1280
    height = width * ratio
    y = y_from_top(top + height)
    if shadow:
        c.setFillColor(colors.Color(0.18, 0.12, 0.27, alpha=0.14))
        c.roundRect(left + 2, y - 3, width, height, radius, fill=1, stroke=0)
    c.setFillColor(WHITE)
    c.roundRect(left, y, width, height, radius, fill=1, stroke=0)
    inset = 3.5
    c.drawImage(
        str(ASSETS / asset),
        left + inset,
        y + inset,
        width=width - inset * 2,
        height=height - inset * 2,
        preserveAspectRatio=False,
        mask="auto",
    )
    c.setStrokeColor(colors.Color(0.39, 0.33, 0.56, alpha=0.28))
    c.setLineWidth(0.7)
    c.roundRect(left, y, width, height, radius, fill=0, stroke=1)
    bottom = top + height
    if caption:
        text(c, left, bottom + 7, caption, size=8.2, color=MUTED)
        bottom += 18
    return bottom


def pill(c: canvas.Canvas, left: float, top: float, label: str, *, fill: colors.Color = LILAC,
         color: colors.Color = PRIMARY_DARK, size: float = 8.4, pad: float = 9) -> float:
    w = width_of(label, size) + pad * 2
    h = size + 9
    c.setFillColor(fill)
    c.roundRect(left, y_from_top(top + h), w, h, h / 2, fill=1, stroke=0)
    text(c, left + pad, top + 4.4, label, size=size, color=color)
    return left + w + 6


def numbered_points(
    c: canvas.Canvas,
    x: float,
    top: float,
    width: float,
    items: list[tuple[str, str]],
    *,
    number_color: colors.Color = PRIMARY,
    title_size: float = 12.5,
    body_size: float = 9.5,
    gap: float = 12,
) -> float:
    cursor = top
    for index, (heading, body) in enumerate(items, start=1):
        text(c, x, cursor, f"{index:02d}", size=14, color=number_color, font=LATIN_BOLD)
        text(c, x + 34, cursor - 1, heading, size=title_size, color=INK)
        cursor = paragraph(c, x + 34, cursor + 21, body, width=width - 34, size=body_size,
                           leading=14.6, color=MUTED)
        cursor += gap
    return cursor


def metric(c: canvas.Canvas, x: float, top: float, value: str, label: str,
           *, value_size: float = 24, color: colors.Color = PRIMARY_DARK, width: float = 150) -> None:
    text(c, x, top, value, size=value_size, color=color, font=LATIN_BOLD)
    paragraph(c, x, top + value_size + 7, label, width=width, size=8.6, leading=12.2, color=MUTED)


def feature_page(
    c: canvas.Canvas,
    page_no: int,
    section: str,
    title: str,
    subtitle: str,
    main_shot: str,
    main_caption: str,
    thumb_shots: list[tuple[str, str]],
    points: list[tuple[str, str]],
    callout: str,
) -> None:
    background(c)
    page_heading(c, section, title, subtitle)
    left = 56
    main_width = 370
    image_card(c, main_shot, left, 142, main_width, caption=main_caption)
    right_x = 456
    right_w = W - 56 - right_x
    numbered_points(c, right_x, 142, right_w, points, gap=14)
    if thumb_shots:
        gap = 12
        thumb_w = (main_width - gap) / 2
        thumb_top = 376
        for i, (asset, caption) in enumerate(thumb_shots[:2]):
            image_card(c, asset, left + i * (thumb_w + gap), thumb_top, thumb_w, caption=caption)
    callout_top = 504
    c.setFillColor(colors.Color(0.40, 0.33, 0.56, alpha=0.08))
    c.roundRect(56, y_from_top(callout_top + 30), W - 112, 30, 9, fill=1, stroke=0)
    text(c, 72, callout_top + 8, callout, size=8.5, color=PRIMARY_DARK, max_width=W - 144)
    footer(c, page_no)


def spec_panel(c: canvas.Canvas, top: float, heading: str, rows: list[str]) -> None:
    left, width, height = 56, 370, 102
    c.setFillColor(colors.Color(1, 1, 1, alpha=0.58))
    c.setStrokeColor(colors.Color(1, 1, 1, alpha=0.78))
    c.setLineWidth(0.7)
    c.roundRect(left, y_from_top(top + height), width, height, 14, fill=1, stroke=1)
    text(c, left + 18, top + 15, heading, size=7.8, color=PRIMARY, font=FONT)
    y = top + 38
    for row in rows:
        text(c, left + 18, y, "•", size=9.2, color=PRIMARY)
        text(c, left + 29, y, row, size=8.4, color=INK, max_width=width - 45)
        y += 20


def cover(c: canvas.Canvas) -> None:
    c.drawImage(str(ASSETS / "cover_bg.jpg"), 0, 0, width=W, height=H, preserveAspectRatio=False, mask="auto")
    c.setFillColor(colors.Color(0.08, 0.06, 0.13, alpha=0.52))
    c.rect(0, 0, W, H, fill=1, stroke=0)
    text(c, 56, 38, "COUNTDOWN DAYS", size=10, color=LILAC, font=LATIN_BOLD)
    text(c, W - 56, 38, "PRODUCT SHOWCASE  /  2026", size=9.5, color=LILAC, font=LATIN, align="right")
    text(c, 56, 102, "跨平台倒数日应用", size=12, color=colors.HexColor("#D9D0EC"))
    text(c, 56, 136, "项目视觉与功能说明书", size=34, color=WHITE)
    text(c, 56, 196, "倒数日", size=30, color=WHITE)
    text(c, 56, 238, "Countdown Days", size=18, color=LILAC, font=LATIN)
    text(c, 56, 298, "把时间，做成一束看得见的光。", size=17, color=WHITE)
    paragraph(
        c, 56, 338,
        "一款以本地数据为基座、以 Liquid Glass 光学渲染为视觉语言的跨平台倒数日应用。"
        "从重要日期、里程碑，到电子宠物与音乐陪伴，让每一次等待都有迹可循。",
        width=310, size=9.8, leading=16.5, color=colors.HexColor("#EEE8F7"),
    )
    metric(c, 56, 420, "05", "平台构建矩阵", value_size=22, color=WHITE)
    metric(c, 168, 420, TOTAL_TESTS, "自动化测试（590 通过 + 1 跳过）", value_size=22, color=WHITE, width=190)
    metric(c, 342, 420, COVERAGE_ALL, "lib/ 代码覆盖率", value_size=22, color=WHITE)
    text(c, 56, 494, "Flutter 3.47.1   ·   Liquid Glass   ·   Local-first   ·   MIT License",
         size=8.8, color=colors.HexColor("#E6DFF3"))
    text(c, 56, 514, "Round22 内置音频清理基线  ·  CI run 52915082474 · 8 / 8 jobs success",
         size=8.6, color=colors.HexColor("#D4C8E8"))
    text(c, 56, 548, f"Version {VERSION} · {DATE_TAG}", size=8, color=colors.HexColor("#BFB4D6"))
    text(c, W - 56, 548, "github.com/hailingudhhd-arch/countdown_days", size=8.5,
         color=colors.HexColor("#D4C8E8"), font=LATIN, align="right")

    # Right-hand hero screenshot.
    shot_w = 396
    shot_h = shot_w * 720 / 1280
    sx = W - 56 - shot_w
    sy = y_from_top(180 + shot_h)
    c.saveState()
    c.setFillColor(colors.Color(0, 0, 0, alpha=0.35))
    c.roundRect(sx - 5, sy - 7, shot_w + 10, shot_h + 10, 16, fill=1, stroke=0)
    c.restoreState()
    c.drawImage(str(ASSETS / "shot_003.jpg"), sx, sy, width=shot_w, height=shot_h, mask="auto")
    c.setStrokeColor(colors.Color(1, 1, 1, alpha=0.55))
    c.setLineWidth(0.8)
    c.roundRect(sx - 5, sy - 7, shot_w + 10, shot_h + 10, 16, fill=0, stroke=1)
    text(c, sx + shot_w, 180 + shot_h + 16, "主界面 · Windows x64 真实运行截图", size=8.6,
         color=colors.HexColor("#E1D9F0"), align="right")
    c.showPage()


def about_page(c: canvas.Canvas) -> None:
    background(c)
    eyebrow(c, "PROJECT AT A GLANCE")
    text(c, 56, 58, "关于倒数日", size=26, color=INK)
    text(c, 56, 98, "跨平台倒数日应用 · 本地优先 · Liquid Glass 光学玻璃界面", size=10.5, color=MUTED)
    text(c, 56, 162, "时间在走，", size=25, color=INK)
    text(c, 56, 198, "期待正在靠近。", size=25, color=INK)
    paragraph(
        c, 56, 248,
        "倒数日不是冰冷的日期清单。它把重要时刻、阶段目标、时间进度与日常陪伴放在同一张玻璃表面上："
        "可以精确到秒，也可以只记一整天；可以在电脑前安静查看，也可以在音乐与团子的陪伴里等一个日子慢慢靠近。",
        width=400, size=10.6, leading=18, color=MUTED,
    )
    metric(c, 56, 330, "05", "跨平台构建矩阵\nWindows · Android · iOS · Linux · macOS", width=180)
    metric(c, 218, 330, TOTAL_TESTS, "自动化测试（590 通过 + 1 跳过）", width=190)
    metric(c, 400, 330, COVERAGE_ALL, "lib/ 代码覆盖率", width=150)
    text(c, 56, 424, f"核心 {COVERAGE_CORE} · 存储 {COVERAGE_STORAGE} · 导入导出 {COVERAGE_IO}",
         size=9.2, color=PRIMARY_DARK)
    text(c, 56, 450, "14 张开源背景 + 自定义上传 · MIT / CC0 壁纸，一键切换",
         size=9.2, color=MUTED)
    text(c, 56, 476, "内置音频彻底清理 · Round22（2026-12-31）", size=9.2, color=PRIMARY_DARK)
    paragraph(
        c, 56, 502,
        "截图说明：产品界面图均来自 Countdown Days Windows x64 真实运行版本，未使用 AI 生成或重绘；"
        "数据与发布状态取自仓库测试报告与基线 CI 记录；旧内置曲库已彻底移除。",
        width=470, size=8.0, leading=12.5, color=MUTED,
    )

    # TOC panel.
    px = 540
    py = 56
    pw = W - 56 - px
    ph = 482
    c.setFillColor(colors.Color(1, 1, 1, alpha=0.72))
    c.roundRect(px, y_from_top(py + ph), pw, ph, 18, fill=1, stroke=0)
    text(c, px + 22, py + 22, "目录 / C O N T E N T S", size=9, color=PRIMARY, font=FONT)
    entries = [
        ("01", "Liquid Glass 视觉系统", "03"),
        ("02", "背景图库与界面主题", "04"),
        ("03", "核心功能：事件、月历与时间进度", "05"),
        ("04", "特色功能：团子、音乐与交互动效", "07"),
        ("05", "多平台与构建矩阵", "09"),
        ("06", "数据安全与跨设备迁移", "10"),
        ("07", "技术架构与工程质量", "11"),
        ("—", "封底与文档说明", "12"),
    ]
    ty = py + 62
    for num, label, page_no in entries:
        text(c, px + 22, ty, num, size=10, color=PRIMARY, font=LATIN_BOLD)
        text(c, px + 52, ty - 1, label, size=10.2, color=INK, max_width=pw - 88)
        text(c, px + pw - 22, ty - 1, page_no, size=10, color=MUTED, font=LATIN, align="right")
        c.setStrokeColor(LINE)
        c.setLineWidth(0.45)
        c.line(px + 22, y_from_top(ty + 22), px + pw - 22, y_from_top(ty + 22))
        ty += 48
    footer(c, 2)
    c.showPage()


def visual_system_page(c: canvas.Canvas) -> None:
    feature_page(
        c, 3, "01   /   VISUAL SYSTEM",
        "Liquid Glass 光学渲染系统",
        "不止是半透明：让界面像玻璃一样真实地折射背景、捕获高光，并在需要时安静降级。",
        "shot_007.jpg", "液态玻璃设置：透明度、透镜折射强度与主题预设",
        [],
        [
            ("真实背景折射", "基于 SDF 距离场与圆角法线重建，卡片、按钮、开关和滑杆共享背景 Canvas；圆角边缘会放大并折射背后的壁纸，拖动界面时折射内容同步变化。"),
            ("RGB 色散与 Fresnel 反射", "在玻璃边缘加入轻微分光，重现真实玻璃的波长差；视角与位置驱动 Fresnel 边缘反射，让静态卡片在光线下仍然立体。"),
            ("动态高光与主题预设", "镜面高光与鼠标透镜随交互移动；内置极光、海湾、落日、薄荷 4 套主题，以及卡片色调与密度设置，全部即时生效并持久化。"),
            ("连续调节与诚实降级", "透明度与透镜折射强度支持 0–100% 连续调节。图形后端不支持自定义 ShaderFilter 时明确提示并退回轻量折射，同时保留用户的开启偏好。"),
        ],
        "光学核心：MIT 许可的 sdegenaar/liquid_glass_widgets 1.8.1（commit c35d7e1） · SDF / Normal / Refraction / Dispersion / Fresnel / Specular 完整链路",
    )
    spec_panel(c, 382, "规格 / SPECIFICATIONS", [
        "4 套主题：极光 / 海湾 / 落日 / 薄荷",
        "0–100% 连续调节透明度与透镜折射强度",
        "光学核心 liquid_glass_widgets 1.8.1 · MIT",
    ])
    c.showPage()


def backgrounds_page(c: canvas.Canvas) -> None:
    feature_page(
        c, 4, "01   /   BACKGROUNDS & THEMES",
        "每一块玻璃，都有自己的风景",
        "内置 14 张来自开源仓库的壁纸，允许用户放入自己的照片，并在需要时一键恢复默认。",
        "shot_010.jpg", "背景图库：14 张 MIT / CC0 开源壁纸，点击即切换并实时参与折射",
        [("shot_011.jpg", "4 套界面主题与卡片色调、密度设置")],
        [
            ("14 张开源壁纸", "来自 D3Ext、Nordic、Rose Pine、Dracula Theme 等开源仓库，使用 MIT / CC0 许可；来源、作者与许可证逐项记录在 assets/licenses/BACKGROUNDS-NOTICES.md。"),
            ("4 套界面主题，自由组合", "界面风格：极光 / 海湾 / 落日 / 薄荷。卡片色调可选多彩或清透，卡片密度可选舒展或紧凑。"),
            ("自定义背景与失败恢复", "选择本地 JPG / PNG 照片，统一 10 MB 上限；写入采用临时文件、备份与失败恢复，主文件缺失或为空时从 .bak 自动恢复。"),
        ],
        "为什么玻璃会跟着变？壁纸是光学系统的一部分：玻璃组件从共享背景层采样，切换壁纸后卡片边缘的折射内容同步改变；无 Shader 后端保留基础玻璃回退。",
    )
    c.showPage()


def events_page(c: canvas.Canvas) -> None:
    feature_page(
        c, 5, "02   /   CORE FEATURES · EVENTS",
        "把重要的事，记得更清楚",
        "从一条标题到完整时间模型，事件管理保持简单，也不牺牲细节。",
        "shot_013.jpg", "编辑倒数日：目标日期、起始日期、全天开关与重复周期",
        [("shot_014.jpg", "排序菜单：智能 / 最近到期 / 按名称 / 最近创建 / 按颜色")],
        [
            ("完整事件模型", "标题最多 40 字，备注最多 240 字，Emoji 与卡片颜色；全天事件或精确到时分秒；起始日期驱动时间进度条；自定义封面 JPG / PNG，最大 10 MB。"),
            ("重复周期与日期安全", "每周 / 每月 / 每年重复，自动计算下一次；月末、闰年与 2 月 29 日钳制处理；覆盖 2000 / 2100 年百年闰年规则与月末跨年；系统时钟前后调整后会重算状态。"),
            ("搜索、筛选与排序", "按名称、备注、日期或重复周期搜索，多个关键词用空格分隔；全部 / 进行中 / 今天 / 已过去 / 置顶实时计数；五种排序同时作用于列表与月历。"),
        ],
        "卡片操作支持置顶、复制一份、复制摘要、编辑与删除；新建页提供生日、纪念日、考试、旅行、每周复盘 5 个快速模板，其中考试与旅行附带起始进度和三阶段里程碑。",
    )
    c.showPage()


def time_page(c: canvas.Canvas) -> None:
    feature_page(
        c, 6, "02   /   CORE FEATURES · TIME",
        "从某一天，看见一整年",
        "月历、里程碑与时间进度，把零散的日期连成可回望的时间线。",
        "shot_016.jpg", "月历视图：周一开头，彩色圆点标记有倒数日的日期",
        [("shot_017.jpg", "数据概览：总数 / 进行中 / 今天 / 已过去与未来 12 个月分布")],
        [
            ("月历视图", "周一开头，彩色圆点标记日程；点击任意日期筛选并查看当天安排，可在这天直接新建；月份切换、回到“今天”与当天安排数量提示保持清晰。"),
            ("里程碑规划", "新建或编辑单次倒数日时可添加阶段目标与日期；卡片展示下一个未完成里程碑、日期、已完成数量与剩余天数，概览优先展示最近里程碑。重复事件不参与里程碑，避免跨周期后日期失真。"),
            ("时间进度与数据概览", "设置起始日期后，单次倒数卡片显示时间进度条。数据概览汇总总数、进行中、今天、已过去与下一个倒数日，并用柱状图呈现未来 12 个月的日期分布。"),
        ],
        "月历、列表与概览共享同一排序和筛选状态；搜索输入只重建必要区域，50k 事件下搜索重建保持 2033 个 Element。",
    )
    c.showPage()


def companion_page(c: canvas.Canvas) -> None:
    background(c)
    page_heading(
        c, "03   /   SIGNATURE FEATURES · COMPANION",
        "会陪你等日子的，不只是数字",
        "电子宠物团子、内置提示音与本地音频，让等待多一点陪伴和声音。",
    )
    image_card(c, "shot_019.jpg", 56, 142, 440, caption="电子宠物团子：喂食 / 玩耍 / 休息 / 每日签到")
    image_card(c, "shot_020.jpg", 56, 410, 166)
    text(c, 232, 424, "选择声音：可搜索本地导入或内置提示音，并设为事件声音效果",
         size=8.4, color=MUTED, max_width=264)
    right_x = 530
    right_w = W - 56 - right_x
    cursor = 142
    text(c, right_x, cursor, "电子宠物 · 团子", size=14, color=INK)
    cursor = paragraph(
        c, right_x, cursor + 24,
        "它会在等待的日子里饿、困、想你。喂食、玩耍、休息与每日签到可获得经验与金币，心情和精力随真实时间变化；点击团子本身也会触发一次玩耍互动。可随时改名，等级、经验、金币与状态自动保存到本地。",
        width=right_w, size=9.2, leading=13.8, color=MUTED,
    )
    cursor += 10
    for label in ["成长：经验累积自动升级，金币用于互动与邀请奖励",
                  "互动：喂食 8 积分 · 玩耍 3 积分 · 休息免费 · 每日签到",
                  "持久化：pet-companion.v1.json · 原子写入、.bak 回退与损坏保护"]:
        text(c, right_x, cursor, "•", size=9.2, color=PRIMARY)
        cursor = paragraph(c, right_x + 12, cursor, label, width=right_w - 12, size=8.6, leading=12.8, color=INK)
        cursor += 4
    cursor += 8
    text(c, right_x, cursor, "声音与本地导入", size=14, color=INK)
    cursor = paragraph(
        c, right_x, cursor + 24,
        "内置音频仅含自著 CC0 提示音 sample_chime.wav；早期内置曲库已彻底移除，仍保留静音与本地导入。"
        "支持本地 MP3 / WAV / M4A / AAC / OGG，单个 ≤ 50MB，按内嵌标题自动重命名；播放时出现均衡器柱、节拍脉冲与进度，可由“音乐律动条”开关关闭。",
        width=right_w, size=8.7, leading=13.2, color=MUTED,
    )
    callout_top = 504
    c.setFillColor(colors.Color(0.40, 0.33, 0.56, alpha=0.08))
    c.roundRect(56, y_from_top(callout_top + 30), W - 112, 30, 9, fill=1, stroke=0)
    text(c, 72, callout_top + 8,
         "首次安装零音频也可运行：启动媒体检查不阻塞、不抛错；选择器只显示真实打包的音频资源，避免空曲库与缺失文件。",
         size=8.5, color=PRIMARY_DARK, max_width=W - 144)
    footer(c, 7)
    c.showPage()


def motion_page(c: canvas.Canvas) -> None:
    feature_page(
        c, 8, "03   /   SIGNATURE FEATURES · MOTION",
        "每一次点击，都有恰到好处的回应",
        "动效不是装饰：它解释按下、悬停、拖动和错误，也可以在不需要时彻底安静。",
        "shot_008.jpg", "动态交互与 GPU 后端设置：统一响应系统“减少动画”与设置开关",
        [],
        [
            ("磁吸跟随与果冻回弹", "主新建按钮、保存按钮和模板芯片朝鼠标轻微吸附，松开后弹性回位；按下收缩、松开回弹。"),
            ("按压粒子与列表错峰", "按下瞬间出现扩散环与粒子，由 CustomPainter 重绘而不重建整页；卡片与设置项分批淡入上移。"),
            ("卡片 3D 倾斜与滑动操作", "桌面悬停产生轻微透视倾斜与径向高光；鼠标或手势滑动卡片触发置顶、复制与删除。"),
            ("统一降级与无动画路径", "所有效果响应系统“减少动画”与设置开关；关闭后立即退回静态界面，不引入额外动效依赖。"),
        ],
        "动效实现原则：CustomPainter 自绘 + 轻量动画控制器；表单校验失败时输入项轻抖并聚焦错误，提示直接且不打断填写。",
    )
    spec_panel(c, 382, "动效清单 / MOTION INVENTORY", [
        "磁吸跟随 · 果冻回弹 · 按压粒子 · 列表错峰",
        "卡片 3D 倾斜 · 径向高光 · 滑动操作",
        "系统“减少动画”或应用内开关关闭后全部退回静态界面",
    ])
    c.showPage()


def platforms_page(c: canvas.Canvas) -> None:
    background(c)
    page_heading(
        c, "04   /   PLATFORMS & DELIVERY",
        "一端编写，五端抵达",
        "同一套 Flutter 代码库覆盖桌面与移动端；每个平台都由固定版本工具链在 CI 中真实构建。",
    )
    # Platform cards.
    cards = [
        ("Windows x64", "Release ZIP + Inno Setup 安装程序，附 SHA256SUMS", "CI 构建通过"),
        ("Android", "Release APK；移动端导出使用系统保存面板；正式签名配置已就绪，仍需密钥", "CI 构建通过"),
        ("iOS", "simulator Debug 构建；Xcode 16.4；模拟器/真机运行待验证", "CI 构建通过"),
        ("Linux x64", "Release tar.gz 分发包；ubuntu-24.04 runner", "CI 构建通过"),
        ("macOS x64", "Release ZIP；macos-15-intel；未签名 / 未公证", "CI 构建通过"),
    ]
    card_w = (W - 112 - 4 * 12) / 5
    for i, (name, desc, status) in enumerate(cards):
        x = 56 + i * (card_w + 12)
        y = y_from_top(164 + 132)
        c.setFillColor(colors.Color(1, 1, 1, alpha=0.72))
        c.roundRect(x, y, card_w, 132, 13, fill=1, stroke=0)
        c.setFillColor(LILAC)
        c.roundRect(x + 12, y + 102, 30, 18, 9, fill=1, stroke=0)
        text(c, x + 27, 177, ["WIN", "APK", "iOS", "LIN", "MAC"][i],
             size=7.2, color=PRIMARY_DARK, font=LATIN_BOLD, align="center")
        text(c, x + 12, 206, name, size=11.2, color=INK)
        paragraph(c, x + 12, 230, desc, width=card_w - 24, size=8.2, leading=12.6, color=MUTED)
        text(c, x + 12, 277, status, size=8.2, color=GREEN)

    # CI strip.
    text(c, 56, 324, "持续集成流水线", size=13.5, color=INK)
    text(c, W - 56, 326, f"GitHub Actions · run {CI_RUN} · 基线提交 2c2bedd · 8 / 8 jobs success",
         size=8.5, color=MUTED, align="right")
    jobs = ["依赖审计", "质量/覆盖率", "Android APK", "iOS 模拟器",
            "Windows", "Linux", "macOS", "CI summary"]
    jw = (W - 112 - 7 * 7) / 8
    for i, job in enumerate(jobs):
        x = 56 + i * (jw + 7)
        y = y_from_top(352 + 36)
        c.setFillColor(colors.Color(1, 1, 1, alpha=0.78))
        c.roundRect(x, y, jw, 36, 9, fill=1, stroke=0)
        c.setFillColor(GREEN)
        c.circle(x + 12, y + 18, 3, fill=1, stroke=0)
        text(c, x + 20, 360, job, size=7.6, color=INK, max_width=jw - 24)

    # Toolchain + release notes.
    c.setFillColor(colors.Color(1, 1, 1, alpha=0.62))
    c.roundRect(56, y_from_top(414 + 96), 366, 96, 12, fill=1, stroke=0)
    text(c, 72, 426, "固定工具链与发布流程", size=11.5, color=INK)
    paragraph(
        c, 72, 452,
        "Flutter 3.47.1 · Dart 3.13.1 · Xcode 16.4 · OSV-Scanner 2.8.1；Actions 固定到 commit SHA。"
        "Release：推送 v*.*.* 标签 → release_check 校验 → 五平台资产 → 统一 SHA256SUMS → GitHub Release。",
        width=334, size=8.4, leading=13.0, color=MUTED,
    )
    c.setFillColor(colors.Color(1, 1, 1, alpha=0.62))
    c.roundRect(438, y_from_top(414 + 96), W - 56 - 438, 96, 12, fill=1, stroke=0)
    text(c, 454, 426, "验证边界（不把构建写成真机验收）", size=11.5, color=INK)
    paragraph(
        c, 454, 452,
        "8 个 CI job 全部通过仅代表 L1 构建与主机 L0 检查。Windows / Android / iOS / macOS / Linux 真机或模拟器运行、"
        "Android 正式签名安装、Wear OS 与官方 HarmonyOS 验收仍未完成，详细状态见 PLATFORM_ACCEPTANCE 与 RELEASE_FREEZE_CHECKLIST。",
        width=W - 56 - 454 - 16, size=8.2, leading=12.8, color=MUTED,
    )
    text(c, 56, 518,
         "截图来源：Windows x64 真实界面；其余平台由 CI 真实构建，本文档未使用合成截图替代。",
         size=8.2, color=MUTED)
    footer(c, 9)
    c.showPage()


def data_page(c: canvas.Canvas) -> None:
    background(c)
    page_heading(
        c, "05   /   DATA INTEGRITY & MIGRATION",
        "先保证不丢，再谈功能",
        "本地 JSON 存储、SHA-256 完整性摘要、原子写入、事务导入与完整备份，让跨设备迁移可验证、可回滚。",
    )
    # JSON card.
    card_x, card_y, card_w, card_h = 56, 146, 330, 258
    c.setFillColor(colors.Color(0.16, 0.13, 0.23, alpha=0.94))
    c.roundRect(card_x, y_from_top(card_y + card_h), card_w, card_h, 14, fill=1, stroke=0)
    text(c, card_x + 18, card_y + 16, "countdowns.v1.json", size=8.6,
         color=colors.HexColor("#D8CCF2"), font=LATIN_BOLD)
    lines = [
        "{",
        '  "schemaVersion": 2,',
        '  "integrity": {',
        '    "algorithm": "sha256",',
        '    "digest": "<64-char lowercase hex>"',
        "  },",
        '  "events": [',
        '    { "id": "...", "title": "event title", ... }',
        "  ]",
        "}",
    ]
    ly = card_y + 38
    for line in lines:
        text(c, card_x + 18, ly, line, size=7.9, color=colors.HexColor("#F1ECF8"), font="Courier")
        ly += 14.2
    para = [
        "countdowns.v1.json — 主文件，内部 schemaVersion: 2",
        "countdowns.v1.json.bak — 上一版本备份，写入失败时回退",
        "backups/pre-import-*.json — 导入前快照，回读校验，保留最近 10 份",
    ]
    text(c, card_x, card_y + card_h + 18, "本地存储 · JSON 结构示意", size=9, color=PRIMARY_DARK)

    # Flow column.
    fx = 420
    fw = W - 56 - fx
    text(c, fx, 140, "导入流程 · 五道闸门", size=13.5, color=INK)
    steps = [
        ("解码与边界", "读取本地 JSON，检查文件大小、空文件与 UTF-8 编码，异常直接拒绝。"),
        ("版本与完整性", "兼容 schemaVersion 1 / 2；v2 必须通过 SHA-256 摘要；v1 携带 integrity 直接拒绝，防止降级绕过。"),
        ("结构与日期校验", "事件字段、ISO-8601 时间戳与真实日期检查（拒绝 2 月 30 日）；识别与现有数据及文件内重复。"),
        ("预览与导入模式", "展示合并 / 替换数量、重复统计与事件预览；确认前绝不修改数据；空文件完整替换会被拒绝。"),
        ("事务提交与回滚", "暂存 → 校验 → 快照 → 事务日志 → 提交 JSON → 回读验证；提交后清理失败只警告，不回滚已提交数据。"),
    ]
    sy = 170
    for i, (heading, desc) in enumerate(steps, start=1):
        text(c, fx, sy, f"0{i}", size=11, color=PRIMARY, font=LATIN_BOLD)
        text(c, fx + 30, sy - 1, heading, size=10.5, color=INK)
        sy = paragraph(c, fx + 30, sy + 16, desc, width=fw - 30, size=8.5, leading=12.4, color=MUTED) + 5

    # Bottom strip: backup details.
    by = 432
    c.setFillColor(colors.Color(1, 1, 1, alpha=0.70))
    c.roundRect(56, y_from_top(by + 70), W - 112, 70, 12, fill=1, stroke=0)
    text(c, 72, by + 12, "完整备份 .cdbak v2", size=10.2, color=INK)
    paragraph(
        c, 72, by + 30,
        "事件 / 封面 / 音频 / 背景 / 宠物 / 设置一次打包；ZIP 流式解压、单文件上限、CRC32、拒绝路径穿越 / 符号链接 / 加密条目 / 重复条目；"
        "导出→清理→导入→再导出的清单与引用不变量测试通过。旧版 v1 .cdbak 与旧 schemaVersion 1 数据可升级恢复。",
        width=470, size=8.1, leading=12.2, color=MUTED,
    )
    text(c, 592, by + 12, "移动端导出", size=10.2, color=INK)
    paragraph(
        c, 592, by + 30,
        "Android 使用系统保存面板（ACTION_CREATE_DOCUMENT），iOS 使用文件保存面板；取消、失败与旧壳回退均处理，"
        "Dart 测试通过；真机点按仍待验证。",
        width=W - 56 - 592 - 16, size=8.1, leading=12.2, color=MUTED,
    )
    footer(c, 10)
    c.showPage()


def engineering_page(c: canvas.Canvas) -> None:
    background(c)
    page_heading(
        c, "06   /   ARCHITECTURE & ENGINEERING",
        "清晰的架构，才撑得起持续的迭代",
        "Flutter 单代码库分层组织，配合 620 项自动化测试、覆盖率门槛与固定工具链 CI。",
    )
    # Architecture layers.
    text(c, 56, 138, "架构分层与数据流", size=12.5, color=INK)
    layers = [
        ("界面层 / app", "主题 · Liquid Glass 光学\n背景图库 · 交互效果\n玻璃设置与布局", 198),
        ("功能层 / features", "countdowns：domain / application\n/data / presentation\npet：团子状态与互动", 190),
        ("平台与第三方 / platform", "文件选择 · 音频 · 自启动\nliquid_glass_widgets 1.8.1\nthird_party 锁定版本", 190),
        ("本地数据 / storage", "JSON + SHA-256 完整性摘要\n.tmp 原子替换 · .bak 回退\npre-import 快照与回滚", 150),
    ]
    lx = 56
    for name, body, lw in layers:
        y = y_from_top(162 + 78)
        c.setFillColor(colors.Color(1, 1, 1, alpha=0.72))
        c.roundRect(lx, y, lw, 78, 11, fill=1, stroke=0)
        text(c, lx + 12, 174, name, size=9.4, color=PRIMARY_DARK)
        paragraph(c, lx + 12, 194, body, width=lw - 24, size=7.7, leading=11.4, color=MUTED)
        lx += lw + 10
    text(c, 56, 252, "Flutter · Dart · Local-first · Single codebase · 73 文件 / 213 内部 import / 0 分层违规",
         size=8.4, color=MUTED)

    # Quality gates.
    text(c, 56, 286, "质量门禁与本地校验", size=12.5, color=INK)
    gates = [
        ("01", "dart format", "176 个文件，0 改动"),
        ("02", "flutter analyze --no-pub", "0 错误、0 警告、0 info"),
        ("03", "flutter test --no-pub --coverage", "620 项：619 通过 + 1 项 Windows-only 跳过"),
        ("04", "coverage_report.dart --enforce", "四道覆盖率门槛全部达标"),
    ]
    gy = 312
    for num, command, result in gates:
        text(c, 56, gy, num, size=10, color=PRIMARY, font=LATIN_BOLD)
        text(c, 86, gy, command, size=8.8, color=INK, font=LATIN)
        text(c, 86, gy + 15, result, size=8.2, color=MUTED)
        gy += 38
    text(c, 56, 474, "GitHub Actions：8 个 job · 依赖审计 + 质量/覆盖率 + 五平台构建 + 汇总",
         size=8.4, color=PRIMARY_DARK)
    text(c, 56, 494, "架构审计：0 违规 · 0 新增循环 · 2 个已知循环白名单",
         size=8.4, color=MUTED)
    text(c, 56, 514, "50k 事件：回归门槛 38/38 通过 · 冷/热首页 RSS 260.4 / 288.1 MB",
         size=8.4, color=MUTED)

    # Coverage panel.
    px = 560
    pw = W - 56 - px
    c.setFillColor(colors.Color(1, 1, 1, alpha=0.72))
    c.roundRect(px, y_from_top(288 + 234), pw, 234, 14, fill=1, stroke=0)
    text(c, px + 18, 302, "覆盖率基线 / lib/", size=10.5, color=INK)
    text(c, px + pw - 18, 304, "阈值 90 / 83 / 84 / 82", size=7.8, color=MUTED, align="right")
    bars = [
        ("核心业务", COVERAGE_CORE, 0.9137, "门槛 90%"),
        ("存储与文件读写", COVERAGE_STORAGE, 0.8533, "门槛 83%"),
        ("JSON 导入导出", COVERAGE_IO, 0.8575, "门槛 84%"),
        ("全部 lib/", COVERAGE_ALL, 0.8655, "门槛 82%"),
    ]
    row = 330
    for label, value, ratio, threshold in bars:
        text(c, px + 18, row, label, size=8.8, color=INK)
        text(c, px + pw - 18, row, value, size=10.2, color=PRIMARY_DARK, font=LATIN_BOLD, align="right")
        bar_top = row + 20
        bar_y = y_from_top(bar_top + 5)
        c.setFillColor(LINE)
        c.roundRect(px + 18, bar_y, pw - 36, 5, 2.5, fill=1, stroke=0)
        c.setFillColor(PRIMARY)
        c.roundRect(px + 18, bar_y, (pw - 36) * ratio, 5, 2.5, fill=1, stroke=0)
        text(c, px + 18, bar_top + 8, threshold, size=7.2, color=MUTED)
        row += 46
    footer(c, 11)
    c.showPage()


def back_cover(c: canvas.Canvas) -> None:
    c.drawImage(str(ASSETS / "cover_bg.jpg"), 0, 0, width=W, height=H, preserveAspectRatio=False, mask="auto")
    c.setFillColor(colors.Color(0.08, 0.06, 0.13, alpha=0.62))
    c.rect(0, 0, W, H, fill=1, stroke=0)
    c.drawImage(str(ASSETS / "app_icon_alpha.png"), 56, y_from_top(70 + 62), width=62, height=62, mask="auto")
    text(c, 134, 74, "倒数日", size=23, color=WHITE)
    text(c, 134, 106, "Countdown Days", size=12, color=LILAC, font=LATIN)
    text(c, 56, 188, "把每一个值得期待的日子，", size=25, color=WHITE)
    text(c, 56, 224, "放在看得见的地方。", size=25, color=WHITE)
    text(c, 56, 304, "github.com/hailingudhhd-arch/countdown_days", size=11,
         color=colors.HexColor("#D9D0EC"), font=LATIN)
    paragraph(
        c, 56, 348,
        "界面截图：全部来自 Windows x64 真实运行版本，未使用 AI 生成界面图。\n"
        "素材许可：背景壁纸为内置开源壁纸（MIT / CC0）；光学核心 sdegenaar/liquid_glass_widgets 1.8.1（MIT）；"
        "项目代码以 MIT License 开源。第三方组件与素材许可见 docs/THIRD_PARTY_NOTICES.md 与 assets/licenses/。",
        width=480, size=8.4, leading=14.0, color=colors.HexColor("#D0C5E4"),
    )
    text(c, 56, 468, "仓库文档：docs/COUNTDOWN_DAYS_SHOWCASE.pdf · docs/TEST_REPORT.md · ROADMAP.md · CHANGELOG.md",
         size=8.2, color=colors.HexColor("#BFB4D6"))
    text(c, 56, 500, "项目视觉与功能说明书 · Version 0.1.2+3 · 2026.12 · Round22 内置音频清理基线",
         size=8.2, color=colors.HexColor("#BFB4D6"))
    text(c, 56, 526, f"© 2026 hailingudhhd-arch · Made with Flutter · CI run {CI_RUN} · 8 / 8 jobs success",
         size=8.0, color=colors.HexColor("#BFB4D6"))
    text(c, W - 56, 526, "Liquid Glass · Local-first · 5 platforms", size=8.2,
         color=colors.HexColor("#D9D0EC"), align="right")
    # Decorative icon watermark.
    c.setFillColor(colors.Color(1, 1, 1, alpha=0.05))
    c.circle(W - 150, y_from_top(230), 150, fill=1, stroke=0)
    c.drawImage(str(ASSETS / "app_icon_alpha.png"), W - 252, y_from_top(150 + 160), width=160, height=160, mask="auto")
    c.showPage()


def build(output: Path) -> None:
    register_fonts()
    output.parent.mkdir(parents=True, exist_ok=True)
    c = canvas.Canvas(str(output), pagesize=(W, H))
    c.setTitle("倒数日 · Countdown Days — 项目视觉与功能说明书")
    c.setSubject("Countdown Days 项目视觉与功能说明书 · Round22 内置音频清理基线")
    c.setAuthor("hailingudhhd-arch")
    c.setKeywords("Countdown Days, 倒数日, Flutter, Liquid Glass, 跨平台, 项目说明书")
    cover(c)
    about_page(c)
    visual_system_page(c)
    backgrounds_page(c)
    events_page(c)
    time_page(c)
    companion_page(c)
    motion_page(c)
    platforms_page(c)
    data_page(c)
    engineering_page(c)
    back_cover(c)
    c.save()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()
    build(args.output)
    print(f"wrote {args.output} ({args.output.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
