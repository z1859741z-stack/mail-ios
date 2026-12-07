status: later

# TASK-069 小组件（Widget 稿，等伊森定）

设计稿：docs/design/v2/（先读 HARK-NOTES.md，v2 稿 > SPEC）。照稿子 CSS 的颜色、字号、间距做，浅色深色都要对；演示数据可用稿子里的虚构人名。CI 绿、不加依赖、用户可见文字中文、REGRESSIONS 全部不能回归；改动若碰到 ipa.yml 现有拦截（如 R13 的 headerRowID）只能改写成等价检查，并在 PR 首行写「给 Hark：」等 Hark 合。汇报里附模拟器截图与稿子对照，真机未验证写明。

## 要做
新加 WidgetKit 扩展：中号 3 封未读、小号 1 封、空状态「都看完了」。需要新 target，Hark 未批准前不领。

## 验收
- 模拟器截图和对应 .dc.html 摆在一起看，布局、颜色、字号一致（浅色+深色）。
