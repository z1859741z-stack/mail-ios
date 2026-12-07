status: todo

# TASK-060 写信：全部回复时原信抄送人进抄送栏（等 Hark 定）

背景：TASK-057 加了抄送/密送栏，但全部回复（TASK-031）现在还是只把
原信 To 放进收件人，原信的抄送人没进抄送栏：回一封全员在抄送里的信，
抄送的人收不到回复。

## 要做
1. 等 Hark 在 TASK-057 汇报里定：全部回复时原信抄送人要不要进抄送栏。
2. 如果定进：`ComposePrefill` 加 `ccRecipients` 字段，`MessageDetailView.makePrefill(.replyAll)`
   把 `detail?.cc` 里除自己、除发件人、除已进收件人的地址放进抄送（和现有 To
   的去重写法一致）；`ComposeView.loadDraftIfNeeded` 预填时恢复抄送并展开抄送栏；
   草稿已存抄送，不用另加。
3. 如果定不进：把本任务改成 blocked / 关闭，理由写进汇报。
4. 只动全部回复；单人回复、转发不动。

## 验收标准
- Hark 定了进：全部回复一封带抄送的信，抄送栏里有原信抄送人（除自己），发出后他们能收到。
- Hark 定了不进：本任务关闭，不留尾巴。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
