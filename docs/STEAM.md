# Steam 提交准备

核对日期为 2026-12-13。本地试玩与对外发售分开。下列素材对应 **0.5.0**。没有 App ID、线上商店、上传的构建、已通过的审核或已承诺的发售日期。后续版本新增的实时功能须单独核对。

## 可以评审的内容

- [五个本地包与校验表](../build/release/0.5.0/) 覆盖 macOS、Windows x64、Linux x64、Linux ARM64 和 Web。Web 用于教学预览。Steam 只考虑实际验收通过的桌面平台。
- [原始宣传素材](../build/showcase/) 包含 50 秒英文实录、便于预览的视频、9 张 1920×1080 游戏原帧、8 张独立商店及库图。预告片从实际驾驶开始。没有购物链接、奖项、评分或宣称已经发售的字样。
- [课堂课件](CLASSROOM.md) 与 [试验记录](QA.md) 可用来组织封闭试玩。原型由一个人完整游玩或在同一台电脑分席操作。英语界面，Pixel radio 有预录合成英语提示和对应文字。没有验证全程配音。不要勾选在线联机、完整手柄支持、云存档、成就、Steam Deck 认证或其他尚未验证的能力。

### 构建边界

当前商店草案只描述标准游戏。先评估桌面标准版能否独立完成整个故事，再单独决定课堂包是否适合通过 Steam 分发。不能把两版的能力合并宣传。

| 内容 | 交付状态 | 上架前关注 |
|---|---|---|
| 标准版 | 固定内容、单机和本地多人，内置无麦克风的 Pixel radio | 安装目录只收游戏、文档和许可。按平台确认语言支持和实际控制器体验 |
| 离线课堂 | 分包试教，另开本地浏览器，教师主动授权麦克风 | 模型体积、CPU 和浏览器要求、端口占用、录音指示、停麦、共享电脑清理和模型许可 |
| 教师备课包 | 单独的本地材料，可选导入座位 CSV | 试课为合成学生示范，避免用来证明课堂成效。不得附带任何真实班组文件 |
| 开发机与在线试讲 | 源码工具，排除在发行程序和宣传承诺之外 | 若将来计划加入，先重新评估费用、年龄范围、数据留存、授权及运行时 AI 防护，并重新核对内容问卷 |

标准版英语旁白使用 [语音制作说明](../licenses/Synthetic-voice.txt) 中的合成音色。已整理相关模型来源和离线语音组件的许可文本。公开分发前仍须由负责人复核素材权利。检查商店文案时，避免用“保证集中注意力”“已证实学会”“可以自由闲聊”等缺乏依据的说法。

## 英文商店草案

**Tidewatch Atoll**

Sail a little supply boat through the Static Sea. Read old weather logs with Pixel, bet your cargo on a forecast and find out how often a boastful rival gets it right. Take the helm alone or share one screen with your crew.

**The lighthouse needs fuel**

A storm can sweep an entire load overboard. A cautious trip could leave the lamp dark. Watch the sky, listen for the buoy and decide what you’re willing to risk.

**Teach a tiny forecaster**

Pixel remembers the days you bring back. Steer around reefs, compare the wind with the clouds and watch a forecast change as you collect new evidence. Bring a confident rival’s claim to a hundred-day test. Then take your boat somewhere neither forecaster has been.

**Every hand on deck**

Play alone or bring up to ten people to one shared screen. Each crew member can use a single assigned button. Check that your keyboard or controllers can register everyone at once before setting sail. Pause to discuss a decision, switch between four crew saves and try a different cargo plan on the same stretch of weather.

## 素材核对表

| 用途 | 实际像素 | 复核 |
|---|---|---|
| 商店头图、主图、竖图、小图 | 920×430、1232×706、748×896、462×174 | [商店图与截图规范](https://partner.steamgames.com/doc/store/assets/standard) 要求至少五张实际游戏截图。提供九张，保留完整 HUD |
| 库头图、库封面 | 920×430、600×900 | [库图规范](https://partner.steamgames.com/doc/store/assets/libraryassets) |
| 库背景、透明标题 | 3840×1240、1280×660 | 背景无字。用 Steamworks 预览窄屏、宽屏裁切、图标锚点和透明边缘 |
| 主片 | 1920×1080、60 fps、H.264、AAC 48 kHz | 用 [预告片说明](https://partner.steamgames.com/doc/store/trailer) 核对重新编码的音量和开头画面。720p 版只作预览 |

## 发售前仍要完成

1. 项目所有者确认名称、商标、素材和字体许可、区域、价格、隐私说明及支持方式。按 [入驻流程](https://partner.steamgames.com/doc/gettingstarted/onboarding) 完成主体、税务和银行资料等步骤。排期预留适用的费用等待时间、审核往返和至少两周的 Coming Soon 展示。
2. 选定冻结版本，重新生成所有随包文档与宣传内容。按 [内容问卷](https://partner.steamgames.com/doc/gettingstarted/contentsurvey) 逐项披露实际随游戏交付、玩家会看到或听到的 AI 辅助内容，包括经辅助设计的文字、程序绘制的美术及程序合成的配乐。保留来源、人工复核与权利凭据。在 0.5.0 明确注明 Pixel 的合成语音。标准版内容包含 342 句英语台词的常速和慢速录音，共 684 条。游戏按规则计算预测和结果。独立离线课堂用本机语音模型识别命令，回答取自预写内容。两者均不连接在线生成服务。若交付实时 AI，另列运行时能力、拦截措施、费用限制、数据流、断网行为及失效处置。
3. 在干净 Windows x64 实机完成整课、输入法、界面缩放、休眠与安装卸载，复测各自承诺的 Linux、Mac 架构。核对低配置、帧时间、显存、蓝牙手柄、不同键盘同时按键上限和真实课堂可读性，才能填写最低配置。模拟测试范围见 [验收记录](QA.md)。
4. 标准版 macOS 应用已经有 arm64 和 x86_64 两个切片，本机临时签名仅用于内部。按 [平台要求](https://partner.steamgames.com/doc/store/application/platforms) 用所有者的 Developer ID 重新签名、公证、装订票据并在另一台 Mac 验证下载后的启动。核对最终包的权限、库、许可证与应用标识。
5. 建好各系统独立的 depot 和启动项，在私有分支从 Steam 客户端做全新安装、覆盖升级、离线启动、读档、退出、卸载和回退验证。限制打包目录，排除测试数据、模型密钥和开发工具。用 [审核流程](https://partner.steamgames.com/doc/store/review_process) 核对商店标示的每个功能和平台，再提交商店页与构建。通过审核和正式发售是两个独立动作。

所有外部操作由有权的项目方另行决定。本仓库的构建脚本只处理本地文件。
