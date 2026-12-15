# 本地开发与验收

## 在干净目录运行

在本目录的父层可保留网页第三集，只有数据对照测试会读取它。引擎固定为 Godot 4.7.2 stable 标准版。标准游戏运行时不需要编辑器、Python 或 Node。离线课堂由桌面入口在本机启动 Web 版，Windows 和 Apple 芯片 Mac 带自己的运行环境，Linux 需要系统 Python 3.9 以上。原始图形、字体、Ogg 及内容随仓库保存。`game/.godot`、`.cache`、`node_modules`、`build` 都是本地目录。

```sh
source tools/engine.sh
"$godot_bin" --version
"$godot_bin" --headless --path game --import
"$godot_bin" --path game
```

从源码启动、测试、构建、截图和录制共用 `tools/engine.sh`。先查显式指定的 `GODOT`，然后查项目内的 `.cache/engine/4.7.2/bin/godot`，最后查系统路径。可把官方 4.7.2 程序放在缓存目录，或将 `GODOT` 设为已验证的可执行文件绝对路径。版本不匹配就停止，避免系统自动升级后改用另一套引擎导入资源。引擎本身不提交。没有配套 ZIP 或可用的同版本签名应用时，`Play Tidewatch.command` 先导入资源再启动。加上 `--verify` 只验证配套 ZIP 的预览入口，缺包就报错。用 `python3 -B tests/launcher.py` 在临时目录复测版本、导入和校验分支。

## 代码分层

| 目录 | 责任 |
|---|---|
| `game/core` | 天气流、存档可重演的选择、装货、航道、船只物理、对照实验。规则层不读设备或墙钟 |
| `game/content` | 原始季节与教学顺序。先检查风和天空的配对。历史重播与独立检验要分开计数 |
| `game/app` | 输入、多人入座、场景切换与存档。只在决定完成后记检查点 |
| `game/world`、`game/cast`、`game/fx` | 真实三维模型、标志、海面与气象的可视回应。天气呈现不能反写观测 |
| `game/ui` | 同一套 1600×900 设计坐标绘制、定位、键盘和手柄焦点。不同宽高比保留画幅 |
| `game/audio` | 游戏内独立混音。避免使用系统音量控制 |
| `tests`、`tools` | 在导出根目录之外。测试隔离存档、帧采样、发行包及媒体制作 |

## 本地验证

在 Mac 上验证过 Node 26、Python 3.9 / 3.12。用 npm 的锁文件安装 Playwright、PNG 解码、格式检查。Playwright 使用独立的新浏览器进程。第一次需要安装对应 Chromium。

```sh
npm ci
npx playwright install chromium
tools/test.sh fast
SHOTS=selected tools/test.sh extended
tools/test.sh endurance
npm run check:style
```

- `fast` 仅用无图形界面的引擎。新检出的源码也可以运行。没有 Web 包时，断线恢复和默认离线两项测试仅替换生成的页面，仍执行课堂状态和语音处理逻辑。仓库旁有旧版季节时，追加同一批天气的逐项核对。
- `extended` 需要实际图形设备，输入模拟通过视口事件。用 1 至 10 个席位通关，改变画幅并重画界面。`endurance` 连续跑 24 次，游戏时间有加速。结果在 `build/qa` 和 `build/endurance`。
- 测帧率时关闭会遮挡目标窗口的应用。`"$godot_bin" --path game --resolution 1920x1080 --audio-driver Dummy --script ../tests/performance.gd -- high 240` 输出 `build/performance`。`offscreen` 模式测强制绘制，不能拿来声称前台帧率。
- `tests/background.gd` 单独检查最小化、恢复和暂停。`tests/guest-smoke.sh` 只在一次性 Linux 图形测试机中用，解压副本并建立隔离 Xvfb。宿主机无需安装 Wine。

### macOS 启动和正常退出

先生成 macOS 标准游戏 ZIP。用 `swift tests/mac_quit.swift arm64` 检查 Apple 芯片版本。Intel Mac 或已安装 Rosetta 的 Apple 芯片 Mac 可用 `swift tests/mac_quit.swift x86_64` 检查 Intel 版本。测试会短暂打开该架构的游戏，使用新建的临时主目录与虚拟音频。它只向自己启动的进程请求正常退出，核对主场景、音乐、独立存档目录、进程退出码和最后的资源回收信息。程序自己的日志会较早关闭，完整标准输出和错误在 `build/qa/normal-<架构>.log`。

### 桌面存档复验

以下操作只在一次性 Linux 测试机内执行。需要 Xvfb、Openbox、xdotool、xwd、Mesa、unzip 和 Python。脚本使用自己的虚拟显示器、空用户目录及虚拟音频。测试只向 Xvfb 里的游戏窗口发送操作。把 `archive` 设为测试机里的标准桌面版 ZIP 路径，先校验 ZIP，再从打开标题开始，预测、确认、查看结果、暂停、退回港口并退出。

```sh
set -eo pipefail
bash tests/guest-smoke.sh "$archive" | tee first.log
work=$(head -1 first.log)
test -f "$work/rain.xwd"
TW_QA_TMP="$work" QA_RESUME=1 xvfb-run -a -s "-screen 0 1200x760x24 -nolisten tcp" \
    bash tests/guest-smoke.sh inside-xvfb | tee resume.log
```

第二次使用相同的解压目录与存档，另起虚拟显示器。确认显示 **Continue**，回到已经确认的雨天结果并对比 380×240 像素的反馈卡。两个进程都要通过游戏菜单正常退出。Windows x64 需要 Wine 10 的 wine64，若指定了 `QA_PREFIX`，请在当前用户拥有的目录下创建，两次保持一致。在 ARM64 上用 qemu-x86_64 运行 Linux x64 时，在两次测试前都设置 `export QA_QEMU=1 QA_OPENGL=1`，保留较长的帧等待。脚本不会安装翻译器。兼容环境实测和目标系统原生实测分开记录。

## 导出与复验

```sh
tools/build.sh
tools/test.sh package
npm run test:class
RUN_ID=one-hour npm run test:long
DURATION=600 RUN_ID=rain-10m node tests/residency.mjs
DURATION=180 PROBE=rain-3m node tests/allocations.mjs
```

默认导出五个包。`tools/build.sh mac web` 只重建两种平台。构建机需要 macOS 的 `codesign`、`lipo`、`ditto` 以及 zip、unzip。初次使用的官方模板归档会核对 SHA-512，解压到项目本地。版本号需要同时更新项目、导出预设、npm 和随包指南。发布目录为 `build/release/<版本>`，`SHA256SUMS` 可以独立核验。完整验收需要五个平台同一版。

浏览器脚本在回环地址临时托管 `build/web`。设置 `TW_SITE` 可以指定一个只读快照。整课脚本会在装载后切断该测试页的网络，再重新连接检查恢复。没有在游戏内嵌测试控制接口。`tests/allocations.mjs` 只在隔离浏览器执行主动垃圾回收，`classroom.mjs` 采日常值。

本版模板会不断递增 WebGL 对象表下标，见 [Emscripten 的跟踪记录](https://github.com/emscripten-core/emscripten/issues/22425)。`tools/web-handles.mjs` 只接受已审核 SHA-256 的加载器，仅让同类型缓冲、顶点组和同步对象在删除并经过 512 次后续释放后复用编号。引擎、WASM 和 PCK 不改。模板升级会明确中止。检查上游是否已经处理，再决定移除或重审这段适配。禁止跳过散列核对强套补丁。

## 重新制作材料

```sh
python3 -m venv .cache/materials
.cache/materials/bin/python -m pip install numpy soundfile reportlab==4.5.1 fonttools==4.60.2 pillow==11.3.0
.cache/materials/bin/python tools/classroom.py --check
.cache/materials/bin/python tools/classroom.py
.cache/materials/bin/python tools/score.py
source tools/engine.sh
"$godot_bin" --headless --path game --import
```

日常复验讲义只需运行到 `--check`。它在内存中生成一份 PDF，按字节比较仓库中的讲义，不覆盖文件。缺少讲义或内容不同时会明确失败。实际制作时，`tools/classroom.py` 从天气、座位色板和项目字体生成讲义，沿用两个 Nunito 字重在 0.5.0 初次生成时的 TrueType 时间戳。字体、排版库、内容或版面变动后，检查每页再同步更新使用该讲义的压缩包。本机复验使用 Python 3.9.6 和上面三个指定的印刷依赖版本。`score.py` 会重写合成音频，日常调试无需执行。

0.5.0 标准游戏实录需要对应版本的源文件、ffmpeg、ffprobe、可绘制窗口与至少 6 GB 临时空间。每次在独立输出目录执行，避免覆盖已经交付的媒体。

```sh
stage=$(mktemp -d "${TMPDIR:-/tmp}/tidewatch-record.XXXXXXXX")
tools/record.sh "$stage"
tools/cut.sh "$stage"
source tools/engine.sh
"$godot_bin" --path game --audio-driver Dummy --resolution 800x450 --script ../tools/keyart.gd --quit-after 160
python3 tools/showcase.py
```

用固定节奏操控游戏，按原始渲染顺序保存画面。电影录制通过手动绘制推进，最终以帧文件、音轨和 ffprobe 的编码结果为准。截图直接复制原帧。`tools/showcase.py` 检查图像尺寸、重复、帧数、编码及压缩包 CRC，生成独立清单。媒体放在 `build/showcase`，不进运行包。

## 语音入口和数据流

| 入口 | 游戏和声音 | 运行范围 |
|---|---|---|
| `Play Tidewatch.command` | 标准包，文字、按键、手柄和合成旁白 | 不使用话筒，也不启动 Python 服务 |
| `Play Classroom.command` | 验签后的 Mac 离线包，在本机浏览器打开 | `127.0.0.1:17847`。面向课堂，按席轮流作答 |
| `Local Teacher.command` | 本地开发版，除识别外可选本机语义分类与流式英文发声 | `127.0.0.1:17846`。教学状态和评分仍在游戏中 |
| `Adult Rehearsal.command` | 单个 Realtime 模型完成听语音和动态朗读的演示 | `127.0.0.1:17848`，自备密钥，须在页面再次同意。只供成人。会向服务商发送语音并产生 API 费用 |

三个语音入口是独立的浏览器来源。同一班需要保持同一入口、浏览器配置、班组和人数。`--port 0` 只适合隔离测试，随机端口不会共享存储。测试页的虚拟麦克风使用合成音频。没有连接学生的设备或浏览历史。

### 一次发言的边界

1. `game/app/radio_watch.gd` 等游戏脚本向浏览器提供可见任务、席位、当前可接受的操作和版本号。开始、播报、等待、识别、确认、暂停各有状态。浏览器只在允许发言的窗口把短音频送进本机课堂服务。离开、失焦或主动停麦会释放轨道。
2. `radio/local.py` 与 `radio/listener.cpp` 使用本地语音活动检测和 whisper.cpp。启动时只预热英语模型 `ggml-base.en.bin`。支持同一段话的两种读法，如歧义可能改变选择就优先确认。短声音、沉默和没听清不能代为答题。运行时子进程异常会丢弃本次输入，90 秒内至多重新拉起两次，改用 CPU。重启后请原席重说。失败则停麦，可接着打字。
3. `radio/scope.py`、`spoken.py`、`islands.py`、`card_words.py`、`voyage_words.py` 等把话语收窄成当前任务允许的操作。`game/app/voice_helm.gd` 等再次检查版本和轮次。播放器与解释在本地处理。过期请求无法替下一位投票。模型没有写入分数或运行任意游戏代码的接口。
4. `game/core/lesson_run.gd`、`star_chart.gd` 与 `island_lab.gd` 分别管理席位与学习状态、迁移题、可重置的实验。`radio/logbook.js` 保存已结束的分组课，临时组在内存。导出以席号标识。学生的原声和逐字文本没有写入班级记录。学习记录仍需按学校要求保护。
5. 游戏的 342 句英语收录两种语速，`game/audio/radio` 存常速，`game/audio/slow` 存慢速，每个版本有独立的 25 Hz 口型包络。文本和包络分别在 `game/content/radio.json` 与 `voice_motion.json`。`radio/cues.json` 绑定原句和 Ogg 校验值。新录音需要按句复核发音、语义、音量和画面。不要用机器转写替代真人试听。

`radio/glossary.py` 只接受明确的英语词义问句。跟随上一个词的 “Give me an example” 会选择配套例子。`game/app/radio_watch.gd` 只播放存在于清单的对应片段，在开麦前重读原题，保留答题人和待确认项。释义在选择或解释阶段会留下支持标记。询问操作、重复问题和要求思考时间不会产生该标记。`tests/word_help.py` 与 `tests/school.gd` 分别检查口语解析和课堂状态。`tools/class_words.json` 保留备课室中的实测问法。

岛屿课在接受自由回答前，先排除求助、犹豫、否定、请求思考时间及无关内容。题目词表用于拦住可能带错分的生活闲聊，如 “I have eight pencils”。识别到了数字也要核对语境。误拒可以让原席换种说法。误收应单独记录和修复。若引入新表达，补充 `tests/fixtures/lesson_phrases.json` 的有效和无效说法，重新验收 `tests/teacher_language.py` 的文字与 `tests/teacher_speech.py` 的声音。

课前试麦通过 `radio/mic_check.js` 使用课堂的音频采集和静音检测。独立的 `/api/check/en` 只比较两句练习口令，不调用对话模型，不向游戏发送操作。试麦状态不进教学记录。`tests/mic_state.mjs` 检查视口和取消行为，`tests/mic_check.mjs` 使用合成输入连通真实本机服务。声音的合成、转写、游戏操作分别检查。

### 构建本地语音环境

以下命令用于 Apple 芯片开发机。需要原生 Python 3.12、Xcode 命令行工具、CMake、ffmpeg 和 ffprobe。运行已解压的课堂包无需下载开发模型。准备前先完成 Mac 和 Web 导出。模型及依赖清单见 `radio/assets.json` 和 `radio/requirements/`。首次准备会访问对应官方归档与模型源并校验散列。`--check` 不下载，不安装。

```sh
python3.12 -B tools/prepare_radio.py local
python3.12 -B tools/prepare_radio.py pack
python3.12 -B tools/prepare_radio.py realtime
python3.12 -B tools/prepare_radio.py local --check
python3.12 -B tools/prepare_radio.py pack --check
python3.12 -B tools/prepare_radio.py realtime --check
python3 -B tests/tutor_scope.py
```

`tests/tutor_scope.py` 单独启动已准备的 Qwen 本机模型。用同一张三次试航的预判卡复验跑题、类比、提问、更换路线、保留学生原选项及请成人接手。测试不启用麦克风和云端，模型未装载时明确失败。只复验轻量课堂包时可以跳过这项。

只做本机轻量语音可选 `light` 配置。需要修改录音时，用 `.cache/voice/narrator/bin/python -B tools/radio_lines.py 指定的语句编号`，再加 `--slow` 单独渲染该句的慢读版。分别比照常速及慢速的转写和原文，试听语调。重录序号记录在 `radio/takes.json` 和 `radio/takes_slow.json`。慢速清单中的数组指定每个句子的重录序号，短句保留常速时用 `null`。确认无误后再运行 `.cache/voice/narrator/bin/python -B tests/voices.py --decode --accept`，检查清单差异，重新导入并重新导出游戏。普通验收不加 `--accept`。在配套 Web 版本构建完成后，`npm run test:pace` 从虚拟麦克风输入英语，录制游戏输出，与实际分发的两种语音比较波形，检查重听的词义、跟读问题及恢复常速。

开发版默认保持本机运行。`Local Teacher.command` 使用本机已准备的模型。仅运行固定语音和本机识别时用 `python3 -B radio/server.py --light`。语音教学是按绿灯轮流发言。岛屿课的词义、引导和测验仍通过题目状态和预录话语处理。

可选 `--deepseek` 只在 `radio/coach.py` 的允许选项内挑选教学策略，传递分类和受限情境，不接收录音与原句。它不负责识别、发声或评分。不能与 `--openai-demo` 同时启用。仅在由本人独立设置好开发环境、核实允许外发与计费后才可使用。公开游戏和离线课堂不含此凭据。

**付费成人试讲。** 在开发机准备 `realtime` 后打开 `Adult Rehearsal.command`。它在独立端口启动，默认用 `gpt-realtime-2.1-mini`。在自己的终端隐藏输入密钥，直接回车可取消。不要把密钥贴到聊天、浏览器、工程、日志或游戏包。启动页的 `Rehearse` 会显示外发和计费范围，通过后才连接麦克风。只可用成人自己的合成或排练内容，不得让学生或旁观者进入收音范围。

同一个模型听英语、返回受限意图，在需要动态说明时朗读经游戏核对的英文句子。选择、计分和是否调整航程由游戏复核。课堂关卡使用预录的英语教学台词。每次试讲最长 10 分钟，最多 80 次模型响应，听和说可能分别计数。两项限制均无法替代账户消费上限。`Mic off` 停止继续采集，重新连接需要再次确认。测试使用本机模拟端，未验证付费服务的真实延迟、额度或计费。使用时核对组织权限、模型可用性及数据要求。

### 离线打包

```sh
python3.12 -B tools/portable.py
python3.12 -B tools/listener_cross.py Windows-x64 Linux-x64 Linux-ARM64
python3.12 -B tools/classroom_ports.py Windows-x64 Linux-x64 Linux-ARM64
"./Play Tidewatch.command" --verify
"./Play Classroom.command" --verify
```

同一份 Web 游戏和英文语音识别模型和静音检测模型进入四个 ZIP。跨平台编译器和 Windows 嵌入式 Python 的版本与校验值见 `tools/listener_cross.py`。为减少部署依赖，Mac 和 Windows 带自己的宿主，Linux 用系统解释器。签名后的 Mac 应用以 ZIP 存放。预览脚本核对 SHA-256，首次提取到按包摘要区分的本机缓存并检查临时签名，避免同步盘给未压缩应用增加元数据。脚本不会更改系统的安全策略或用户存档。

### 课堂验证顺序

英文交付检查需要 Poppler 的 `pdftotext` 和 `ffprobe`。`npm run test:english` 核查游戏资源、录音台词、五份课堂资料、教师页和打印件。最终的 `npm run test:delivery` 还会打开四个 ZIP，核对语音模型、入口文件和实际片中的英文字轨。它不能识别所有语言，也不能推断教学效果。

```sh
npm run test:english
npm run test:radio
npm run test:review
python3 -B tests/speech_fixtures.py
.cache/voice/narrator/bin/python -B tests/voices.py --decode
.cache/voice/narrator/bin/python -B tests/tuning.py
.cache/voice/narrator/bin/python -B tests/room_noise.py
.cache/voice/narrator/bin/python -B tests/onsets.py
npm run test:radio-speech
python3 -B tests/teacher_speech.py --cpu
python3 -B tests/word_help.py --audio --cpu
npm run test:radio-story
ACOUSTIC=0 TERM_ID=-text npm run test:term
app="$("./Play Classroom.command" --verify | tail -1)/Contents/MacOS/Tidewatch Classroom"
CLASSROOM_APP="$app" npm run test:radio-package
CLASSROOM_APP="$app" node tests/pace.mjs
CLASSROOM_APP="$app" QA_MIX_RATE=48000 node tests/pace.mjs
CLASSROOM_APP="$app" QA_MIX_RATE=44100 node tests/pace.mjs
CLASSROOM_APP="$app" RUN_ID=memory-release ROUNDS=24 node tests/voice_residency.mjs
CLASSROOM_APP="$app" QA_BROWSER=webkit BASIC=1 node tests/voice_web.mjs
CLASSROOM_APP="$app" QA_BROWSER=firefox BASIC=1 node tests/voice_web.mjs
CLASSROOM_APP="$app" SPEAKERS=10 node tests/voice_crew.mjs
CLASSROOM_APP="$app" ACOUSTIC=1 LANGUAGE_OF_CLASS=en node tests/island_crew.mjs
CLASSROOM_APP="$app" ACOUSTIC=1 TERM_ID=-application npm run test:term
python3 -B tests/compare_classes.py build/qa/simulated-term-text build/qa/simulated-term-application
CLASSROOM_APP="$app" RUN_ID=spoken-hour npm run test:radio-hour
node tests/crew_manifest.mjs build/spoken-hour/result.json
```

两次 `test:term` 应使用新的测试目录后缀。`tests/compare_classes.py` 读取两条路径各自导出的 8 份 CSV，同时对比 `tests/island_crew.mjs` 的五席差异化样本。座号、尝试、词义帮助和解释按列逐个比较。课堂运行时间、触发复习时的整小时数与海上的随机位置可能不同，因此逐份核对时间格式与 24 小时条件，单独检查每次判断的结果。

复习间隔从上次完成到本次开课计时。岛屿日志仍使用版本 1。保留 `at` 作为完成时间和下次排程依据，有复习且时钟有效时增加可选字段 `started`。旧记录的答案与帮助标记不变，缺少开课时间时显示间隔未知，CSV 保留原有列并在间隔处显示破折号。旧读者会忽略新字段，仍可能按完成时间计算间隔。跨版本复核请以新版报告为准。先导出既有班组 CSV，勿把真实学生记录用作测试输入。`node tests/logbook.mjs` 在独立离线浏览器中检查时钟边界、旧格式、十席保存上限、分组隔离与写入失败，`tests/islands.mjs` 从实际游戏流程检查跨界作答。

测量对话间隔时，`tests/pace.mjs` 只截取隔离浏览器中的游戏混音。页面初始化的时钟差单列在 `loadDriftMs`。在标题已就绪、点击 Start voice 之前开始录音，同时记录音频时钟和页面时间。复核每次模拟发言开始及整段结束时的两钟偏差，并将解码后的音频长度和录制时钟比较，各项偏差在 150 毫秒以内才接受这组数据。拍摄备课演示仍从首次可播放时开始。按 10 毫秒一段、均方根超过 −40 dBFS 估计合成提问的结束和 Pixel 第一段声音的开始。以互相关在实际输出中定位每句台词和跟读的原题，分别报告时间差、回到绿灯的时间和录制时钟偏差。开发版与发放版各有单独的 `speech-gaps.json`。这项测量与 `tests/studio.mjs` 记录的画面状态更新耗时分开。两者都不能用于判断真实教室的所有学生能否被听清。

网页端只把 Pixel 旁白的 `AudioStreamPlayer` 设为 `PLAYBACK_TYPE_STREAM`。这样换台词时不必在浏览器注册整段解码后的声音。原生版和固定的配乐、环境声、按键声仍使用各自的默认模式。参照 [Godot 的 Web 音频说明](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html)，单线程播放可能有额外延迟。每次升级引擎后要重测教师声音从何时开始、听完后何时轮到学生。`QA_MIX_RATE` 只为测试页建立指定采样率的音频环境，不改电脑音量、采样率或真实输入设备。

语音引擎的静音检测和文字识别分开检查。麦克风刚转绿时，开头可能只有几十毫秒的安静。对最多 1.5 秒的输入，若开头已有至少一个安静的 20 毫秒块，识别器可将这段补到 160 毫秒。首块已有声音、长句和语音活动检测仍用原有输入。两种转写继续共用一次编码。更改后复核 `tests/paired_listener.py`、标准的 93 条口令和噪声用例，同时运行 `tests/onsets.py`。后者对两种合成英语声线、23 个命令和 12 个发话时机核对控制意图。命令可能有意超出范围，未执行与被错误地执行应分开统计。

`tests/voice_residency.mjs` 在固定的 Three trips 首题检查中断、文字重听、开麦等待、口语重听和离开。测试只用弱引用统计音频对象，另列实际内存占用和浏览器回收后的对象数。固定场景下，19 项音乐和音效加 4 份循环播放副本给出空闲时的缓冲区上限。保留缓冲区的理论容量和进程常驻内存不可相加。一小时主线另测，不强制回收。WebKit 与 Firefox 三次航行用 `BASIC=1`，可用 `QA_BROWSER_PATH` 选择本机安装的 Playwright 兼容程序。虚拟输入轨道在两句话之间持续输出零值，避免 Firefox 在空音频图中缺失句尾静音。测试发话前要验证替身仍在，禁止退回真实设备。

语音回归按套串行运行。一小时耐久测试应单独跑。不要在同台机器同时做重型视频转码、多路语音推理与耐久基准。`tests/recovery.mjs` 只中断测试专用服务启动的识别进程。`tests/rehearsal.mjs` 连接环回模拟端，不会消费 API 余额。`tests/course_voice.mjs` 调整独立测试页面的时间，检查复习调度，不代表真实学生隔日表现。`tests/desktop_voice.py` 在隔离系统内从已解压的课堂包检查英语合成输入，`--auto-stop` 另测关闭页面后自动退出。第二个参数指向放置测试音频的目录，需带上 `tests/speech_fixtures.py` 生成的 `en-{choice2,guess,ice,ten_again,hundred,restated_calm,restated_gusty,restated_ice,twocrates,choose_two,too_many}.wav`。3 条岛屿解释、5 条主线换说法和 1 条超范围口令与 93 条首轮样本分开。主线听不清装货数量时，Pixel 只给句首和当前可选范围。单席和多席的口语验收都检查原始意图、解释值和座号。重新表述仅限原题、原席且没有收到有效操作的情况。任何不符的候选都必须在说 Yes 前失败。单席主线还会主动说一次不可用的数量，核对保留原题后再说完整的句子。

### 重新制作教师备课包

先生成讲义并通过 `npm run test:radio`。再按顺序运行下列命令。录制输入为英文脚本的合成学员，实际经过课堂识别器和判定。成片混合游戏音轨与同一份学员输入，不录取麦克风和系统音频。`tools/lesson_captions.py` 核对 Pixel 与模拟学员的波形并定位 35 段老师和 25 段学员语音，嵌入可开关的英语字幕，复制视频与音频流后比较散列。重新录制时动作时刻可能变动，应听完整片，检查剪辑点、字幕和章节按钮。

```sh
.cache/voice/narrator/bin/python -B tools/lesson_student.py
node tests/lesson_demo.mjs
node tools/lesson_video.mjs
.cache/voice/narrator/bin/python -B tools/lesson_captions.py
python3.12 -B tools/teacher_kit.py
npm run test:teacher
```

教师材料在 `build/classroom/0.5.0/teacher-kit/`，网站入口为 `Start here.html`。自带媒体、英文手册、课程安排、词汇试听、观察表和讲义。词汇页使用游戏里的 34 组英文释义和例子，含常速慢速共 136 条声音，可在浏览器中打印。`tests/teacher_kit.mjs` 从实际交付的 ZIP 解压，在离线浏览器中核对页面跳转和试听。备课室为静态文件，点击不会接通麦克风。

### 整理本机试玩页

可用 `QA_BROWSER=webkit npm run test:teacher` 及 `QA_BROWSER=firefox npm run test:teacher` 复验解压后的英文备课材料。交付页生成后用对应的 `QA_BROWSER` 运行 `node tests/delivery.mjs`。默认引擎为 Chromium。默认可执行文件缺失时，可用 `QA_BROWSER_PATH` 明确指定已安装且与 Playwright 兼容的本机测试浏览器。每次查看日志中的真实版本。

在标准游戏、课堂包、宣传材料和备课包均已生成后运行 `npm run delivery`，再运行 `npm run test:delivery`。前一项生成 `build/Play Tidewatch.html` 和配套的 `Tidewatch-0.5.0-SHA256SUMS.txt`。后一项从磁盘重新计算校验值，并在离线浏览器中检查系统切换、链接和文件下载。重新打包后要同步更新这两份文件。发放检查还会标出同名带编号的旧副本。先逐字节确认来源，把旧构建留在本机的验收归档，再次核对发放目录。试玩页用相对路径，带走时可只复制需要的 ZIP，单独复制该页无法运行游戏。
