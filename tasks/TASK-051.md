status: review

# TASK-051 详情页：长正文滚动后出现「回顶部」按钮

背景：详情页正文是整页滚动的 WebView/长文本，读完一封长邮件想回顶栏要点很久。现查 MessageDetailView 与 InboxView 里都没有回顶部（无 ScrollViewReader / scrollTo），长正文只能手滑回去。

## 要做
1. 详情页正文滚过一屏（阈值由实现定、写进汇报）后，右下角出现一个「回顶部」玻璃圆按钮（和顶栏圆按钮同一样式，40 圆）；点后平滑滚回顶部，按钮消失。
2. 按钮不挡底部操作栏与正文内容；短正文（不用滚）不出现。
3. CI 绿，不加依赖；用户可见文字一律中文（按钮用图标 + 无障碍标签）。

## 验收标准
- 长正文往下滚后按钮出现，点后回到顶部，按钮消失。
- 短正文全程不出现按钮。
- 底部操作栏点按不受影响。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无

改了哪些文件：
- Features/Inbox/../Message/MessageDetailView.swift（Features/Message/MessageDetailView.swift）：body 包一层 ScrollViewReader；内容 VStack 加 `.id("top")`；现有 onScrollGeometryChange 扩展——滚过一屏后 `showScrollTop = true`；新增一个 onScrollGeometryChange 跟踪 `visibleRect.height` 存可见高度；新增 `backToTopButton(proxy:)`：右下角 40 圆玻璃按钮（ThemeSize.roundButton + adaptiveGlass 圆形，和顶栏圆按钮同一样式），图标 + 无障碍标签「回顶部」，无文字，点后 0.3 秒平滑滚回顶部；放在底部胶囊上方（bottom 92），不挡操作栏和正文。
- 阈值（实现定）：滚动区可见高度（约一屏），不写死点数；默认值 800，几何回调一跑就更新成真实可见高度。短正文滚不到一屏，按钮不会出现。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47782992812/job/146506232647（build pass，6m15s）
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机）：长正文往下滚后按钮出现，点后回到顶部、按钮消失；短正文全程不出现；底部操作栏点按不受影响。
- 已知小点：2 秒自动消失的 toast（bottom 96）和按钮（bottom 92）同处右下高度带，超宽 toast 可能短暂贴到按钮边上；toast 2 秒就消失，不挡操作栏和正文，先不处理。
