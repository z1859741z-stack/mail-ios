status: paused

# TASK-009 云端翻译：免费、强、无需下载语言包

> 2026-12-07 00:28 伊森：翻译线先放一放，Muse 不要领。隐私方案（默认本机、云端手动+脱敏）待伊森定。

伊森 2026-12-07：「用免费强大的云端翻译，直接翻译，无需下载」。Hark 选型（2026-12-07 核对）：
- 腾讯云 TMT 文本翻译已停止新用户、停发免费包 → 不用。
- **主力：智谱 BigModel `glm-4.7-flash`**，官方定价 0 元（输入输出都免费，仅限并发），国内直连无需代理，OpenAI 兼容：`POST https://open.bigmodel.cn/api/paas/v4/chat/completions`，Header `Authorization: Bearer <key>`。若该型号报不存在，退到 `glm-4-flash-250414`（同样免费）。不要写任何收费型号（GLM-5.x、*FlashX*）。
- **兜底**：现有 Apple Translation 设备端（无网或无 key 时）。

## 要做
1. `TranslationProvider` 协议，两个实现：`ZhipuProvider`（默认）、`AppleOnDeviceProvider`（兜底）。设置里可切换、可填/清除智谱 API Key（存 Keychain，不进日志，不进仓库）。加一个「通用 OpenAI 兼容」选项（Base URL + Key + 模型名），以后换别家免费模型不用改代码。
2. 翻译方式：把邮件正文 HTML 的可见文本节点抽出来分段（每段 ≤ 3000 字），并发 ≤ 2，系统提示要求「只输出译文、保留编号顺序、不解释」，按编号写回节点 → 保留原排版和图片。主题一并翻译。目标语言默认简体中文，源语言自动；已是中文的段落跳过。
3. 结果按邮件 ID+目标语言缓存到本地，再点不重复请求。
4. 失败处理：429/超时自动退避重试 2 次，仍失败就自动切到设备端并轻提示「已用本机翻译」；无 key 时第一次点翻译弹出简单引导（去 bigmodel.cn 注册→API 密钥→粘贴）。
5. 详情页顶栏翻译按钮接这个（与 TASK-008 一起或其后）。
6. 不加第三方依赖，用 URLSession。

## 验收
- CI 绿；单测：HTML 分段/写回保持标签结构；mock 429 走重试再降级。
- PR 描述写清：伊森需自己在 bigmodel.cn 用手机号注册并实名、创建 API Key，填进 App 设置。

## 给 Hark：
- 选型已由 Hark 拍板，Muse 可自合并。
