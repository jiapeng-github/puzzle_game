# 趣玩小岛

Flutter 离线家庭益智游戏，包含五子棋、2048、消消乐、趣味航线、数独、记忆翻牌、萌宠叠叠消。V2 使用独立 Dart 规则包、统一结算及 SQLite 存储，界面采用 Stitch 确认的活泼卡通风格。

## 在 VS Code 开发

1. 安装 Flutter SDK 和 Android SDK；VS Code 安装工程推荐的 Dart、Flutter 扩展。
2. 用 `Flutter: Change SDK` 选择自己的长期 Flutter 安装目录，运行 `flutter doctor -v` 检查 Android 工具链与设备。
3. 在工程根目录运行：

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

选择安卓模拟器或已开启 USB 调试的安卓设备，然后按 F5。`.vscode/launch.json` 已配置调试和性能检查入口。应用锁定横屏，保留 `com.family.puzzle_game` applicationId。

验证工具链：Flutter 3.47.6 / Dart 3.13.5（macOS ARM64）。本机 Flutter SDK 位于 `/Users/penn/Development/flutter`，其他机器需选择自己的 SDK 路径；其他 SDK 版本请先运行 `flutter pub get` 验证兼容性。

Android 构建配置为 Gradle 9.3.1、AGP 9.1.1、Kotlin Gradle Plugin 2.4.0。`compileSdk` 和 `targetSdk` 均显式设为 37（Android 17），`minSdk` 继续跟随 Flutter，升级目标版本不意味着只支持 Android 17。SDK Manager 需要安装 Android SDK Platform 37；AGP 默认 Build Tools 仍为 36.0.0。可使用 JDK 25 运行 Gradle，应用的 Java/Kotlin 字节码目标仍为 17。Gradle 的 Java 25 支持见[官方兼容表](https://docs.gradle.org/current/userguide/compatibility.html)。

Manifest 声明 `android:appCategory="game"`，符合 Android 17 对游戏保留的横屏限制例外，见[官方说明](https://developer.android.com/about/versions/17/changes/ff-restrictions-ignored)。仍需在手机、平板和分屏环境验证布局与音频前后台切换。

目前保留 Flutter 模板的 `android.newDsl=false` 和 `android.builtInKotlin=false` 兼容配置，继续使用独立 Kotlin 插件，待应用和 Android 插件统一迁移后再启用内置 Kotlin。Flutter 通常优先使用 Android Studio 自带的 JDK；如需指定其他 JDK，可运行 `flutter config --jdk-dir="你的 JDK 25 安装目录"`，此设置会影响本机其他 Flutter 工程。用 `flutter doctor -v` 核对 SDK，安装完成后用 `cd android && ./gradlew --version` 核对实际运行 JVM。

```sh
flutter build apk --debug
# 按 CPU 架构生成较小的独立安装包，常见平板选择 arm64-v8a
flutter build apk --release --split-per-abi
# 发布前需自行配置正式签名；当前 Android 工程仍沿用原调试签名配置。
```

向测试人员交付新版时，递增 `pubspec.yaml` 中 `+` 后的构建号，并记录源码提交、构建类型、ABI、APK 内的版本和 SHA-256。Flutter 的 ABI 分包会在 Android `versionCode` 中编码 ABI，因此请从实际 APK 读取版本。需要保留存档时，使用相同签名和相同 ABI 的新版包覆盖安装。

```sh
apk=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
git rev-parse HEAD
apkanalyzer apk summary "$apk"
shasum -a 256 "$apk"
```

排查 x86_64 模拟器的 Debug 启动时，可用 `flutter build apk --debug --target-platform android-x64` 只打目标架构，缩短安装时间。在 TCG + swangle 环境遇到宿主 QEMU 渲染崩溃时，可在应用退出后运行 `adb -s emulator-5554 shell am start -n com.family.puzzle_game/.MainActivity --ez enable-impeller false` 做对照，并在复测记录中注明该次启动参数。

2026-10-04 已完成 Android Debug APK 构建，并在 Android Studio 内的 Pixel Tablet API 37 ARM64 模拟器（`emulator-5554`）安装启动，确认进入六游戏大厅。构建使用 Java 25，已补齐 NDK 28.2.13676358、CMake 3.22.1，以及插件需要的 Platform 35/36。Release 构建和真机音频仍未验证。

本机首次构建遇到 Maven TLS 握手失败和 Google 存储下载慢的问题。成功运行时仅为该进程指定 TLS 1.2、清空继承的代理，并使用 [Flutter 文档列出的 CFUG 镜像](https://docs.flutter.dev/community/china)下载引擎；没有关闭证书验证或修改全局代理。以下为本机已验证的启动配置，其他机器需替换 JDK、Flutter 路径及设备 ID：

```sh
FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn \
GRADLE_OPTS="-Dorg.gradle.java.home=/Library/Java/JavaVirtualMachines/jdk-25.jdk/Contents/Home -Dhttps.protocols=TLSv1.2 -Djava.net.useSystemProxies=false -Dhttp.proxyHost= -Dhttps.proxyHost= -DsocksProxyHost= -Dhttp.nonProxyHosts=* -Dhttps.nonProxyHosts=*" \
  /Users/penn/Development/flutter/bin/flutter --no-version-check run -d emulator-5554
```

Java 25 的 `restricted method` 警告本身不代表构建失败，应查看后面的 `What went wrong`。当前使用的独立 Kotlin 插件兼容模式也会产生迁移警告，但本次 Debug 构建已通过。

Android Studio 顶栏启动已验证：`android/build.gradle.kts` 为 `io.flutter` 引擎依赖优先配置 CFUG Maven 镜像，避免 IDE 未继承终端环境变量时卡在 Google 存储下载。该仓库仅匹配 `io.flutter`，保留其余仓库及 HTTPS 校验。选择 Pixel Tablet 与 `main.dart` 后运行即可；Java native access、Kotlin 迁移和 SDK XML 警告在当前工具链仍可能出现，不等于构建失败。

## 代码结构

- `packages/puzzle_rules/`：无 Flutter/SQLite 依赖的纯 Dart 包。包含可序列化随机源、不可变规则状态、七游戏转换、数独唯一解及策略分级、叠叠消关卡与求解、奖励和榜单比较。
- `lib/v2/controller.dart`：单调时钟、暂停与恢复、异步 AI、输入串行化、存档及结算协调。
- `lib/v2/storage.dart`：SQLite v5 增量迁移、快照、事务结算、关卡领奖记录、奖励账本、历史数据与设置。
- `lib/v2/app.dart`、`play.dart`、`records.dart`：大厅、角色与开局配置、七游戏、公共暂停/结算、排行榜及个人历史。
- `lib/v2/stack_match.dart`：萌宠叠叠消的关卡选择、叠牌棋盘、收集槽、暂存、道具和结算界面。
- `lib/v2/design.dart`、`boards.dart`、`illustrations.dart`：Stitch 风格的主题、组件、棋盘和原创矢量插画。
- `lib/v2/sound.dart`：按场景复用原音乐与音效，支持音量、静音及后台暂停；未映射或缺失的音效静默处理。
- `test/`：规则、事务、恢复、分组排行和横屏布局测试。

旧页面和旧积分更新入口已移除；旧实现可通过 Git 历史查阅。没有移除原音频文件。

## 规则与数据

以 [V2 规则](docs/GAME_RULES_V2.md) 为规则依据，以 [UI目录](docs/UI_V2_CATALOG.md) 为设计依据。[实现与验收记录](docs/IMPLEMENTATION_V2.md) 说明本轮验证范围。

- 正常返回大厅保存可续局，只有明确放弃才以0积分结束；每游戏最多一份活动存档。
- 角色、模式、难度、随机状态在局内冻结。系统返回和后台切换均进入遮挡盘面的暂停状态。
- 游戏成绩与家庭积分分开。结果和多人奖励同事务保存；相同结果重试返回原收据，不重复发奖。
- 周榜按上海时间周一划分，以结束时间归属；旧版总积分单独保留，不混入新版榜单。
- 升级沿用原 `puzzle_game_v2.db`，数据库版本升至5；保留已有 `.pre-v4` 备份、原 `players` 和 `game_records` 表及六款游戏存档。v5 增加关卡领奖表和实际结算回执，不重算历史积分。
- 新账户表使用稳定角色ID `boy/girl/dad/mom/grandpa/grandma`，不再使用名字或 `hashCode`。

## 飞行棋冒险模式

新开局默认冒险，可切回经典。棋盘铺满横屏主区域，无常驻侧栏；新增加速、单次护盾与陨石格，模式分别进入游戏纪录榜。

冒险新局固定由红队（1号位）先掷骰，开局设置中的1号位为真人；初始掷骰次数为0，16架飞机均在基地，第一次有效操作后开始计时。经典模式保留随机先手。继续存档保留原回合、骰子、飞机位置及随机状态；旧存档或规则配置中的电脑首席仍正常自动行动。

[规则与实现说明](docs/FLIGHT_ADVENTURE_V3.md) · [Stitch 定稿与 Flutter 对照](docs/flight-v3-comparison.html)

## 萌宠叠叠消

背景音乐使用用户提供的 `bfcmusic-children-happy-music-507310.mp3`，约50.5秒，原音频直接复制为 `assets/audio/music/stack_match_music.mp3` 并循环播放，未裁剪或转码。暂停、后台和满槽救援会暂停音乐，结算先停止音乐再播放结算音效。

宽屏大厅可直接看到七款游戏，较窄窗口可滚动浏览。提供三档难度各5关及12张牌教学；7格收集槽、三张消除、撤回3次、洗牌3次、暂存1次。满槽时先消除再判断救援，救援期间暂停计时与音乐，返回大厅保存该状态。

新关卡采用 `stack-v2`，每档第1～5关逐步增加牌量、图案种类与同类牌的交错程度：

| 难度 | 第1关 | 第2关 | 第3关 | 第4关 | 第5关 | 叠牌层数 |
| --- | --- | --- | --- | --- | --- | --- |
| 入门 | 24张 | 30张 | 36张 | 42张 | 48张 | 2层 |
| 标准 | 48张 | 54张 | 63张 | 72张 | 81张 | 3层 |
| 挑战 | 72张 | 90张 | 108张 | 126张 | 144张 | 4层 |

每个角色、每档分别解锁：第1关默认开放，前一关通关且结算保存成功后开放下一关，已通关关卡可重玩。使用道具通关也解锁，教学、失败、放弃不解锁。进度从 SQLite 已提交的通关记录恢复；旧版通关记录可继承，但历史跳关记录不绕过尚未完成的前置关卡。旧存档继续沿用原布局，新开局使用新版；不同关卡版本的成绩和首次领奖仍分别保存。

每关都有经规则回放验证的无道具解法。洗牌在独立 isolate 中重排剩余棋盘牌面，保留图案数量、遮挡关系、收集槽和暂存区，完整回放确认可通关后才扣次数；暂停后丢弃旧结果。洗牌计为辅助，可撤回但不返还次数，满槽救援期间不可使用。旧存档的提示使用记录保留，旧提示操作已移除。关卡几何为宽幅分层牌阵，牌面复用现有动物素材，逐个图案裁切并等比例居中显示。

通关基础积分为10/20/30，独立完成再加10；每角色、关卡版本、难度、关卡的每项奖励只领取一次。重复通关仍保存成绩，先辅助后独立完成仅补发10分。教学、失败、放弃不计分。排行按相同关卡与辅助状态分组，用时优先、动作数次之。

[规则与 Stitch 设计](docs/stack-match-design.html) · [Flutter 对局截图](docs/stack-match/flutter/play.png) · [开局截图](docs/stack-match/flutter/setup.png) · [结算截图](docs/stack-match/flutter/result.png)

[洗牌后对局截图](docs/stack-match/flutter/play-shuffled.png) · [动物卡面检查](docs/stack-match/flutter/card-patterns.png)

```sh
dart run tool/verify_stack_match.dart
flutter test tool/stack_match_preview_test.dart
```

第二条命令将实际 Flutter 截图写入 `docs/stack-match/flutter/`，覆盖平板及960×432大字体布局，不访问玩家数据。

2026-10-25 验证：静态检查无问题，全量155项测试通过；15关无道具解法及偏离原路线后的残局求解均通过回放。新界面使用离线中文字体检查1280×800、960×432以及1.4倍字体，棋盘、7槽、3暂存位和道具按钮完整可见。Android Debug APK 构建通过；当前未连接安卓设备，本轮尚未验证真机触控和实际音频。

2026-10-26 更新：提示替换为洗牌，修正卡面裁切；静态检查无问题，全量165项测试通过。15关连续洗牌3次与完整通关回放通过，60个含取牌和暂存的残局重排通过。实际字体截图覆盖洗牌后的棋盘、收集槽、暂存区及9种动物图案，检查了平板和小屏大字体布局。

同日交互更新：卡片移除名称文字；点击轻压后沿弧线飞入收集槽，同类牌为新牌平移让位，落位后轻弹。三张相同牌一起高亮、聚合缩小并淡出，伴随星点，剩余牌随后补位；最后一组动画完成后再展示结算。规则与存档立即提交，暂停或窗口尺寸变化会安全结束画面过渡；减少动效时直接更新。完整回归与实际截图共173项通过，包含连续点击、暂存归还、最终三消、暂停、尺寸变化及减少动效。

## 视觉预览与素材

[Stitch 原稿与实际界面对照](docs/stitch-comparison.html) · [大厅实际 Flutter 截图](docs/previews/home.png) · [横屏手机数独截图](docs/previews/sudoku.png) · [消消乐截图](docs/previews/match3.png)

六个家庭头像、动物及水果图案由内置 image_gen 生成并保存在 `assets/images/stitch/`；棋盘、入口几何图案和装饰由 Flutter 绘制，不依赖联网图片。图标使用 Flutter Material Icons。Noto Sans SC、Rubik、Plus Jakarta Sans 已随应用离线打包，字体及 OFL 许可证位于 `assets/fonts/`，预览加载同一套字体。

需要重新导出实际界面截图时：

```sh
flutter test tool/preview_test.dart
```

该命令写入 `docs/previews/`；普通 `flutter test` 不会更新截图。

## 音频映射

| 场景 | 现有素材 |
| --- | --- |
| 大厅、排行 | `home_music.mp3` |
| 原六款游戏 | 显式映射 `game1_music.mp3` 至 `game6_music.mp3` |
| 萌宠叠叠消 | 复用 `game6_music.mp3`；取牌、消除、撤回/暂存使用已有对应音效 |
| 五子棋落子、2048移动 | `piece.mp3`、`move.mp3` |
| 三消、掷骰、飞机移动 | `eliminate.mp3`、`dice.mp3`、`plane.mp3` |
| 数独正确填写、翻牌/配对、完成 | `fixed.mp3`、`turn.mp3`、`right.mp3`、`winning.mp3` |

音频位于 `assets/audio/`。错误、按钮点击等无适配素材的场景暂不播放音效，不复用不合适的声音。
