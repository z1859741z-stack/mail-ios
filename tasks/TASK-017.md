status: doing

# TASK-017 演示模式（默认开，用虚构邮件，不显示伊森真实内容）

> 伊森 2026-12-07 02:07 定，隐私硬性要求，**最高优先级，必须进下一版 IPA**。规则见 docs/design/SPEC.md「演示模式」。可与 TASK-015 并行（本任务只动数据层 + 设置开关，别碰底部导航）。

1. 新建虚构数据集（约 30 封，规则见 SPEC），替换/扩充现有 MockMailProvider；不要出现 FastFox、xu xiao 等任何真实内容。
2. UserDefaults 键 `demoMode`，默认 true；为 true 时 MailStore 只用虚构数据，不连网、不读 SwiftData 里的真实缓存。
3. 问候语在演示模式下不带真名。
4. 设置入口暂时没有的话，在账号页放一个开关「演示模式」。
5. CI 绿，不加依赖。
