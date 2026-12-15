# The Static Sea · Tidewatch Atoll

**潮汐环礁 0.5.0** 是一款用于全英文教学的本地同屏航海游戏。玩家替灯塔送油，和小机器人 Pixel 一起捡回航海日志，判断明天是否会有风暴。看错一次预报后，要不要改变装载量？一个总说自己百分之百正确的对手，到底猜对了多少天？

游戏用 Godot 4.7.2 制作。海岛、船、货舱和灯塔是实时 3D 模型。航道用三条线控制位置，自由航行允许玩家在海平面转向、加速、绕开礁石。一个人能走完整个故事，最多十个人同屏。课堂版可轮流用一支麦克风驾驶，标准游戏版每人一个独立按钮。

[打开本机试玩入口](build/Play%20Tidewatch.html)　·　[看第三集和整季的关系](docs/COURSE.md)　·　[游戏与课堂的版本校验值](build/Tidewatch-0.5.0-SHA256SUMS.txt)

## 先试一节语音课

课堂全程使用英语，包括提问、回答、声音、字幕、投影、试麦、课后复核与教师用材料。第一次建议用临时组和一个席位。

1. 在这台 Apple 芯片 Mac 上双击 [Play Classroom.command](Play%20Classroom.command)。等本机校验、解压和语音预热完成。其他电脑使用对应平台的 [离线课堂包](build/classroom/0.5.0/)。
2. 选 **01 Wind Gap · Guest · 1 seat**。成人打开 **Mic check → Start check**，依次试说 “I choose number two.” 和 “Pause the game.” 试麦不记分。
3. 在学校许可范围内，由成人点 **Start voice** 并授权。绿灯亮时请屏幕上的座号发言。想先熟悉流程可以选 **Type**。只允许老师输入的课堂由老师原样代输。
4. 试试 “What does gusty mean?” 或 “Give me an example.” Pixel 解释后会重读当前任务，同一位学生继续。词义帮助会单独记录，重听不影响独立作答。
5. 想再听清一点，可以说 “Repeat the question more slowly.” Pixel 用单独录制的慢读版重读一次。船速不变，下一次对话恢复正常。说 “Pause” 会让游戏等待，再说 “Keep going” 可以继续。要私下讨论，请选择 **Mic off**。
6. 听不清学生的理由时，Pixel 会给出英语句子开头。学生可以接着说 “I counted ___ nights.” 或 “We have no record of ___.” 具体数字和风由学生判断，重说时保留原座号、题目和选择。主线装货时可以说 “I choose ___ crates.”，把空白换成屏幕上可选的数量。

[先看 2 分 15 秒试课](build/classroom/0.5.0/Tidewatch-lesson-preview.mp4) · [4 分 23 秒完整演示](build/classroom/0.5.0/Tidewatch-lesson.mp4) · [英文备课室](build/classroom/0.5.0/teacher-kit/Start%20here.html) · [听 34 组常速与慢速课堂词汇和例子](build/classroom/0.5.0/teacher-kit/words.html)

换电脑备课时复制 [备课包](build/classroom/0.5.0/Tidewatch-Teacher-0.5.0.zip)，整包解压后打开 **Start here.html**。备课包和游戏程序分别提供。

**一课一座岛。** 先各自判断，让学生动手改变一个条件，带着预测出海三次。用两段真实航行对比，换一个人解释，再让每席在新情境中说出自己的选择和原因。需要帮助就单独补练。下一次课可以先检查上次的方法还会不会用。

| 选择 | 可以让学生试什么 |
|---|---|
| 01 Wind Gap | 先说 “Sky only”，再说 “Both clues”，比较留下的记录 |
| 02 Twin Beacons | 说 “Try ten nights” 和 “Try a hundred nights”，看同一预报能出现什么不同的结果 |
| 03 Sun Shoal | 先说 “Add a dark night”，再试 “Add a glow”，比较三本日志的百分比变化 |
| 04 Ice Reach | 说 “Old wind” 或 “Missing wind”，找出补上缺失记录的办法 |

学校选课与成绩复核可用 [本机课堂复核表](output/teacher/Tidewatch-review.html)。把初答和解释、借助提示答对、换题独立答对分开看。至少间隔 24 小时再问一次。模拟学习结果只用于测试。教学效果需要学生自己的解释、换题表现和跨日复核。参见 [语音课教师手册](docs/TEACHER.md) 和 [验收边界](docs/QA.md)。

## 标准游戏版

- 在这台 Mac 上双击 [Play Tidewatch.command](Play%20Tidewatch.command)。程序会验证并打开标准游戏包，也可以在 Godot 导入 [game/project.godot](game/project.godot) 后按 F5。
- 选 **Pixel radio** 请数字老师带领三次试航或完整主线。随时用 Ask Pixel 或 F2 提问。这一版只播放合成旁白，无需麦克风。
- 想自己掌舵，试试 **Free sail → Solo sail**。按回车，看左上角的风和天空，点两条线索都符合的浮标，空格加速。收集四天后做预测，再用二十个新天气日检查。该模式不改主线存档。
- 要按键游玩完整主线，选择 **Crew voyage**。四人可以先用 Q、Y、P、空格，五人再加 Z。先做 **Test together**，再做 **Check buttons**。十人用投影或电视。没有大按钮也可在键盘上试。
- 学生读题没有倒计时。先各自选择，全员松手两秒后锁定。讨论时间不够时打开 **Manual lock-in**。Esc 暂停，回港后从上次已完成的决定继续。

## 给老师

[按键上课指南](docs/CLASSROOM.md) 包含开课流程、提问建议、实际游戏数据和恢复方法。[英文快速操作卡](docs/QUICKSTART.txt) 适合课前发给同事。[十页打印材料](output/pdf/Tidewatch-classroom.pdf) 含座号卡、天气日志、风险选择、独立采样实验、四岛课前课后与隔日迁移题、观察表和答案。课堂可全程只使用游戏。

| 入口 | 玩家要解决的问题 |
|---|---|
| Solo voyage / Crew voyage | 从天气记录中找相似样本，决定愿意承担多少损失，检查新天气日，再应对没见过的情形 |
| Free sail | 自选观测点，比较只看天空和同时看两条线索的效果，保留本次航行最近五组对比 |
| Storm run | 连过三段随机航道。识别什么时候应该放过，避免一直按键 |
| Crew report → Cargo lab | 通关后重算原先的六次选择，用相同的六十个新日子比较两套装货方案 |
| Boatyard | 旋转、预览、装备六种船身。完成活动即可获得新设计，无需刷高分 |

## 声音

15 条有明确音高的音乐和音效依照 **A4 = 432 Hz** 调音。八度、和弦和旋律有很多频率。海浪、雨、落水与雷声来自噪声或瞬态模拟，不统一定音。Pixel 的 342 句英语各有常速和慢速两份合成录音，均保留自然语调。[逐条调音对比表](output/Tidewatch-tuning.csv) 对照两次独立合成的 432 Hz 与 440 Hz 版本。语音时长与原句复核见 [声音检查](tests/voices.py)。

## 本地交付

当前为 **0.5.0 本机试玩版**。可复制的 [标准游戏包](build/release/0.5.0/) 与 [实录及商店图](build/showcase/) 存放在本机的构建目录。源码仓库不储存大型压缩包、引擎或本机测试存档。Mac 是本地临时签名。尚未在 Steam 上架。

标准游戏离线运行。无需账号、联网模型、摄像头或录音。单人和四个班的记录分开保存。随包 Web 版需要先用 HTTP 加载，存档属于当前站点和浏览器。用它换班时请保留原地址。

离线课堂包只在本机识别英语、判断动作和播放预录英文语音。学生可以通过对话改变允许调整的实验和航行条件。[Local Teacher.command](Local%20Teacher.command) 在开发机上可用本地 Qwen 和 Kokoro。选 **Three trips** 试问 “Why?”。固定岛屿课使用预写的教学问题。

[Adult Rehearsal.command](Adult%20Rehearsal.command) 是成人用的独立演示。它要求自备 OpenAI API 密钥和明确的语音传送及计费同意。请勿把学生录音或个人资料送入该模式。参见 [语音数据流和费用边界](docs/DEVELOPMENT.md#语音入口和数据流)。

## 开发与验收

[制作说明](docs/PRODUCTION.md) · [构建及测试](docs/DEVELOPMENT.md) · [验收记录](docs/QA.md) · [Steam 提交准备](docs/STEAM.md) · [第三方许可](licenses/)

这条开发线独立于早期网页课堂。天气样本与第三集保持一致，游戏运行和读档都不需要旧网页。构建和验证命令只在本地执行，不会提交到 Steam 或替换课堂网站。
