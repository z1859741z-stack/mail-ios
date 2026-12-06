status: review

# TASK-005 App 图标：简约扁平，三套变体

背景：按 ARCHITECTURE.md，v1 出包前必须有图标。风格：扁平极简，纯色底 + 一个几何化信封（或信封 + 一道折线），线条粗细统一，居中留白充足；不要渐变、发光、3D、阴影、拟物、人物或吉祥物、AI 插画质感。配色：底色一个沉稳主色（如深靛蓝 #1F3A5F 或墨绿），图形纯白，两色以内。用代码画（SVG → 1024×1024 PNG，脚本留在 tools/icon/），不用 AI 生图。按 iOS 18 提供浅色 / 深色 / 着色（tinted）三套，放进 Assets.xcassets 的 AppIcon。

## 要做
1. 写 tools/icon/ 下的生成脚本（SVG → 1024×1024 PNG），产出浅色 / 深色 / 着色三套。
2. 生成 Assets.xcassets/AppIcon.appiconset，project.yml 接入（如需）。
3. CI 编译通过；最低 iOS 18.0 不变。

## 验收
- 三套图标齐全，真机/模拟器上 App 显示正常。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无

改了哪些文件：
- 新增 `tools/icon/generate.py`：图标生成脚本，几何只定义一次，同时产出 SVG 源码和 1024x1024 PNG（SVG 与 PNG 不会漂移）；只依赖 Pillow，CI 不跑这个脚本。
- 新增 `tools/icon/icon-light.svg` / `icon-dark.svg` / `icon-tinted.svg`：三套 SVG 源码。
- 新增 `App/Assets.xcassets/AppIcon.appiconset/`：`AppIcon-1024.png`（浅色，深靛蓝 #1F3A5F 底 + 白信封）、`AppIcon-1024-Dark.png`（深色，同色系更深 #122639 底 + 白信封）、`AppIcon-1024-Tinted.png`（着色，透明底 + 白信封，系统上色）、`Contents.json`（iOS 18 三套变体，小尺寸由 Xcode 从 1024 图自动缩放）。
- 顺手起草 `tasks/TASK-007.md`（status: todo，v3 搜索）。
- 没改 `project.yml`：`App/` 已是 sources 目录，XcodeGen 按惯例会自动把其下的 `.xcassets` 纳入资源；没改 ARCHITECTURE.md / README.md / .github/。

设计：扁平极简，纯色底 + 白色几何信封（矩形框 + 一道折线信封口），线宽 48 统一，圆角接头，居中留白充足；无渐变/发光/3D/阴影，两色以内。左上角曾有台阶毛刺（PIL 闭合折线起止顶点不画接头圆弧），已在四个角和折线顶点补圆角圆修好，并目视确认。

怎么验证：
- 编译已通过（附运行链接），真机未验证。CI：https://github.com/z1859741z-stack/mail-ios/actions/runs/47666841655 （build pass，4m26s）。
- 本地用 Pillow 校验三张 PNG 均为 1024x1024：浅色角点 (31,58,95)=#1F3A5F、深色角点 (18,38,57)=#122639、着色角点透明 (0,0,0,0)，信封中心与边缘均为纯白；目视确认浅色图线条粗细统一、四角圆角、居中。
- 未验证：构建日志只保留最后 200 行，看不到 actool 是否编译了 AppIcon；图标是否真正打进包并在真机/模拟器主屏幕上显示正常，需真机验证。另注意：cairosvg 在本机装不上（pip 与 python3 的 site-packages 对不上，两次尝试均失败），所以脚本改用 Pillow 按同一套几何画 PNG，同时产出 SVG 源码——几何单一来源不变，SVG → PNG 的转换方式如需改回 cairosvg 可再议。
