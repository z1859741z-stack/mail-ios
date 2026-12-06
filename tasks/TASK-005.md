status: doing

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
