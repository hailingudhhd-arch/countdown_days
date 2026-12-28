import argparse
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    KeepTogether,
    PageBreak,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "output" / "pdf" / "倒数日App使用说明书.pdf"
FONT_PATH = Path(r"C:\Windows\Fonts\simhei.ttf")

PAGE_WIDTH, PAGE_HEIGHT = A4
PRIMARY = colors.HexColor("#65558F")
INK = colors.HexColor("#24212B")
MUTED = colors.HexColor("#66616E")
PALE = colors.HexColor("#F2EDF8")
LILAC = colors.HexColor("#E9DFFF")
LINE = colors.HexColor("#DED8E8")


def register_fonts():
    # Embed a real Windows Chinese font instead of relying on a viewer's CID-font
    # substitution. This keeps every Chinese character visible after the PDF is
    # copied to another machine or opened with a different PDF reader.
    pdfmetrics.registerFont(TTFont("STSong-Light", str(FONT_PATH)))


def make_styles():
    styles = getSampleStyleSheet()
    return {
        "cover_kicker": ParagraphStyle(
            "cover_kicker",
            fontName="STSong-Light",
            fontSize=13,
            leading=20,
            textColor=PRIMARY,
            alignment=TA_CENTER,
            spaceAfter=12,
        ),
        "cover_title": ParagraphStyle(
            "cover_title",
            fontName="STSong-Light",
            fontSize=32,
            leading=44,
            textColor=INK,
            alignment=TA_CENTER,
            spaceAfter=12,
        ),
        "cover_subtitle": ParagraphStyle(
            "cover_subtitle",
            fontName="STSong-Light",
            fontSize=14,
            leading=24,
            textColor=MUTED,
            alignment=TA_CENTER,
        ),
        "h1": ParagraphStyle(
            "h1",
            fontName="STSong-Light",
            fontSize=21,
            leading=30,
            textColor=INK,
            spaceBefore=3,
            spaceAfter=13,
        ),
        "h2": ParagraphStyle(
            "h2",
            fontName="STSong-Light",
            fontSize=14,
            leading=22,
            textColor=PRIMARY,
            spaceBefore=12,
            spaceAfter=6,
        ),
        "body": ParagraphStyle(
            "body",
            fontName="STSong-Light",
            fontSize=10.5,
            leading=18,
            textColor=INK,
            spaceAfter=7,
        ),
        "bullet": ParagraphStyle(
            "bullet",
            parent=styles["Normal"],
            fontName="STSong-Light",
            fontSize=10.5,
            leading=17,
            leftIndent=13,
            firstLineIndent=-10,
            textColor=INK,
            spaceAfter=4,
        ),
        "callout": ParagraphStyle(
            "callout",
            fontName="STSong-Light",
            fontSize=10.5,
            leading=18,
            textColor=INK,
        ),
        "table": ParagraphStyle(
            "table",
            fontName="STSong-Light",
            fontSize=9.5,
            leading=15,
            textColor=INK,
        ),
        "table_head": ParagraphStyle(
            "table_head",
            fontName="STSong-Light",
            fontSize=9.5,
            leading=15,
            textColor=PRIMARY,
        ),
        "small": ParagraphStyle(
            "small",
            fontName="STSong-Light",
            fontSize=8.5,
            leading=13,
            textColor=MUTED,
        ),
    }


def p(text, style):
    return Paragraph(text, style)


def bullet(text, styles):
    return p(f"- {text}", styles["bullet"])


def callout(text, styles):
    table = Table([[p(text, styles["callout"])]], colWidths=[170 * mm])
    table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, -1), PALE),
                ("BOX", (0, 0), (-1, -1), 0.5, LINE),
                ("LINEBEFORE", (0, 0), (0, -1), 3, PRIMARY),
                ("LEFTPADDING", (0, 0), (-1, -1), 10),
                ("RIGHTPADDING", (0, 0), (-1, -1), 10),
                ("TOPPADDING", (0, 0), (-1, -1), 8),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 8),
            ]
        )
    )
    return table


def feature_table(rows, styles):
    data = [[p("操作", styles["table_head"]), p("说明", styles["table_head"])]]
    data.extend([[p(left, styles["table"]), p(right, styles["table"])] for left, right in rows])
    table = Table(data, colWidths=[43 * mm, 127 * mm], repeatRows=1)
    table.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), LILAC),
                ("TEXTCOLOR", (0, 0), (-1, 0), PRIMARY),
                ("GRID", (0, 0), (-1, -1), 0.35, LINE),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 7),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
                ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#FBF9FD")]),
            ]
        )
    )
    return table


def draw_cover(canvas, document):
    canvas.saveState()
    canvas.setFillColor(colors.HexColor("#FCFAFF"))
    canvas.rect(0, 0, PAGE_WIDTH, PAGE_HEIGHT, fill=1, stroke=0)
    canvas.setFillColor(LILAC)
    canvas.circle(PAGE_WIDTH - 26 * mm, PAGE_HEIGHT - 34 * mm, 42 * mm, fill=1, stroke=0)
    canvas.setFillColor(colors.HexColor("#D7C7F1"))
    canvas.circle(30 * mm, 52 * mm, 28 * mm, fill=1, stroke=0)
    canvas.setFillColor(PRIMARY)
    canvas.roundRect(23 * mm, 22 * mm, PAGE_WIDTH - 46 * mm, 0.8 * mm, 0.4 * mm, fill=1, stroke=0)
    canvas.setFont("STSong-Light", 8.5)
    canvas.setFillColor(MUTED)
    canvas.drawCentredString(PAGE_WIDTH / 2, 14 * mm, "倒数日 App - Windows 使用说明书 - 2026.10")
    canvas.restoreState()


def draw_page(canvas, document):
    canvas.saveState()
    canvas.setStrokeColor(LINE)
    canvas.setLineWidth(0.35)
    canvas.line(20 * mm, PAGE_HEIGHT - 15 * mm, PAGE_WIDTH - 20 * mm, PAGE_HEIGHT - 15 * mm)
    canvas.setFont("STSong-Light", 8.5)
    canvas.setFillColor(MUTED)
    canvas.drawString(20 * mm, PAGE_HEIGHT - 11 * mm, "倒数日 App 使用说明书")
    canvas.drawRightString(PAGE_WIDTH - 20 * mm, 12 * mm, f"第 {document.page} 页")
    canvas.restoreState()


def build_manual(output=OUTPUT):
    output.parent.mkdir(parents=True, exist_ok=True)
    register_fonts()
    styles = make_styles()
    document = SimpleDocTemplate(
        str(output),
        pagesize=A4,
        rightMargin=20 * mm,
        leftMargin=20 * mm,
        topMargin=23 * mm,
        bottomMargin=20 * mm,
        title="倒数日 App 使用说明书",
        author="倒数日",
    )

    story = [
        Spacer(1, 59 * mm),
        p("倒数日 App", styles["cover_kicker"]),
        p("使用说明书", styles["cover_title"]),
        p("记录重要时刻，精确到每一秒", styles["cover_subtitle"]),
        Spacer(1, 20 * mm),
        callout("适用版本：Windows 桌面版 0.1.2+3。2026-10-02 液态玻璃更新；原有倒数日、声音、托盘、F11 全屏和电子宠物操作保留。", styles),
        Spacer(1, 18 * mm),
        p("快速提示：所有倒数日与外观设置会自动保存。关闭窗口并不会退出程序，而是转入系统托盘后台运行。", styles["cover_subtitle"]),
        PageBreak(),
        p("1. 快速开始", styles["h1"]),
        p("启动后，首页会列出已有倒数日。点击右下角的“新建倒数日”，按需填写名称、目标日期与提醒信息，即可创建新的事件。", styles["body"]),
        feature_table(
            [
                ("新建倒数日", "点击右下角“新建倒数日”，填写标题和目标日期后保存。"),
                ("编辑或删除", "点击卡片进入编辑；更多操作中可修改、删除或置顶。"),
                ("精确时间", "关闭“全天”后可以设置目标小时、分钟和秒数，首页会按秒刷新。"),
                ("置顶", "使用卡片的置顶图标，将最重要的倒数日固定在列表顶部。"),
                ("F11", "切换无边框全屏；再次按 F11 恢复到原来的窗口大小与位置。"),
            ],
            styles,
        ),
        Spacer(1, 12),
        p("2. 倒数日卡片", styles["h1"]),
        bullet("卡片会显示剩余天数或精确倒计时。已到期的事件会清楚标记为今天或过去。", styles),
        bullet("每张卡片都可以使用独立封面、颜色和表情，便于一眼区分生日、纪念日、旅行或计划。", styles),
        bullet("卡片的更多操作不会与置顶、声音按键重叠；窗口尺寸变化时会自动调整布局。", styles),
        callout("建议：对于需要精确提醒的事件，请关闭“全天”，将目标时间设置到时、分、秒。", styles),
        PageBreak(),
        p("3. 封面、背景与声音", styles["h1"]),
        p("编辑倒数日时可以选择自定义封面。全局背景则在“液态玻璃设置”中调整，二者互不冲突。", styles["body"]),
        p("声音效果", styles["h2"]),
        bullet("在编辑页选择内置或导入的声音文件。应用内置音频可直接调用，不依赖外部路径。", styles),
        bullet("点击卡片的播放按钮即可试听。正在播放时，主页右下角会出现全局音乐律动条和停止按钮。", styles),
        bullet("在液态玻璃设置中可关闭“音乐律动条”。关闭后声音仍可播放，只是不显示动态条。", styles),
        p("照片与内存", styles["h2"]),
        bullet("导入的封面和背景会按安全尺寸解码，避免高分辨率照片长期占用过多内存。", styles),
        bullet("后台运行时，应用会停止试听并释放图片缓存；倒数日计时与已保存的数据仍会保留。", styles),
        PageBreak(),
        p("4. Liquid Glass 液态玻璃", styles["h1"]),
        p("点击首页的“液态玻璃设置”，可以分别控制材质透明度和透镜折射强度。两个滑块的职责不同，请按需要组合。", styles["body"]),
        p("更新后，背景与封面的玻璃边缘会产生轻微折射和色散，高光随鼠标移动；原有局部鼠标透镜可与边缘折射叠加。文字和按钮保持清晰。效果参考开源实现，是对 Apple 视觉的近似，并非 Apple 官方原生材质。", styles["body"]),
        feature_table(
            [
                ("液态玻璃透明度", "调节玻璃外观与边缘光学效果。较高透明度时边缘色散更明显，中央保持平稳。"),
                ("透镜折射强度", "独立调节边缘折射和鼠标局部透镜。0% 保留基础玻璃材质；100% 为完整强度。"),
                ("透镜着色器开关", "关闭后停止折射分支；开关与强度分别保存，不会修改你设置的强度。"),
                ("兼容性", "桌面兼容渲染模式也可显示真实采样折射。加载失败时回退到模糊玻璃，不把基础回退当作完整光学效果。"),
            ],
            styles,
        ),
        Spacer(1, 12),
        callout("性能提示：背景和封面会缓存，鼠标移动不会重复截取整张画面。设备内存紧张或出现既有保护提示时，可减少大尺寸封面、降低透镜强度，或关闭透镜开关。你的事件与配色设置仍会保留。", styles),
        p("5. 后台运行与退出", styles["h1"]),
        bullet("点击窗口右上角关闭按钮后，程序会隐藏到 Windows 任务栏右下角的通知区域，而不是退出。", styles),
        bullet("如果没有看到图标，请点击任务栏右下角的“^”展开隐藏图标。首次转入后台会显示系统提示。", styles),
        bullet("右键托盘图标，选择“打开倒数日”可恢复窗口；选择“退出”才会真正结束程序。", styles),
        PageBreak(),
        p("6. 电子宠物与积分", styles["h1"]),
        p("电子宠物可从首页进入。在桌面系统上可拖动宠物窗口并继续使用应用。互动采用积分机制，而不是无限制喂食。", styles["body"]),
        feature_table(
            [
                ("每日签到", "签到可获得积分。"),
                ("创建倒数日", "创建新的倒数日可获得积分。"),
                ("倒数日到期", "重要时刻到来时可获得积分。"),
                ("邀请好友", "完成邀请可获得积分。"),
            ],
            styles,
        ),
        Spacer(1, 12),
        p("7. 常见问题", styles["h1"]),
        p("Q：关闭后程序去哪了？", styles["h2"]),
        p("A：它在 Windows 任务栏右下角的通知区域或“^”隐藏图标中。右键图标可以打开或退出。", styles["body"]),
        p("Q：找不到透镜无级调节？", styles["h2"]),
        p("A：进入“液态玻璃设置”。“透镜折射强度”在“液态玻璃透明度”滑块下方，页面会显示当前百分比。", styles["body"]),
        p("Q：内存保护提示出现后，透镜是否被锁死？", styles["h2"]),
        p("A：不会。开关和强度仍可分别调整。按提示降低复杂效果或减少封面数量，现有倒数日数据不会被重置。", styles["body"]),
        p("Q：声音无法播放或无法停止？", styles["h2"]),
        p("A：请确认声音文件未被移动或删除。播放后使用主页右下角全局律动条的停止按钮，或再次点击对应卡片的声音按钮。", styles["body"]),
        Spacer(1, 10),
        callout("使用建议：日常可将透镜折射强度保持在 40% 到 70%。在高分辨率照片较多或电脑配置较低时，保持轻量模式可获得更稳定的长期运行体验。", styles),
        Spacer(1, 14),
        p("倒数日 App - 愿每一个重要时刻，都值得被看见。", styles["small"]),
        PageBreak(),
        p("8. 安装、启动与开机自启", styles["h1"]),
        p("Windows 安装包会安装完整的运行环境、内置声音库和音频解码组件。首次启动后会自动创建应用数据目录；已有倒数日、封面、声音和外观设置会保留在该目录中。", styles["body"]),
        feature_table(
            [
                ("安装软件", "双击 Windows 安装包，按向导完成安装。可按需要勾选桌面快捷方式。"),
                ("正常关闭", "点击窗口关闭按钮只会转入系统托盘后台，方便持续使用；这不是程序故障。"),
                ("真正退出", "在任务栏右下角通知区域中右键倒数日图标，选择“退出”。"),
                ("开机自启", "进入“液态玻璃设置”，打开“开机自启动”。它仅写入当前 Windows 用户的启动项，不需要管理员权限。"),
                ("关闭自启", "回到同一设置页关闭开关；启动项会立即移除，不需要重装。"),
                ("全屏显示", "按 F11 进入无边框全屏；再次按 F11 恢复原窗口大小与位置。"),
            ],
            styles,
        ),
        Spacer(1, 12),
        p("更新与卸载", styles["h2"]),
        bullet("安装新版本前先正常退出程序。覆盖安装通常会保留本地数据；卸载程序本身不会主动修改你的事件数据。", styles),
        bullet("如需清理全部本地内容，请先退出应用，再按第 10 节列出的数据目录手动删除。此操作无法恢复。", styles),
        callout("提示：找不到托盘图标时，请点击 Windows 任务栏右下角的“^”展开隐藏图标。", styles),
        PageBreak(),
        p("9. 声音库、封面与背景", styles["h1"]),
        p("声音、封面和背景都属于显示层配置，修改这些内容不会改变倒数日的计算、数据结构或积分逻辑。", styles["body"]),
        p("内置与自定义声音", styles["h2"]),
        feature_table(
            [
                ("内置声音库", "应用仅保留 1 首内置 OGG 音频“暮春”；本地构建存在 assets/audio/library/暮春.ogg 时可直接离线选择，仓库不跟踪该 OGG 文件。"),
                ("导入格式", "支持 MP3、WAV、M4A、AAC 和 OGG，单个文件最大 50MB。导入后会复制到应用私有目录。"),
                ("试听", "在编辑页选择声音后点击试听；播放时会出现全局音乐律动条。"),
                ("停止播放", "使用全局音乐律动条的停止按键，或再次触发对应声音操作；退出编辑页也会停止试听。"),
                ("律动条开关", "在液态玻璃设置中可单独关闭律动动画。关闭动画不会关闭声音播放。"),
            ],
            styles,
        ),
        Spacer(1, 10),
        p("封面与背景", styles["h2"]),
        p("卡片封面：每个倒数日可设置独立 JPG、JPEG 或 PNG 封面，单张图片最大 10MB。选择后会复制到应用数据目录，因此原照片被移动也不会影响显示。", styles["body"]),
        Spacer(1, 3),
        p("全局背景：在玻璃设置中更换。纹理明显的照片便于观察边缘折射；卡片中央不会因玻璃本体而整体放大。鼠标局部透镜仍可产生局部放大。", styles["body"]),
        Spacer(1, 3),
        p("两者关系：封面与背景互不覆盖；卡片和控件仍可应用玻璃材质、透镜折射与透明度。", styles["body"]),
        callout("性能提示：大尺寸照片会自动按安全尺寸解码。设备内存紧张时，优先减少高分辨率封面数量或关闭重型透镜分支。", styles),
        PageBreak(),
        p("10. 数据、跨平台与功能边界", styles["h1"]),
        p("本应用将数据保存在设备本地。倒数日、电子宠物、封面、导入声音和外观设置会自动保存；不会因窗口转入后台而清空。", styles["body"]),
        p("Windows 数据位置", styles["h2"]),
        feature_table(
            [
                ("倒数日主数据", "%LOCALAPPDATA%\\countdown_days\\countdowns.v1.json"),
                ("自动备份", "与主数据同目录的 .bak 文件；写入中断时，下一次启动会尝试恢复完整的临时数据。"),
                ("自定义封面", "%LOCALAPPDATA%\\countdown_days\\covers\\"),
                ("自定义声音", "%LOCALAPPDATA%\\countdown_days\\sounds\\"),
            ],
            styles,
        ),
        Spacer(1, 10),
        p("使用边界", styles["h2"]),
        bullet("Windows、Linux、macOS、Android 和 iOS 使用同一套应用数据模型；不同平台的文件位置由系统应用目录管理。", styles),
        bullet("本轮光学和鼠标验证来自 Windows。Android 安装包的构建结果与设备运行结果分别记录；iOS 工程压缩包是源码，不是已签名安装包。没有对应设备证据的平台仍需实机验证。", styles),
        bullet("Windows 支持托盘后台、F11 全屏和开机自启。移动端进入后台后由系统决定何时挂起，回到前台会根据真实时间重新计算倒数。", styles),
        bullet("当前版本不包含云同步或锁屏小组件。Android 提醒受通知与精确闹钟权限限制。请不要在应用运行时手工编辑 JSON、封面或声音目录。", styles),
        p("恢复建议", styles["h2"]),
        bullet("重要事件建议定期复制整个 countdown_days 数据目录到安全位置；恢复时先退出应用，再将备份目录放回原位置。", styles),
        bullet("如遇声音无法播放，先确认文件仍在导入目录；如遇内存保护提示，降低背景图片尺寸或关闭重型 GPU 透镜即可继续使用。", styles),
        callout("本说明书只补充已存在的用户操作与限制，不调整应用底层架构、存储格式或业务逻辑。", styles),
    ]

    document.build(story, onFirstPage=draw_cover, onLaterPages=draw_page)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Generate the existing countdown user manual.")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    arguments = parser.parse_args()
    build_manual(arguments.output)
    print(arguments.output)
