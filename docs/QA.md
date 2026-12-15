# 0.5.0 课堂试玩验收

验收对象为《The Static Sea》第三集《潮汐环礁》。本版于 2026 年 12 月 13 日开始验收，12 月 14 日重新构建并复验。交付物可从[试玩页](../build/Play%20Tidewatch.html)按平台查看，实际字节以 [SHA-256 清单](../build/Tidewatch-0.5.0-SHA256SUMS.txt) 为准。[开发指南](DEVELOPMENT.md)列出了复验命令。运行日志和测试截图在本机 `build` 下。旧版数据单独放在 [0.4.0 记录](QA-0.4.md)。

## 如何看这次结果

- **原生游戏**和**离线语音课堂**使用同一份关卡内容。两套输入、进度和界面分别验证。课堂版的发言需要轮流进行，录音窗口由绿灯表示。标准游戏无需麦克风。
- 所有自动化发言都使用合成声音、虚拟音轨和隔离的测试班。游戏的图像、音频处理、模型和存档走实际代码。模拟日期的时钟只用于核对复习排程。实际时间的耐久测试另列。
- 本次没有使用学生资料、真实学生麦克风、真实付费 API 或公开发行渠道。能通关、能把话题拉回任务和能按席号记分分别验收。判断真实学习效果需要现场带班、独立迁移题及延迟复测，见[课程安排](COURSE.md)。

## 游戏、渲染与普通课堂

| 检查 | 实测结果 | 可复查的证据 |
|---|---|---|
| 纯源码复验 | 将本次暂存的源码单独解到空目录，无引擎导入缓存、构建产物或项目内依赖。Godot 4.7.2 从头导入并通过 `tools/test.sh fast`。旧测试在没有 Web 包时跳过两项，导致整组验收失败。现在只替换生成的 HTML，两项都检查实际课堂逻辑。带网页和不带网页的场合均为 25 项通过，无跳过 | `build/qa/clean-source-run.log`、`build/qa/clean-intent-before.log`、`tests/launcher.py` |
| 原关卡一致性 | Godot 4.7.2 stable 导入和编译。核对第三集天气与旧网页引擎的种子、选项和预测结果 | `tools/compare-season.mjs`、`build/qa/final-extended.log` |
| 玩法和课程规则 | 预测 153、航行 8,821、异常状态 85、调查 11,769、装货 4,800、试航与教学 26,490、岛屿课程 129,841 项通过 | `build/qa/final-endurance.log` |
| 对话与画面衔接 | 主线 44 个阶段共 1,759 轮，12,978 项。岛屿课 24 节、36 次航行、1,499 轮，含真实绘制的检查 15,480 项。均无报错 | `tests/helm.gd`、`tests/school.gd`、`build/qa/final-extended.log` |
| 操作和分辨率 | 主线、调查和短航道共 24 种组合，本轮 47,997 项检查。主线从 1 到 10 席。另查 800×450、1024×768、1920×1080 和 1680×720 等窗口 | `tests/playthrough.gd`、`build/qa/final-extended.log` |
| 单项复测 | 四个班切换 1,345 项、模拟单手柄 10,189 项、回放 1,451 项、船坞 1,285 项、烟花边界 36 帧 | `build/qa/final-extended.log` |
| 原生连续开课 | 同一进程交替 1、5、10 席，连续 24 局，53,182 项检查。每次结束 120 个节点，孤立节点 0。加速模拟 7,264 秒，最后回港时约 113 秒 | `build/endurance/loops.json`、`build/qa/final-endurance.log` |
| 普通班断网一小时 | 五席 Web 游戏加载后从第 7 秒到第 3,617 秒断网。82 条进度事件。重新载入后报告区域逐像素对比，差异 0，未报错。渲染进程 RSS 采样范围约 871 至 1,122 MiB | `build/class050-offline-release/result.json`、`build/qa/final-offline-hour.log` |

## 全英文教学与语音

课堂界面、字幕、录音、操作卡、复核表、教师手册、课程安排和讲义使用英语。教师选择席位与班组后才开麦。离线识别用 `ggml-base.en.bin`，另配 Silero 语音活动检测。没有切换语言的菜单。非拉丁文字的回答会收到英文引导，要求成人帮助的表达优先转交。这里检查的是产品的教学语言与输入路径，无法靠字符或固定英语模型准确识别所有语言。

| 检查 | 可复查的结论 | 本机证据 |
|---|---|---|
| 词义和追问 | 34 个词各一条释义和一个生活例子。912 个文字问法。8 种状态下 400 次请求，核对同一席位、重读、换例子、拒绝代答与人工接手 | `tests/word_help.py`、`tests/school.gd` |
| 重听与慢读 | 在虚拟麦克风说 “Could you repeat the question more slowly?”，游戏中的同题依次为常速 4.55 秒、慢速 5.65 秒、常速 4.55 秒。词义并接原题后慢读从 9.35 秒变为 11.45 秒。9 段实际输出与对应文件波形相关值为 0.954 至 0.960。说话席位、题目和选择不变。原生版 F2 同样能选慢读 | `tests/pace.mjs`、`build/qa/release-pace.log`、`build/qa/listening-pace-release/speech-gaps.json`、`tests/radio.gd` |
| 不同混音采样率 | 使用正式本机课堂包，每组各做 6 次请求，对照实际录到的 9 个语音片段。44.1 kHz 组的声音起始间隔为 691 至 853 毫秒，中位数 768.5 毫秒。48 kHz 组为 734 至 887 毫秒，中位数 784.5 毫秒。教师音轨和原录音相关值分别为 0.893 至 0.987 与 0.954 至 0.961。只改本次测试页的采样率 | `build/qa/classroom-mix44100.log`、`classroom-mix48000.log`、`build/qa/listening-pace-release-{44100,48000}/speech-gaps.json` |
| 从学生说完到听见老师 | Mac 课堂包做 6 次重听、慢读、词义和例句请求。按合成学生音轨最后一段声音至实际混音中 Pixel 第一段声音估计，96 kHz 混音下间隔 703 至 873 毫秒，中位数 764 毫秒。9 个语音片段与源文件的波形相关值为 0.954 至 0.960。录制总时长与页面计时差 4 毫秒。另测开发版为 720 至 889 毫秒。两组均保留原题和当前席位。本项不含现场拾音、外放和回声 | `tests/pace.mjs`、`build/qa/listening-pace-release/speech-gaps.json`、`build/qa/release-pace.log`、`build/qa/development-pace.log` |
| 同样的 50 句英语录音 | 引入课内词汇二次识别前，美式和英式合成提问分别直接命中 43 句和 45 句。调整后两组均直接命中 48 句。备用 CPU 也为 48 句。都未把问句变成选择或行动。这个集合用于开发，不能当作未见过的学生口音准确率 | `build/qa/words-before/`、`build/qa/synthetic-words/` |
| 课堂范围 | 选配的本机 Qwen 开发版测试 28 条英文表达。其中 15 次实际调用本机分类模型，其余由课堂规则处理。7 个题外问题均回到课堂。用过去比赛预测下一场会引出类比，问球员排名会回到任务。询问为什么会有不同结果时不改航线。说出与日志不一致的选择时保留原选项，求助成人时转交 | `tests/tutor_scope.py`、`build/qa/tutor-scope-final.log` |
| 个人解释 | 616 个英文用例，含否定、犹豫、两次转写冲突与题外同词。各用美式、英式、CPU 备用路径听 186 句合成陈述，未发现判反。遇到不清楚的表达会请原席位重说 | `tests/teacher_language.py`、`tests/teacher_speech.py`、`build/qa/radio-meanings.log`、`radio-meanings-uk.log`、`final-teacher-cpu.log` |
| 游戏口令 | 62 条驾驶和主线表达与 31 条岛屿课表达中，87 条直接匹配，2 条要求确认，4 条重说。40 条非人声被过滤 | `build/qa/radio-actions.log`、`radio-observation.log` |
| 装货时没听清 | 首次单人测试的第三次装货连续四遍 “Two crates” 都被请回原题。只改提示后，另一轮在第 81 次发言达到 5 次重说，未通过。现在仅将已观察到的短暂安静开头补到 160 毫秒，语音活动检测仍接收原信号。7 条口令各按 4 毫秒间隔从 0 到 196 毫秒起播，共 350 次。“Two crates” 从 47 次直接、1 次确认、2 次重说变为 49 次直接、1 次确认。“I choose two crates” 50 次都直接通过。50 次越界请求都被退回。没有误投 | `build/qa/first-freight/{,rephrase/}result.json`、`tests/voyage_replies.py`、`build/qa/speech/voyage-replies.json`、[再说一次](../build/voyage-voice-en-english/ask-for-number.png) |
| 绿灯后的短回答 | 两种英语合成声线，各 23 条表达，12 个开口时刻，共 552 次。直接 505、确认 18、正确退回范围外的数量 24、请重说 5 次。5 次来自英式样本 “Old wind” 4 次、“No crates” 1 次。24 次 “Pause the game” 都得到暂停。读成 “Cause the game.” 时仅整个句子匹配才能暂停。不得把这些结果当作真人准确率 | `tests/onsets.py`、`build/qa/final-onsets.log`、`build/qa/speech/onsets.json` |
| 模拟环境 | 93 条合成口令各测两次。20 dB 的模拟近桌场景为 83 次直接、2 次确认、8 次重说。10 dB 与更长反射的模拟大厅为 81、4、8。没有意外改变选择、路线或速度。信噪比按整段合成样本计算，无法外推到真实教室 | `tests/room_noise.py`、`build/qa/final-noise.log` |
| 断开与重试 | 三次中断测试用识别器，前两次切换 CPU 重新启动，原席位重新回答。第三次停麦转文字。没有重发原音频。试麦另验拒绝授权、迟到的授权、失焦、静音、错句、关闭及正式开局 | `build/qa/radio-recovery.log`、`radio-mic-check.log` |
| WebKit 与 Firefox 正式课堂包 | 用 Playwright WebKit 27.2 和 Firefox 155.0 连接同一个 Mac 发放版本，分别完成 Three trips。各 15 次模拟英文发言，30 次本机响应成功，开局后无按键或点击。核对证据解释、航线变化、回港和停麦。WebKit 测试引擎不能替代真实 Safari 设备。初次试验发现 WebKit 的模拟设备对象未保持、Firefox 在空音轨上缺少句尾静音。测试器现在持有固定的替代对象并连续提供零值静音 | `tests/studio.mjs`、`tests/voice_web.mjs`、`build/qa/classroom-{webkit,firefox}-game.log`、`build/studio-en-{webkit,firefox}-classroom/result.json` |
| Mac 课堂包 | 从本机发放的 ZIP 校验并启动。试麦拒绝授权与失焦、单人文字试航、Wind Gap 整课 31 次发言、十席轮换 32 次发言和五席 Twin Beacons 课堂 73 轮均通过。抽查十席首次交接，五席逐轮核对投影。均只显示收到选择，不显示具体答案。仍能听到同学的声音，遇到歧义的确认问句会读出候选项。需独立采样时让学生先写下选择 | `build/qa/final-portable.log`、`packaged-ten.log`、`packaged-five.log`、[十席轮换](../build/studio-crew10/next.png)、[五席报告](../build/lesson-five-en/10-report.png) |
| 任务与座位 | 129 次文字课堂交互。听取词义和例句前后，原题区域逐像素差异 0。五席模拟课 40 次选择，分出独立成功 1 席、借助帮助成功 3 席及待复习 1 席。另跑四岛和四次跨日复习，共 333 轮、160 次作答。均为预设输入 | `build/qa/final-fast.log`、`build/qa/final-term-text.log` |
| 主线口语通关 | 44 个阶段，119 次发言，含 20 次装货、3 次解释和 2 次跳跃。仅开局时同意模拟麦克风，之后全程只用英文声音。故意说一次 “I choose nine crates.”，游戏留在原题，改说两箱后继续。其余发言均无需重说。238 次本机请求全部成功。扣除合成音频时长后到游戏报告新状态，中位数 767 毫秒，第 95 百分位 907 毫秒。含浏览器测试开销，无法直接表示听见下一句的时间 | `build/voyage-voice-en-english/result.json`、`build/qa/final-story.log`、`tests/voyage_turn.mjs` |
| 五席语音主线一小时 | 本机 Mac 课堂包运行 3,612.5 秒。44 个阶段、30 个浮标、310 票，每席 62 票，另有 53 个全班步骤。365 次合成发言含 1 次题外引导、1 次重说。百日检查时未听清 “I am ready.”，原席改说 “Keep sailing.” 后继续。100 次装货全部一次通过。检查沉默提醒、3 次解释、每票的席位和内容、回港停麦。729 次本机请求均成功 | `build/spoken050-current/result.json`、`build/qa/crew-current-hour.log`、`tests/crew_manifest.mjs` |
| 单席语音 | Wind Gap 使用 31 次英文模拟发言，包括跑题、暂停和继续、切换线索、掌舵、询问词义后继续作答、换题再试和回港。62 次本机响应。词义和例句后原题像素差异均为 0。本轮从生成输入到最后一项整套重跑均通过 | `build/qa/final-speech.log`、`build/qa/radio-islands-en.log` |
| 解释没听清时 | 首轮五席语音测试在第四岛重复了 4 次同一句 “Calm wind is missing.”。两次转写不一致，座号和成绩没有改变，但原测试没有换一种说法。现在 Pixel 会说出 “I counted” 或 “We have no record of”，把数字和风名留给学生。词义求助与识别重试分开记录。游戏测试额外核对重说前后的原选项、解释栏、支持标记、座号、当前岛屿和复习课题 | `build/qa/repeat-calm-first/final-term.log`、`build/qa/frame-bench.log`、`build/qa/frame-bench-uk.log`、`tests/school.gd` |
| 八场连续语音课 | 课堂包、五席 D 组。四岛各一节课，另有四次独立复习。页内日期按测试计划推进。160 次选择，文字 333 轮，语音 341 轮。额外 1 轮确认实验和 7 轮重说。7 次重说都由原席位继续，4 次在第四岛，3 次在其复习环节。两种输入分别导出的 8 份 CSV 共 40 对记录，逐对核对选择、解释、支持与复习结论。时间戳不要求相同，复习记录均间隔至少 24 个模拟小时。另用 5 份表现各异的记录核查座位。见[第 5 席重说](../build/qa/simulated-term-current/ask-again.png) | `build/qa/final-term.log`、`build/qa/simulated-term-current/`、`build/qa/simulated-term-now-text/`、`tests/compare_classes.py`、`build/qa/compared-classes.log` |
| 复习时钟 | 复现了上次结束后 23 小时 59 分开课，答题 2 分钟后误标为延迟复习的问题。修复后按开课时刻算，显示为练习，CSV 间隔 23 小时。恰好 24 小时和多 1 分钟都显示延迟复习。旧版缺少开课时间或课中时钟回退时保留成绩，间隔显示未知。十席模拟记录核查最后 12 份、重复上报、按组和人数隔离、临时组与存储写入失败。再从实际课堂走一遍跨界练习，同时保留 Word help 标记，导出同一间隔 | [跨界练习报告](../build/islands-text-en/12-word-report.png)、`tests/islands.mjs`、`tests/logbook.mjs`、`build/qa/review-start-before.log`、`build/qa/review-start.log` |
| 课堂状态 | 初答和后续尝试分开。测验中分别保留词义帮助、题目提示和两者都用的情况。程序帮助、重读和等待不增加支持。未经确认的动作保留，暂停时不能切换航线。24 节岛屿课 14,932 项无界面检查，0 错误 | `build/qa/final-extended.log` |

### 对话计时的复核

开发版有两轮音频从页面加载时开始录制，与页面时钟相差 350 和 352 毫秒，超过 150 毫秒门槛。这两次不用于统计响应速度。保留原始失败在 `build/qa/pace-drift/` 和 `build/qa/pace-drift-2/`。随后分别对齐载入、点 Start voice 之前、每个提问和录制终点。一次复现场景中，启动期间的差值已达 353 毫秒，开课后六个提问的差值为 −2 至 −1 毫秒，结束时 −2 毫秒，解码时长与音频时钟相差 7 毫秒。见 `build/qa/title-pace/speech-gaps.json`。本次用开课前至对话结束的混音衡量实际发声间隔。保留全部提问的计时差，任何一轮偏差超过 150 毫秒均失败。

## 课堂网页的声音占用

在运行一小时的五席语音主线中，修复前的 Chromium 渲染进程常驻内存从 784 MiB 增至 1,752 MiB，采样峰值 1,857 MiB。结束时 JavaScript 已用堆约 15.8 MiB。见 `build/spoken050-release/result.json`。随后固定 Three trips 首题，交替使用常速和慢速，按相同顺序完成 48 次中断、24 次完整文字请求、55 秒等待、24 次模拟口语请求，再关麦、48 次中断和退出。对照使用同一台设备，测试页混音采样率为 96 kHz。浏览器按测试要求执行内存回收，同时使用弱引用统计仍在使用的音频对象。

| 完成阶段 | 旧版仍保留的音频缓冲区数量 | 单独改用流式旁白后 |
|---|---:|---:|
| 开场 | 8 | 6 |
| 第一组中断 | 56 | 6 |
| 文字重听 | 80 | 6 |
| 开麦等待 | 81 | 6 |
| 口语重听 | 105 | 6 |
| 停麦 | 105 | 6 |
| 第二组中断和退出 | 153 | 6 |

退出后，上述音频数据的理论容量分别约为 682 和 130 MiB。两次采样的渲染进程常驻内存分别为 1,435 和 867 MiB。两边用于播放模拟学生输入的缓冲区回收后均为 0。网页端现在只对教师旁白使用流式播放，固定音乐和音效保留原播放方式。见 `build/qa/memory-initial/measurements.json`、`build/qa/memory-stream/measurements.json` 与 `tests/voice_residency.mjs`。常驻内存还包含渲染和其他分配，不能把这些数字直接相加或用于估计所有课堂电脑的配置。

从重新打包的 Mac 课堂启动，按以上顺序单独再测 144 次。8 个回收后采样点均为 6 个缓冲区，渲染进程从 840 到 889 MiB。见 `build/qa/memory-release/measurements.json` 与 `build/qa/memory-release.log`。

再用本次发放版完成一小时的五席主线，全程不主动回收。48 个采样点中，渲染进程常驻内存从 769 MiB 到 988 MiB，峰值 1,072 MiB，结束时 JavaScript 已用堆约 26.4 MiB。上次相同时长测得 1,857 MiB 峰值。两轮的发言重试次数不同，不能把内存差完全归因于一项改动。这是在这台 Mac 上的测量，其他设备和更长课堂仍需实测。见 `build/spoken050-current/result.json` 的 `profile`。

## 声音和教学材料

1. 将 15 条音乐与有音高的提示音解码后，和重新生成的 432 Hz、440 Hz 两份音源逐样本比对。15 条都匹配 **A4 = 432 Hz** 版本。另有 4 条浪、雨、落水和雷声音效，在两次调音下不变。342 句英语分别合成常速和慢速两版，约 1,602.9 秒和 1,999.6 秒。台词、数字和英文转写逐一比对，慢速与常速时长比的中位数为 1.248。慢读有独立的口型包络，保留语调。全部 703 个文件通过解码和清单检查。详见[逐项清单](../output/Tidewatch-tuning.csv)、`build/qa/final-tuning.log` 与 `build/qa/final-voices.log`。
2. 备课演示直接录制双灯岛，使用模拟学员。短片约 2 分 15 秒，完整课约 4 分 23 秒。两个视频分别核对 42 和 88 段英语字幕，标明讲话者。35 段 Pixel 和 25 段学员原声分别对照最终音轨。封装前后视音频流的校验值相同。见 `build/qa/film-captions.log`。片中用单席模拟课堂流程，不能由片长推算多人课堂用时。
3. [独立复核页](../output/teacher/Tidewatch-review.html)覆盖四岛各三道生活题。核对 11 种窗口宽度、课前与课后对调、座次配对、23 小时 59 分钟与 24 小时的分界、文件恢复和五人课堂比较。详见 `tests/review.mjs`、`build/qa/review.log`。
4. 教师讲义共 10 页，已逐页渲染检查。复验生成流程时发现两个字重会因生成时刻改变字体时间戳。保留这两个原始生成时间后，两次独立生成结果与交付件逐字节一致。测试缺失与截短的讲义都能触发错误，原文件保持不变。见 `build/qa/print-gate.log`。商店草案附 50 秒游戏实录、9 张原始游戏截图和 8 张商店及库图。上架前的内容披露、实机和平台检查见 [Steam 提交准备](STEAM.md)。
5. 教师 ZIP 解压后检查 166 个文件。Chromium、WebKit 和 Firefox 的离线测试逐个播放 8 条实验语音及 34 组英文解释和例子，词汇两种读法共 136 条，核对 4 个复核入口、2 段演示、17 个章节、12 档宽度及无网络访问。词汇页按主题打印 6 页。见 `build/qa/kit-e2e.log`、`build/qa/teacher_kit-webkit.log` 和 `build/qa/teacher_kit-firefox.log`。

## 发行包与平台

- 标准版五个包覆盖 macOS、Windows x64、Linux x64、Linux ARM64 和 Web。逐个核对 ZIP、启动程序、许可和资源表。每个包内的游戏内容包均有 1,536 项，SHA-256 为 `4b20c9e3e0bbf846ee8e9b406f886f093738ff2649b559591425ea232595a6eb`。见 `build/qa/packages.json`。
- macOS 标准包用 M5 验证原生 ARM64 与 Rosetta 转译的 x86_64。两次使用独立的空用户目录和虚拟音频。主场景、音乐和 OpenGL 均正常载入，系统发送正常退出请求后约 0.6 至 0.7 秒退出，状态码为 0。核对进程的完整标准输出和错误，没有报告遗留音频对象。早先用 `--quit-after 60` 强制在第 60 帧终止，绕过游戏的关停等待，带画面和无画面两组均报告主题曲、海浪、雨声共 6 项资源仍在使用。保留这两次对照记录。未测试 Intel 真机。见 `tests/mac_quit.swift`、`build/qa/normal-{arm64,x86_64}.log`、`build/qa/mac-limit-rendered.log` 和 `build/qa/mac-boot-arm64.log`。
- 标准桌面版在 Debian 13 ARM64 隔离环境核对启动、选项、确认、雨天、暂停、回港和正常退出。保留第一次的存档，另启图形会话重开游戏，选 **Continue** 回到已经确认的结果。对比反馈卡的文字和图标区域。91,200 个像素中 Linux ARM64 有 4 个微小差异，Linux x64 与 Windows x64 各有 3 个，单个颜色通道最大相差 1。复原后均经菜单正常退出。见 `build/qa/frame-native-Linux-ARM64.log`、`build/qa/frame-qemu-{Linux,Windows}-x64.log`，同名的 `-resume.log` 为读档测试。
- 兼容性限制。图形测试使用 Xvfb、Mesa 软件渲染和虚拟音频。Linux x64 在 Rosetta 下完成流程，但 X11 两次运行各记录 3 次 `select error: 4`。早先测试的 Windows 版通过 Wine 使用 Rosetta 时启动失败，报 `invalid gdt selector index 5`。新版在 QEMU 环境复测，Windows 保留 Wine 10，两套标准游戏都通过首次启动和读档流程，未重现上述报错。虚拟显示器有垂直同步或亮度查询警告。第一次指定的 Wine 配置目录位于系统拥有的临时目录下，Wine 在游戏启动前拒绝创建。改用测试用户的工作目录后首次运行及复原均通过。本项不能代替 Windows 和 Linux 实机的显卡、音频与输入设备测试。
- 离线课堂在 Debian ARM64 虚拟机里实测，Linux x64 经 Rosetta，Windows x64 经 Rosetta 和 Wine 10。每个平台从本次 ZIP 解压、核对校验值、启动本机服务，测试 20 个英文问答、3 次两种转写不一致的重说请求和 12 次合成语音输入。验证选择、冰区航线、十夜与百夜实验，以及用完整句子说明缺少哪种风。另核对两箱在不同装货清单中的位置。开头有 32 或 52 毫秒安静时都识别为两箱，选择九箱会保留原题。关页后服务自动结束。这里检查的是服务和游戏指令，未连接真实麦克风。见 `build/qa/guest-final-*.log`。
- 本机同步目录三次出现过带数字后缀的副本。最近一次，四个课堂 ZIP、Mac 校验表和三份教学资料分别与重建前的文件逐字节相同。旧文件已留在 `build/qa/before-{review-clock,freight,short}/superseded/`。发放检查现在也会报告带编号的目录、清单和入口，不自动删除。最后一次在归档前发现副本，归档后 18 份交付物均通过检查。见 `build/qa/before-short/duplicates.log` 和 `rechecked.log`。
- 本地 Mac 包使用临时签名。Finder 同步目录中的附加元数据曾影响对已解压应用的核对。两个预览入口都改为按 ZIP 摘要生成隔离缓存，在缓存中验证签名和版本。未更改系统安全设置。未做公证或跨机器下载验证。
