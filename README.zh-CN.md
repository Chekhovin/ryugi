<p align="center">
  <img src="assets/logo/artideck-wordmark-light.svg#gh-light-mode-only" width="240" alt="Artideck">
  <img src="assets/logo/artideck-wordmark-dark.svg#gh-dark-mode-only" width="240" alt="Artideck">
</p>

<h1 align="center">Artideck — 给编程 Agent 的可视化 Artifact，你来挑，它来做。</h1>

<p align="center"><i>原名 Ryugi（流儀）</i></p>

<p align="center"><a href="README.md">English</a> · <b>简体中文</b></p>

<p align="center">
  <img src="docs/images/hero.webp" alt="终端里让 Claude Code 画几个通知设置页方案；三个布局实时渲染到 Artideck 画板上，用户选中推荐方案并提交，终端收到 q1 → b，随后做好的页面摆在定稿设计旁边，用户点击通过">
</p>

让编程 Agent 做一个设置页，通常你会收到三段文字，分别描述三种布局方案。你得一边读一边脑补它们长什么样，再打字回复「选第二个，但要带标签页」。

用了 Artideck，Agent 会直接把三种布局画出来，并排摆在你的浏览器里。点选你看中的方案，在不对劲的地方钉一条批注，Agent 就会照着实现。做完之后，成品页面会摆在你选定的设计旁边，满意就点通过，不行就打回重改。

Agent 画出来的一切都是你项目里的普通文件。所有内容由一个本地服务打开，不需要账号，只有你主动发布时才会变成一条分享链接。

```bash
npx artideck install
```

如果你想让 Agent 帮你装，把下面这段话直接发给它，它会在动手前先问你的选择：

```text
请从 https://github.com/Innei/artideck 安装 Artideck。按照 README.zh-CN.md 中「让 AI Agent 帮你安装」的步骤操作，在运行任何命令前先问我想要哪种安装方式。
```

<p align="center"><sub>支持 <a href="https://artideck.dev/for/claude-code">Claude Code</a> · <a href="https://artideck.dev/for/codex">Codex</a> · <a href="https://artideck.dev/for/cursor">Cursor</a> · <a href="https://artideck.dev/for/gemini-cli">Gemini CLI</a> · <a href="https://artideck.dev/for/opencode">OpenCode</a> · <a href="https://artideck.dev/for/copilot-cli">Copilot CLI</a> · Pi · <a href="https://artideck.dev/for/antigravity">Antigravity</a> · Kimi Code · Qwen Code · Devin · Droid</sub></p>

<p align="center">
  <a href="docs/install.md">支持的 Agent 工具</a> · <a href="docs/artifacts-cli.md">CLI</a> · <a href="docs/workflow.md">完整流程</a> · <a href="https://artideck.dev/vs/claude-artifacts">对比 Claude Artifacts</a> · <a href="https://artideck.dev">Artideck Cloud</a> · <a href="https://discord.gg/gfurvXWtx">Discord</a>
</p>

## Agent 能画的九种格式

一共九种格式。看图比读字更快的时候，或者你直接开口要的时候，Agent 会挑最合适的一种来画。

### [画板（Artboard）](https://artideck.dev/formats/artboard)

**当一个界面不止一种做法时。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/artboard-dark.webp">
  <img src="docs/images/artboard-light.webp" alt="画板上一组三个通知设置页布局方案，按事件分列的网格方案标有推荐并已被选中，旁边贴着说明理由的便签，底部轮次栏显示已选 1/1 和提交按钮">
</picture>

Agent 把每个方案并排画出来，标出它推荐的那一个，再贴一张便签写明理由。你在每组里选一个，想改哪块就钉条评论，点「提交」把这一轮的决定发回给 Agent。

### [文档（Document）](https://artideck.dev/formats/document)

**当要拍板的是结构、架构或方案取舍时。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/document-dark.webp">
  <img src="docs/images/document-light.webp" alt="一份通知设置设计文档：行内提问已回答为「每日汇总」，附有指向选定画板的链接，右侧批注栏里有一条来自 Claude Code、标着「等你回复」的评论">
</picture>

一份把待定问题直接嵌在正文里的设计文档，还附着关联画板的链接。你可以在原地回答问题、选中某句话评论，或者干脆自己改正文。你和 Agent 的修改会实时合并，互不打断。

### [白板（Whiteboard）](https://artideck.dev/formats/whiteboard)

**当模块和流向还没定型时。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/whiteboard-dark.webp">
  <img src="docs/images/whiteboard-light.webp" alt="一块白板，上面画着 Agent 梳理的投递流程——事件、队列，再到邮件汇总、推送和站内信——用户画了个框问「需要限流吗？」，旁边是 Agent 的回复">
</picture>

你和 Agent 在同一块画布上一起画。圈出你随手画的某个部分提个问，Agent 的回答就会直接出现在你的草图旁边。

### [HTML](https://artideck.dev/formats/html)

**当需要反复微调某个组件、字号体系或动效时。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/html-dark.webp">
  <img src="docs/images/html-light.webp" alt="开关弹簧动效的调试台：可调刚度、阻尼和质量参数，配有两个可点击的开关和实时绘制的收敛曲线，标出稳定时间与过冲量">
</picture>

一个带着真实控件的单页调试台。你调好的参数会被记住，就算 Agent 重写页面也不会被冲掉。

### [幻灯片（Slides）](https://artideck.dev/formats/slides)

**当内容要拿去讲给别人听时。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/slides-dark.webp">
  <img src="docs/images/slides-light.webp" alt="一套六页的通知设置演示文稿：主舞台展示观点页「默认每日汇总，紧急消息才即时推送」，底部是缩略图胶片条，顶栏有全屏演示和演讲者模式按钮">
</picture>

Agent 会按你的浅色或深色风格写好整套幻灯片。可以全屏直接开讲，也可以开演讲者模式，在自己的屏幕上看着备注和下一页。点一下页面就能自己改字或挪动模块。

### [报告（Report）](https://artideck.dev/formats/report)

**当答案是一组数字时：每周提交数、各版本包体积、性能基准。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/report-dark.webp">
  <img src="docs/images/report-light.webp" alt="一份 Ryugi 增长报告：顶部是 npm 下载量、发版数和提交数的指标卡片，下方是 Star 趋势区，滑块将统计窗口设在 36 天并绘制总 Star 折线图">
</picture>

每个数据源都是报告目录里的一段脚本，运行后输出 JSON。页面据此渲染出指标卡、表格和图表，还带滑块和开关方便切分数据。点刷新就会在你的机器上重跑脚本。评论可以直接钉在某一行或图表上的某一个数据点上。

### [分镜（Storyboard）](https://artideck.dev/formats/storyboard)

**当你在做产品视频时：发布短片、教程或功能演示。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/storyboard-dark.webp">
  <img src="docs/images/storyboard-light.webp" alt="一条九镜头发布短片的分镜编辑器：左侧是镜头列表，上方监视器正带字幕预览第一个镜头，下方是包含字幕、叠加层、画面、旁白、配乐和音效的多轨时间轴">
</picture>

Agent 按顺序写好每个镜头的画面内容和旁白，还没开录就能带字幕先放一遍看节奏。接着你可以在编辑器里精剪，在字幕、叠加层、画面、旁白、配乐和音效的多轨时间轴上调好，再直接导出。

### [表格（Table）](https://artideck.dev/formats/table)

**当你有一批记录需要逐条拍板时：Issue 分诊、评测结果、发版检查清单。**

Agent 负责维护数据行，由你来做决定。列类型（文本、数字、单选、成员、日期、链接）定义在 `columns.json` 里，每条记录对应 `rows.jsonl` 中的一行。改一个单元格或切换一个选项，页面上的合计与汇总会立刻重算，Agent 也能直接读到你改了哪几行。

### [验证（Verify）](https://artideck.dev/formats/verify)

**当活干完了，该你拍板看对不对版时。**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/verify-dark.webp">
  <img src="docs/images/verify-light.webp" alt="一组对比验收视图：左边是定稿的按事件分列网格设计，右边是实际做出来的设置页，组标题上带着通过和打回按钮">
</picture>

做好的页面直接摆在你批准的设计旁边。对版就点通过，不对就打回并写明差在哪里。

截图看不出来的部分，会放进验证报告里：Agent 每跑过一项检查（测试结果、接口返回、数据迁移行数）就占一行，点一下就能展开原始输出，同时还会列出哪些项没法验证、为什么没法验证。你从头到尾过一遍，逐条选择通过、打回或豁免。

## 你的回应怎么回到 Agent 手里

你的选择、批注、修改和验收结论都会和作品保存在一起，所以 Agent 读到的是你确切选了什么、指在哪里。它什么时候能看到，取决于你用的 Agent 工具：

- **Claude Code、Codex 和 Antigravity** 会自动收到。在 Codex 里，去 `/hooks` 信任 Artideck 的 hooks 就会生效。Agent 会按评论修改并在评论下回复，页面就在你眼前实时更新。
- **Cursor、Gemini CLI、OpenCode、Copilot CLI 等其他工具** 需要你开口让它读，比如发一句「读一下我在设置画板上的评论」。

## 作品库

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/library-dark.webp">
  <img src="docs/images/library-light.webp" alt="作品库界面：左侧是项目列表，右侧展示当前项目的类型筛选、搜索栏，以及幻灯片、白板、画板、文档和 HTML 调试台的缩略图卡片">
</picture>

```bash
npx artideck
```

一个本地服务就能列出你这台电脑上所有项目的全部作品，支持搜索和 `⌘K` 快速跳转。不依赖 Agent 会话，重启之后链接照样有效。想分享给别人时，执行 `publish` 就能生成一条 [Artideck Cloud](https://artideck.dev) 链接。

如果你不装任何 Agent 插件，只想保留一个常驻的 `adeck` 命令：

```bash
npx artideck install --mode artifacts --harness none
adeck
adeck /path/to/project
```

需要 Node.js 20.12 或更高版本。安装程序会把运行时存放在 npx 缓存之外，创建 `~/.local/bin/adeck`（Windows 下是命令垫片）并打印适合你 shell 的 PATH 配置。也可以直接用 `npm install -g artideck` 安装，后续走 npm 更新。`adeck update` 会一并更新 CLI 和已安装的插件，`adeck doctor` 用来检查安装状态，`adeck uninstall` 会清理安装的文件但保留你的作品。完整命令见 [CLI 指南](docs/artifacts-cli.md)。

为了统计安装数，安装程序和第一次启动 `adeck` 时各会向 Artideck Cloud 发送一次匿名记录：一个随机的安装 ID、版本号和你选的 harness，不含你本人、你的项目或作品的任何信息。设置 `ARTIDECK_TELEMETRY=0` 或 `DO_NOT_TRACK=1` 即可关闭。登录 Artideck Cloud 时，同一个安装 ID 会随登录发送并与你的账号关联，这一点不受上面的开关影响。

## 只装作品，还是用完整流程

安装时向导会让你二选一：

- **仅作品**（`--mode artifacts`）：只包含九种作品格式和批注回传闭环，不改变你 Agent 原来的规划和写代码方式。发一句「给我画三个设置页布局方向」，画板就会打开。
- **完整流程**（`--mode full`）：除了作品格式，还会装上一套技能，陪你把每个任务从想法一路做到验收落地。发一句「做一个 React 待办清单」，Agent 在写第一行代码前就会先打开画板。

```mermaid
flowchart LR
  I[想法] --> B[头脑风暴] --> A[作品] --> S[Spec] --> T[实现] --> V[验收] --> L[合入]
```

在完整流程里，Agent 会根据任务体量自己判断需要多重的流程。你在画板上选中的方案就是设计稿，当轮就会直接开始实现；只有确实需要时才写 Spec 文档，也只在只有你能拍板的问题上停下来等你。它会用测试驱动开发，在上下文压缩时持续记录自己的关键决策，合入前对分支做一次全新视角的审查，最后告诉你如何落地合入。[查看工作原理](docs/workflow.md)

以后随时可以切换：`adeck install --mode full --harness codex,pi`（或者 `--mode artifacts`）。

## 支持的 Agent 工具

插件自带启动器，只需要 Agent 运行环境里有 Node.js 和 npm。首次使用时会自动下载 `artideck`，并按版本缓存在 `~/.cache/ryugi/artifacts/` 下。它每天最多检查一次更新，离线时也能直接复用本地缓存版本，所以只有第一次运行需要联网。

### Claude Code 设置

Claude Code 自带云端托管的 Artifacts，而 Artideck 把作品以本地文件的形式留在你的仓库里（[Artideck 对比 Claude Artifacts](https://artideck.dev/vs/claude-artifacts)、[在 Claude Code 中使用 Artideck](https://artideck.dev/for/claude-code)）。如果想关掉自带的托管 Artifacts，在 `~/.claude/settings.json` 顶层加上这一项即可，其他配置保持不变：

```json
{
  "disableArtifact": true
}
```

### 其他工具

| 工具             | 安装命令                                                                                                                           |
| ---------------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| Antigravity      | `agy plugin install https://github.com/Innei/artideck`                                                                             |
| Codex、Cursor    | 将本仓库添加为本地插件源（[详情](docs/install.md#codex-cursor)）                                                                   |
| Devin CLI        | `devin plugins install Innei/artideck`                                                                                             |
| Factory Droid    | `droid plugin marketplace add https://github.com/Innei/artideck`，然后 `droid plugin install adeck@artideck`                       |
| Gemini CLI       | `gemini extensions install https://github.com/Innei/artideck`                                                                      |
| Kimi Code        | `/plugins install https://github.com/Innei/artideck`                                                                               |
| OpenCode         | [.opencode/INSTALL.md](.opencode/INSTALL.md)                                                                                       |
| Pi               | `pi install git:github.com/Innei/artideck`                                                                                         |
| OMP              | `npx artideck install --mode artifacts --harness omp`，或 `omp plugin install https://github.com/Innei/artideck`（完整流程）       |
| Qwen Code        | `qwen extensions install Innei/artideck`                                                                                           |
| Hermes Agent     | `hermes plugins install Innei/artideck --enable`                                                                                   |
| Muse             | `muse plugins install ./`，然后 `muse plugins approve adeck`                                                                       |
| DeepSeek Harness | `dsh plugin --profile <profile> add github:Innei/artideck#path:.dsh`（[详情](docs/README.dsh.md)）                                 |

各工具的更新方式与注意事项见 [docs/install.md](docs/install.md)。

## 让 AI Agent 帮你安装

本节是写给负责执行安装的 Agent 看的。

1. **先问清楚对方想装哪种，等回复后再动手。** 不要替对方做决定，也不要默认选完整流程——很多人只需要作品功能。
   - **仅作品**（`--mode artifacts`）：包含画板、文档、白板、HTML 调试台、幻灯片、报告、分镜、表格和验证页，以及评论回传。当你要求或看图比看字更快时，Agent 会打开对应作品；原有的规划和写代码方式不变。
   - **完整流程**（`--mode full`）：包含全部作品格式，外加一套串联头脑风暴、Spec、开发实现、验收和 worktree 的工程流程技能。它会主动触发：发一句「做一个 React 待办清单」，就会在写代码前先展开头脑风暴并打开画板。

   如果对方拿不准，建议先选「仅作品」；以后想切，用同样的命令换另一个模式就行。

2. **确定目标工具**：默认选你当前所在的工具，除非对方另行指定。可选目标：`claude-code`、`codex`、`cursor`、`gemini`、`opencode`、`pi`、`omp`、`copilot`、`agy`（多个用英文逗号分隔）；`none` 表示只安装 `adeck` 命令。
3. **检查 Node.js 版本**：运行 `node --version`，确认不低于 20.12。
4. **传入明确参数运行安装程序。** 交互向导需要终端输入，所以请显式传入两个参数并加上 `--yes`：

   ```bash
   npx artideck install --mode artifacts --harness claude-code --yes
   ```

5. **检查安装结果**：运行 `adeck doctor`。如果 `adeck` 还没进入 PATH，把安装程序打印的 PATH 配置说明转告对方。
6. **告知收尾步骤**：重启一个新的 Agent 会话。在 Codex 中，需要在 `/hooks` 里信任 Artideck 的 hooks。在 Claude Code 中，可以询问对方是否要在 `~/.claude/settings.json` 里加上 `"disableArtifact": true`（[原因](#claude-code-设置)）；仅在对方同意后再修改，并保留原有配置。

Devin、Droid、Kimi Code、Qwen Code、Hermes Agent、Muse 和 DeepSeek Harness 不在安装器目标列表中。它们在[其他工具](#其他工具)里的插件命令装的都是完整流程，没有「仅作品」选项；运行前请先说明并让对方确认。

## 致谢

本项目基于 Jesse Vincent 与 [Prime Radiant](https://primeradiant.com) 开发的 [Superpowers](https://github.com/obra/superpowers) v7.0.0 分支演进而来（见 [UPSTREAM.md](UPSTREAM.md)）。欢迎提交 [Issue](https://github.com/Innei/artideck/issues) 和 PR，贡献规则见 [AGENTS.md](AGENTS.md)。如有疑问、配置问题或想体验早期版本，欢迎加入 [Discord](https://discord.gg/gfurvXWtx)。

## 许可协议

技能、各工具集成与文档采用 [Artideck License 1.1](LICENSE)——可自由使用、修改与再分发，但有两项例外：附表 A（Schedule A）列明的受限主体（腾讯、阿里巴巴、字节跳动、百度、华为、小米、美团、京东、拼多多、网易、快手、滴滴、蚂蚁集团、科大讯飞、商汤，以及 WorkBuddy、Qwen、Qoder、Trae 等产品）及其员工可以在内部工作中使用和修改这些技能，但不得将其上架插件市场、集成到对外产品中，或用于为他人训练模型；此外，任何主体均不得抓取这些技能并收录到插件市场中。本协议属于源码可用（source-available）协议，而非开源许可证；源自 Superpowers 的内容以及 2026-11-04 之前的贡献仍适用 MIT 协议（见 Exhibit B）。

发布在 npm 上的 [`artideck`](https://www.npmjs.com/package/artideck) 应用为专有软件（npm `license`：`UNLICENSED`），不包含在本仓库中。1.51.2 及更早版本曾以 AGPL-3.0-only 发布。
