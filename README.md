# MacPet · 桌宠引擎

一个 macOS 桌宠运行时：透明置顶窗口、像素渲染、物理、状态机、拖拽、地面阴影、粒子特效全部由引擎负责；**具体角色是数据包**，不需要改 Swift 代码。

当前源码自带两套新版像素角色，以下是静态帧对照：

| 橘猫 · 全身步态与团卧睡姿 | 史莱姆 · 软体动作 |
| --- | --- |
| ![橘猫动画帧对照](docs/images/cat.png) | ![史莱姆动画帧对照](docs/images/slime.png) |

戴青色铃铛项圈的橘猫以完整帧表现全身步态、团卧呼吸，并提供梳毛 `groom`、伸展 `stretch`、张望 `look`、哈欠 `yawn`。开启自动睡眠和日常小动作时，橘猫会在睡前打哈欠。薄荷色史莱姆头顶的嫩芽会随身体倾斜，提供摇摆 `sway` 和鼓起 `puff`。两包都设 `rendering.proceduralMotion: false`，避免整窗起伏与逐帧身体动作叠加。它们的画布、动作和行为参数各自配置，使用同一份引擎。

[![Build](https://github.com/YakutsukuriYuu/MacPet/actions/workflows/ci.yml/badge.svg)](https://github.com/YakutsukuriYuu/MacPet/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/YakutsukuriYuu/MacPet?display_name=release)](https://github.com/YakutsukuriYuu/MacPet/releases/latest)

---

## 下载

从 [Releases](https://github.com/YakutsukuriYuu/MacPet/releases/latest) 下载最新版：

- `MacPet-<version>-macos-universal.zip`（推荐，解压后把 `MacPet.app` 拖进 Applications）
- `MacPet-<version>-macos-universal.dmg`
- `SHA256SUMS.txt` 校验

要求 **macOS 13+**，universal（Apple Silicon + Intel）。当前 Release 使用 **ad-hoc 签名、未公证**，首次打开请右键 App → 打开，或执行：

```bash
xattr -dr com.apple.quarantine /Applications/MacPet.app
```

---

## 检查更新

将 MacPet 拖入“应用程序”后再启动。菜单栏提供“检查更新…”和“自动检查并安装更新”。默认每天检查一次 GitHub 最新正式 Release 的 `appcast.xml`，由 [Sparkle](https://sparkle-project.org/) 验证清单和 ZIP 的 Ed25519 签名。自动更新在后台下载，通常会在退出时安装，也可以按提示立即重启安装。关闭自动更新后仍可手动检查。v0.8.0 的更新器无法启动。使用 v0.8.0 或更早版本时，请先手动安装 v0.8.1 或更高版本。

### 维护者发布

- 首次发布前将与 `build.sh` 中 `SUPublicEDKey` 配对的 Sparkle 私钥配置为仓库 Actions Secret `SPARKLE_PRIVATE_KEY`。私钥应保存在钥匙串并另做安全备份，切勿提交到仓库。更换公钥需要先用旧密钥签发过渡版本。
- 通过 Release 工作流输入递增的 `X.Y.Z`，或推送对应的 `vX.Y.Z` 标签。工作流用该版本号设置应用版本和构建版本，生成通用 ZIP、DMG、校验和与签名清单。普通分支推送不触发更新。
- 发布后核对 [最新更新清单](https://github.com/YakutsukuriYuu/MacPet/releases/latest/download/appcast.xml) 和 ZIP 均可下载。正式版必须携带清单，否则客户端无法检查更新。Sparkle 更新签名与 Apple Developer ID 签名、公证彼此独立。

## 从源码运行

```bash
./build.sh
open "build/MacPet.app"
```

要求 macOS 13+、Xcode / Swift 工具链。首次运行如果被 Gatekeeper 拦（本地构建一般不会），右键 App → 打开。

菜单栏 🐱 → **宠物** 里切换角色；**打开宠物文件夹** 会打开用户角色目录。

---

## 引擎能力

- **窗口**：透明、无边框、置顶、不抢焦点、无 Dock 图标、跟随所有 Space
- **渲染**：PNG 帧按整数倍最近邻放大，锐利不糊；支持水平镜像、垂直压缩/拉伸，完整帧动作可关闭程序化整窗起伏
- **动画**：按固定核心语义播放；缺失语义动画回退到 `idle`，缺少 `blink` 则跳过覆盖；眨眼只覆盖普通 idle，走路时跳过
- **物理与范围**：重力、抛掷、弹跳、落地压扁回弹；支持拖矩形自定义活动区域，或使用屏幕/多显示器边界
- **商店与金币**：游戏自然结束赚金币，跨角色共享钱包与食物背包，可购买零食、正餐并喂食；即时保存、结算防重
- **行为**：固定核心行为（发呆、随机走动、到边缘停步、自动睡觉、点击/双击/拖拽/抛出）+ 角色可配置的一次性日常动作，无脚本
- **日常动作**：地面 idle 安静期按权重和冷却播放自定义 clip；点击、拖拽、跳跃、睡觉、隐藏、切包优先中断，不延迟自动睡觉
- **表现**：地面软阴影（接地尺寸与透明度可配，随高度收缩变淡）、爱心/Zzz/灰尘/汗滴/惊叹号/星光粒子
- **说话**：环境台词 + 点击/拖拽台词，气泡跟随宠物；频率、台词、气泡颜色/锚点由角色包控制
- **设置窗口**：独立原生页面调整当前角色的倍率、走路速度、自动睡觉、跳跃力度、日常小动作开关、说话节奏、粒子开关、阴影；按角色持久化，可一键恢复角色默认
- **角色包**：画布尺寸、帧、动画、帧率、日常动作列表/权重/冷却、行为参数、特效颜色、阴影、缩放全部可配
- **工具**：`--list-pets`、`--validate-pet`、`--export-preview`、`--pet`、`--pets-dir`

## 交互

| 操作 | 反应 |
| --- | --- |
| 左键单击 | 开心 + 爱心，有时说一句 |
| 左键双击 | 下蹲蓄力 → 起跳 → 空中拉伸 → 落地压扁回弹 + 灰尘 |
| 按住拖动 | 被拎起（瞪眼、汗滴、说一句），松手按速度抛出 |
| 右键 | 哄睡/叫醒、逗它一下、游戏、商店、活动范围、切换宠物、大小、隐藏、退出 |
| 菜单栏 🐱 | 显示/隐藏、哄睡/叫醒、逗它一下、游戏、商店与金币余额、活动范围、宠物、大小、居中、设置…、退出 |

### 游戏室

从菜单栏或右键宠物的 **游戏** 子菜单选择一款。三款窗口游戏共用当前角色的动画，保留角色原有像素比例。点击「开始游戏」或按空格开局。按 Esc 暂停或继续，切换窗口、最小化、关闭窗口或切换游戏时自动暂停。在同一次运行中重新打开即可继续。切换角色或重新加载角色包前，可以选择取消操作以保留进度。退出应用后不保留未完成的局。

| 屋顶追星 | 潮汐钓场 | 星灯小径 |
| --- | --- | --- |
| ![屋顶追星](docs/images/arcade-rooftop.png) | ![潮汐钓场](docs/images/arcade-fishing.png) | ![星灯小径](docs/images/arcade-stars.png) |
| 45 秒、3 条命。点击或按空格跳跃，再按一次二段跳。每组收齐三颗星并越障，连续三组起获得连击加分。 | 55 秒。等浮漂下沉再按住鼠标或空格收线。红区松手降张力，别让鱼线长时间松弛。每第五条是金月鱼。 | 5 关，不限时。点击方块顺时针旋转，把电源连到所有星灯。空格提示下一块，少走弯路得分更高。 |

开发时可运行 `build/MacPet.app/Contents/MacOS/DeskPet --arcade rooftop`，将 `rooftop` 换为 `fishing` 或 `stars` 即可直接打开其他游戏。

### 接零食

从菜单栏或宠物右键的 **游戏 → 接零食** 开始，3 秒准备后游玩 40 秒；左右移动鼠标控制宠物，无需按住鼠标。普通零食基础 10 分、金色零食基础 30 分，连续接到 5 / 10 个后倍率升为 2× / 3×；漏接只中断连击，不扣分。结束显示本轮结果和当前角色的最高分（best），可点“再来一局”；最高分按角色分别保存。

接零食直接控制桌宠，对局中会暂时停用商店、设置和角色切换等冲突操作。可用「结束本局」提前退出。橘猫接小鱼干与金色小鱼干，史莱姆接能量球与金色能量球。角色包可用根级 `games.catchSnacks` 自定义道具 PNG、接取动画与结束台词；结束台词尊重说话开关。未配置的旧 `formatVersion: 1` 包仍可玩，使用内置饼干、金星和 `happy`（缺失时 `idle`），见[格式规范](docs/PET_FORMAT.md#91-接零食gamescatchsnacks可选)。

---

## 活动范围

菜单栏或右键 **活动范围 → 框选范围…**，在一块屏幕上拖出矩形后松手确认；Esc 或右键取消。宠物沿矩形底边走动，拖动、抛落、跳跃和接零食游戏都使用同一区域。可通过“显示范围”短暂查看边框，或“恢复全屏”取消限制。

范围在所有角色之间共享，并按显示器和相对比例保存在本机。切换角色、缩放或屏幕变化时自动修正；范围太小时扩展至能容纳当前角色，显示器断开时回退可用屏幕。重新框选会结束正在进行的游戏。

## 金币与食物商店

菜单栏或右键 **商店…** 可查看钱包、购买食物和使用背包。初始余额为 0，金币和库存由所有角色共享，购买及喂食后立即保存，重启仍保留。“恢复角色默认”不会重置钱包。

| 商品 | 价格 | 使用效果 |
| --- | --- | --- |
| 小零食 | 5 金币 | 消耗一份，当前宠物开心并出现爱心 |
| 正餐 | 15 金币 | 消耗一份，提供更长的开心表现、爱心和星光 |

四款游戏自然结束后，按 **每 10 分兑换 1 金币，向下取整** 结算；零分没有奖励。最高分按角色和游戏分别保存。提前结束不发金币，也不刷新最高分。同一局不会重复入账。游戏中的掉落零食只计分，不直接加入背包。

喂食成功才扣库存；正在游戏、拖动、下落或准备跳跃时不能喂食。关闭说话后仍可在商店看到购买和喂食结果。

原生界面截图：[活动范围](docs/images/activity-area.png) · [食物商店](docs/images/shop.png)。

## 设置窗口

菜单栏 🐱 → **设置…** 打开当前角色的独立设置页：

- **宠物**：大小、显示/隐藏、回到屏幕中央
- **行为**：走路速度、自动睡觉与等待时间、跳跃力度、日常小动作开关
- **说话**：启用、最短/最长间隔、气泡停留时间（台词本身在 `pet.json`）
- **粒子特效**：爱心 / Zzz / 灰尘 / 汗滴 / 惊叹号 / 星光
- **阴影**：开关、不透明度

设置是**用户覆盖层**：只影响当前角色，保存在 `UserDefaults`（`petOverrides.<id>`），不会修改角色包；换角色会读取各自的覆盖。“恢复角色默认”会清空覆盖并把倍率恢复为角色默认。

## 做一个自己的桌宠

```bash
# 用史莱姆示例生成脚手架
python3 tools/new_pet.py ~/Desktop/my-pet "我的桌宠"

# 替换 frames/ 里的 PNG，改 pet.json，然后校验 + 预览
./.build/release/DeskPet --validate-pet ~/Desktop/my-pet
./.build/release/DeskPet --export-preview ~/Desktop/my-pet /tmp/my-pet.png
```

安装：菜单栏 → 宠物 → 打开宠物文件夹 → 把文件夹放进去 → 重新加载角色列表。

完整教程：[docs/MAKING_A_PET.md](docs/MAKING_A_PET.md)
格式规范：[docs/PET_FORMAT.md](docs/PET_FORMAT.md)
引擎架构与扩展边界：[docs/ENGINE.md](docs/ENGINE.md)

最小清单只需要 `idle`；其他动画和日常动作可选：

```json
{
  "formatVersion": 1,
  "id": "my-pet",
  "name": "我的桌宠",
  "canvas": { "width": 32, "height": 36 },
  "animations": {
    "idle": { "frames": ["frames/idle1.png", "frames/idle2.png"], "fps": 1.2, "loop": true },
    "walk": { "frames": ["frames/walk0.png", "frames/walk1.png"], "fps": 8, "loop": true }
  }
}
```

要加日常动作，在 `animations` 里提供自定义 clip，再用根级 `idleActions` 登记，例如 `[{ "animation": "groom", "weight": 2, "cooldown": 28 }]`。clip 沿用 `frames` / `fps` / `loop`，调度时强制一次播放；不得引用 `idle` / `walk` / `blink` / `sleep` / `happy` / `drag` / `fall` 或不存在的 clip，否则校验报错。动作间隔由 `behavior.idleActionEvery` 配置，用户可在设置中切换“日常小动作”。这些都是 `formatVersion: 1` 的可选扩展，旧角色包无需迁移；完整默认值与调度规则见[格式规范](docs/PET_FORMAT.md#41-一次性日常动作idleactions可选)。

---

## 命令行

```bash
# 列出引擎能发现的角色（含搜索路径提示）
./.build/release/DeskPet --list-pets

# 校验角色包（错误 + 警告），退出码可用于 CI
./.build/release/DeskPet --validate-pet Resources/Pets/slime

# 把所有动画渲染成对照图
./.build/release/DeskPet --export-preview Resources/Pets/orange-cat /tmp/cat.png

# 用指定角色/目录启动
open "build/MacPet.app" --args --pet slime
open "build/MacPet.app" --args --pets-dir /path/to/pets

# 开发辅助
./.build/release/DeskPet --settings
./.build/release/DeskPet --pet slime --snapshot-window /tmp/view.png
./.build/release/DeskPet --demo   # 1s 台词+爱心 → 3s 睡觉 → 7s 起跳 → 9s 切换角色（若有）
./.build/release/DeskPet --pet orange-cat --demo-actions  # 依次预览当前角色声明的日常动作
```

角色搜索顺序（同 `id` 先找到的优先）：

1. `--pets-dir <目录>`
2. `~/Library/Application Support/MacPet/Pets/`
3. App 内置 `Contents/Resources/Pets/`
4. 当前目录 `Resources/Pets/`（开发用）

---

## 工程结构

```
Package.swift
build.sh                      构建 + 打包 MacPet.app（含 Resources/Pets）
Resources/Pets/
  orange-cat/                 像素橘猫：全身步态、团卧、groom/stretch/look/yawn
  slime/                      史莱姆：软体动作、sway/puff
Sources/DeskPet/
  main.swift                  入口与 CLI 参数
  AppDelegate.swift           启动、选角色、切换/重载、无角色提示
  PetPack.swift               清单模型、默认值、校验
  PetLibrary.swift            角色发现（用户/内置/开发目录）
  PetAssets.swift             PNG → 缩放/镜像/压缩 → CGImage
  PetAnimator.swift           语义状态 → 动画帧
  Arcade/                     窗口游戏、输入、暂停、场景与动画
  CatchSnacksController.swift 桌面接零食游戏及宠物控制
  GameResult.swift            游戏结算与角色纪录
  PetBrain.swift              状态机、物理、拖拽、动画调度、粒子触发
  PetSettings.swift           按角色的设置覆盖层与合并逻辑
  SettingsModel.swift         设置页数据模型、防抖应用、持久化
  SettingsView.swift          独立设置窗口（SwiftUI）
  GroundShadow.swift          地面软阴影窗口
  Effects.swift               屏幕级粒子层
  PetWindow.swift             透明置顶 NSPanel
  PetView.swift               最近邻绘制 + 鼠标事件
  MenuBarController.swift     菜单栏/右键菜单/宠物列表
  Preferences.swift           当前角色、每角色倍率、位置
  PetCLI.swift                list/validate/export-preview
  PixelTypes.swift            Facing / PixelColor
tools/
  gen_cat.py                  橘猫美术生成器（输出 PNG 包）
  gen_slime.py                史莱姆美术生成器
  new_pet.py                  角色包脚手架
docs/
  PET_FORMAT.md               角色包格式规范
  MAKING_A_PET.md             角色制作教程
  ENGINE.md                   引擎架构与扩展边界
```

---

## 开发

美术源在 `tools/gen_cat.py` / `tools/gen_slime.py`，生成到 `Resources/Pets/`：

```bash
python3 tools/gen_cat.py
python3 tools/gen_slime.py
./build.sh
```

仅重建两包的 16×16 RGBA 游戏道具与补齐可选 `games.catchSnacks` 默认字段，可执行以下命令；只使用 Python 标准库，不触碰角色帧或预览图，并保留现有游戏配置。完整角色生成也会重建道具、保留 `games`，不删除旧帧文件。

```bash
python3 -I tools/gen_cat.py --games-only
python3 -I tools/gen_slime.py --games-only
```

引擎没有第三方依赖。所有窗口和状态机在主线程，`PetBrain` 以 60Hz 驱动物理和位置；粒子层只在有粒子时运行。

### 边界

当前是**内容驱动**引擎：固定核心行为 + 可配置的一次性日常动作，角色不执行脚本。角色能定义外观、动画、日常动作列表/权重/冷却、时序参数、特效/阴影/缩放；日常动作仅在地面 idle 的安静期、鼠标未按住时播放，不更新 `lastInteraction`，自动睡觉到期优先。新增“爬窗口、跟随鼠标、养成、语音”等行为逻辑仍需要扩展引擎，见 [docs/ENGINE.md](docs/ENGINE.md)。

其他限制：单角色在场、仅 PNG 逐帧、仅水平镜像、无开机自启。

---

## 许可证

[MIT](LICENSE) © 2026 YakutsukuriYuu
