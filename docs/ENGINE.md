# 引擎架构

目标：把“桌宠运行时”和“具体角色”彻底分开。引擎负责窗口、渲染、动画播放、物理、交互、阴影和粒子；角色只提供 PNG + `pet.json`。

当前是 **内容驱动（content-driven）** 引擎：角色可以定义外观、动画、时序参数、特效开关/颜色、阴影和缩放，也能配置一次性日常动作。**核心行为状态机是固定的**（发呆/走/睡/拖拽/抛掷/开心）；日常动作是在空闲期播放的角色动画，不执行脚本。爬窗口、跟随鼠标等新行为逻辑仍需要扩展引擎。

---

## 运行时结构

```
AppDelegate
  ├─ PetLibrary ── 扫描 --pets-dir / 用户目录 / App 内置 / 开发目录
  │     └─ PetPack ── pet.json + 帧文件 + 解析后的行为/特效/阴影
  ├─ PetBrain（60Hz）
  │     ├─ PetAnimator ── 语义状态 → 动画 → 当前帧
  │     ├─ PetAssets   ── PNG → 整数倍缩放/镜像/压缩拉伸 → CGImage
  │     ├─ PetWindow   ── 透明置顶、不抢焦点
  │     ├─ GroundShadow── 独立点击穿透阴影窗口
  │     ├─ EffectsController ── 屏幕级点击穿透粒子窗口
  │     └─ SpeechController ── 跟随宠物的点击穿透说话气泡
  ├─ MenuBarController ── 显示/隐藏、哄睡、逗它、宠物切换、大小、设置、退出
  └─ SettingsWindowController ── SwiftUI 设置窗口 → SettingsModel → PetBrain
```

所有 UI 和状态机都在主线程；`PetBrain` 用 60Hz `Timer` 驱动物理和窗口位置。粒子动画在 `EffectsController` 自己的 60Hz 定时器里，只在有粒子时运行。

---

## 文件职责

| 文件 | 职责 |
| --- | --- |
| `PetPack.swift` | 清单模型、默认值解析、结构/文件校验、加载入口 |
| `PetLibrary.swift` | 搜索路径、扫描角色包、去重、用户/内置目录 |
| `PetAssets.swift` | 加载 PNG，按整数倍渲染（最近邻）、镜像、垂直压缩拉伸，带缓存 |
| `PetAnimator.swift` | 语义状态与自定义 clip → 动画帧；循环/一次性采样；缺失语义动画回退 |
| `PetBrain.swift` | 固定核心状态机、日常动作调度与中断、物理、漫游、拖拽、压缩回弹、粒子触发、角色切换 |
| `GroundShadow.swift` | 按角色尺寸/透明度绘制地面软阴影，动态调整独立窗口并随离地高度更新 |
| `Effects.swift` | 粒子类型/精灵/生命周期/渲染 |
| `Speech.swift` | 说话气泡窗口、文字排版、跟随与淡入淡出 |
| `MenuBarController.swift` | 菜单栏和右键菜单，宠物列表、大小预设、设置入口 |
| `PetSettings.swift` | 按角色的用户覆盖层（行为/特效/说话/阴影）与合并 |
| `SettingsModel.swift` | 设置页草稿、防抖提交、只覆盖当前角色 |
| `SettingsView.swift` | SwiftUI 设置窗口与窗口控制器 |
| `AppDelegate.swift` | 启动、选角色、切换/重载、无角色提示 |
| `PetCLI.swift` | `--list-pets`、`--validate-pet`、`--export-preview` |
| `PixelTypes.swift` | `Facing`、`PixelColor` 等基础类型 |

---

## 内容与引擎的边界

### 角色包能做的

- 任意 `canvas.width × canvas.height` 的 PNG 帧（同包内尺寸一致）
- 核心语义动画：idle / blink / walk / sleep / happy / drag / fall
- 自定义一次性日常动作：在 `animations` 提供 clip，用根级 `idleActions` 登记名称、权重与冷却
- 帧率、循环、语义动画缺失回退（缺少 blink 时跳过眨眼覆盖）
- 行为参数：速度、走路时长、发呆间隔、睡眠时间、跳跃初速度、重力、眨眼节奏、日常动作开关与间隔
- 粒子开关、颜色与生成锚点
- 环境/点击/拖拽台词、说话频率、气泡颜色与气泡锚点
- 阴影开关、尺寸、透明度
- 默认缩放与可选倍率、是否镜像、是否启用压缩拉伸、是否叠加程序化整窗起伏（`rendering.proceduralMotion`）
- 元信息、`formatVersion`
- 内置“接零食”的道具 PNG、接取动画和结束台词（`games.catchSnacks`）；游戏规则由引擎固定

### 必须改引擎才能做的

- 新的状态（例如“爬窗口边缘”“跟随鼠标”、持续饥饿与成长等养成机制）；当前喂食复用开心动画与粒子反馈
- 新粒子的形状/物理（当前形状由引擎提供）
- 自定义气泡形状/字体/打字机动画（当前是固定圆角气泡 + 13pt 系统字体）
- 新的素材类型（GIF/WebP/精灵图集）
- 按朝向使用不同帧（当前只有镜像）
- 多角色同时在场
- 声音、语音、AI 对话

这些是 v1 的明确边界。扩展时建议：

1. 新增语义动画键或行为参数时保持向后兼容；
2. 破坏性格式变更提升 `formatVersion`；
3. 新行为优先做成 `behavior` 参数；需要逻辑时再引入协议/插件。

---

## 活动范围与经济系统

- `ActivityArea` 保存显示器编号和相对 `visibleFrame` 的归一化矩形，`ActivityAreaSelector` 提供原生框选及短暂边框显示。范围是全局用户配置，不属于角色包或 `PetOverrides`。
- `PetBrain.activityBounds` 为统一运动边界，区域底边是 `floorY`，行走、拖动、下落、跳跃与最终显示位置均受约束。换角色或倍率时重新合法化，屏幕移除时回退可用屏幕。
- `PetGameContext.screenFrame` 保持真实屏幕可见范围用于屏幕变更校验；`arenaFrame` 供落物层、碰撞模型和宠物控制使用。HUD 独立放置，避免小区域被固定顶部留白挤没。
- `EconomyStore` 持有应用共享钱包和背包，单份 JSON 快照保存余额、库存及有限的已结算会话记录。交易立即持久化，不经过设置页防抖，恢复角色默认不会重置经济数据。
- `CatchSnacksController` 只在模型自然进入 `.finished` 时发金币：`score / 10`，向下取整。提前结束只展示分数，不发币也不更新最高分；取消不结算。同一会话重复请求不会重复发放。
- `ShopWindowController` 使用 SwiftUI 展示固定商品、余额和库存；喂食先检查库存，再由 `PetBrain.feedFood` 同步接受互动，成功后才扣库存。普通游戏掉落物只用于计分，不进入背包。
- 首版商品：`snack` 小零食 5 金币，`meal` 正餐 15 金币。喂食沿用角色的开心动画与效果设置，未增加必需角色包字段。

## 帧渲染约定

- PNG 解码后按 `scale`（设备像素/艺术像素）用最近邻放大，保证锐利。
- `scale = 用户倍率 × 屏幕 backingScale`。单帧限制为每边 8192 像素、总计 16,777,216 像素。超出预算时降低栅格倍率，保留窗口尺寸。单个桌宠的原图和渲染缓存共用 64 MiB 预算。
- 脚底 = 画布底边；窗口底边 = 地面接触线。
- 压缩拉伸绕底边做垂直缩放；顶部透明留白决定可拉伸空间。
- 朝左时水平镜像（`mirrorForFacing`）。
- 渲染结果按 `(帧路径, scale, 朝向, 压缩百分比)` 缓存，重复帧不重复解码/缩放。
- `rendering.proceduralMotion` 可选，默认 `true`，控制引擎叠加的整窗上下起伏与走路横摆。完整逐帧动作可设为 `false`，避免身体步态与窗口起伏叠加；物理位移与 `squashStretch` 仍各自生效。

内置橘猫采用新版像素造型、全身步态与团卧睡姿，并提供 `groom` / `stretch` / `look` / `yawn` 日常动作；史莱姆提供 `sway` / `puff`。两包都用完整帧表现身体动作，设置 `proceduralMotion: false`。静态帧对照见 [橘猫](images/cat.png) 和 [史莱姆](images/slime.png)。

### 地面阴影

`shadow.width` / `height` 的单位是角色原始艺术像素，乘用户倍率 `scale` 后得到窗口中的点尺寸。设离地高度 `lift = max(0, petOrigin.y - floorY)`，保持原来的收缩与淡化比例：

```text
c = clamp(1 - lift / (220 + 10 × scale), 0, 1)
宽 = shadow.width × scale × (0.58 + 0.42 × c)
高 = shadow.height × scale × (0.60 + 0.40 × c)
绘制 alpha = shadow.opacity × (0.22 + 0.40 × c) / 0.62
```

接地时 `c = 1`，尺寸就是配置尺寸乘倍率，绘制 alpha 等于 `shadow.opacity`；达到参考高度后，宽、高、alpha 分别保留接地值的 58%、60%、约 35.5%。alpha 作用于原有软渐变贴图，贴图自身的渐变仍保留。阴影窗口按实际宽高向上取整，并在每边留 4 点透明边距，避免自定义大尺寸被固定面板裁切。阴影底边仍贴 `floorY`，窗口保持点击穿透，层级仍比宠物的 floating 层低一级。

---

## 用户设置覆盖层

设置窗口是**引擎级 UI**，不是角色包的一部分。每个角色有一份 `PetOverrides`，存在
`UserDefaults` 的 `petOverrides.<id>` 里，合并顺序是：

```
角色包默认值 → 用户 Overrides → 运行时（倍率/显示状态）
```

当前暴露的字段：

- 倍率（每角色）
- `walkSpeed`、`autoSleep` + `sleepAfter`、`jumpVelocity`、`idleActionsEnabled`（“日常小动作”开关）
- 说话 `enabled`、`every`（最短/最长）、`duration`
- 六个粒子开关
- 阴影 `enabled`、`opacity`

设置页通过 `SettingsModel` 维护草稿，控件改动后 0.18 秒防抖调用
`PetBrain.setOverrides`；后者持久化并重新解析行为/说话/特效/阴影。`恢复角色默认`
清空 Overrides 并把倍率恢复到角色包的 `defaultScale`。

没有暴露的字段（`walkDuration`、`idleDelay`、`gravity`、眨眼参数、`idleActionEvery`、`idleActions` 列表、气泡颜色/台词等）
仍由角色包控制；需要扩大设置面时，扩展 `PetOverrides` 和 `SettingsView` 即可。

## 动画调度

- `PetAnimator` 维护当前语义状态或自定义 clip，以及进入时间。
- `idle`/`walk` 循环用全局时钟采样（`index = Int(now × fps) % 帧数`）；其它语义状态从进入时刻开始播放。
- 核心语义的非循环动画停在最后一帧。
- 缺失语义动画时回退到 `idle`；缺失 `blink` 时不做眨眼覆盖。
- 眨眼只在普通 `idle` 中短暂覆盖，走路时跳过，避免闭眼站姿打断全身步态。

### 一次性日常动作

角色在 `animations` 中提供自定义 clip，仍使用 `frames` / `fps` / `loop`，再通过根级数组登记，例如：

```json
"idleActions": [
  { "animation": "groom", "weight": 2, "cooldown": 28 }
]
```

- `animation` 必须引用已有的自定义 clip；不得引用固定语义 `idle` / `walk` / `blink` / `sleep` / `happy` / `drag` / `fall`，两类违规都会校验报错。
- `weight` 是正数，省略为 `1`；`cooldown` 是该动作播放结束后的最短等待秒数（Double），省略为 `30`。
- `behavior.idleActionsEnabled` 可选，默认 `true`；`behavior.idleActionEvery` 是可选 `RangeSpec`，默认 `{ "min": 8, "max": 16 }` 秒。没有动作列表的旧包不会增加日常动作。
- 只在地面 `idle` 的安静期、鼠标未按住时，从冷却结束的候选动作中按权重抽选；有其他候选时避免连续选择同名动作。clip 从第一帧开始，**无论 `loop` 怎么配置都只播放一次**，完成后返回普通 idle。
- 点击、拖拽、跳跃、睡觉、隐藏、切换角色优先中断日常动作。动作不更新 `lastInteraction`，不会推迟自动睡觉；达到 `autoSleep` 条件时优先进入睡眠。
- 设置窗口的“日常小动作”开关通过当前角色的用户覆盖层控制 `idleActionsEnabled`。

以上字段都是 `formatVersion: 1` 的可选扩展，旧清单继续使用原有默认值，无需改版本号。完整字段见 [PET_FORMAT.md](PET_FORMAT.md)。

---

## 小游戏与桌宠的边界

窗口游戏从 `ArcadeTitle` 登记入口。每款游戏实现 `ArcadeGame` 的输入、时间推进、状态和绘制接口，模拟逻辑不访问钱包和窗口。`ArcadePet` 读取当前角色的原始帧，缺少动作时回退到 `idle`。`ArcadeSession` 在运行期间推进时钟，暂停时释放按键并销毁计时器，结束后才提交分数。`ArcadeController` 保存同一角色的暂停对局。游戏窗口只处理本窗口的键鼠事件。

窗口游戏和接零食通过 `GameResult` 统一结算。自然结束后才刷新分数并按每 10 分 1 金币入账，每局使用独立 UUID。接零食需要接管桌面宠物的位置，因此保留独立的双窗口控制器和 `PetBrain` 时钟。

### 接零食

菜单栏和宠物右键的 **游戏 → 接零食** 进入同一游戏流程：3 秒准备、40 秒正式游戏，鼠标左右移动控制宠物，无需按住。普通 / 金色零食的基础分是 10 / 30；连续接到 5 / 10 个时达到 2× / 3×，漏接仅断连、不扣分。结束显示本轮结果、当前角色 best 和“再来一局”，最高分按角色保存。

游戏期间由引擎接管移动、接取反馈与计分；菜单会停用与对局冲突的操作，屏幕变化等中断会取消本局。该流程是固定的引擎行为，角色只提供素材与台词。

角色包根级可选 `games.catchSnacks` 提供 `snackImage`、`bonusImage`、`catchAnimation`、`finishLines`。PNG 使用包内安全相对路径，不允许绝对路径、越界或符号链接逃逸，必须存在且可解码；道具不受角色 canvas 尺寸限制。显式 `catchAnimation` 必须存在于 `animations`，可引用自定义 clip，无需登记为日常动作。结束台词通过说话气泡显示，尊重合并后的说话开关。

未配置的旧 `formatVersion: 1` 包使用内置饼干 / 金星，以及 `happy`（不存在时 `idle`），无需迁移。内置橘猫提供 16×16 小鱼干 / 金色小鱼干，史莱姆提供能量球 / 金色能量球；两份美术生成器的 `--games-only` 使用标准库重建道具，不改角色帧，完整生成也保留 `games` 与旧帧文件。完整 schema 见 [PET_FORMAT.md](PET_FORMAT.md#91-接零食gamescatchsnacks可选)。

---

## 角色发现与切换

- 搜索顺序：`--pets-dir` → 用户目录 → App 内置 → 当前目录 `Resources/Pets`。
- 同 `id` 先找到的优先（用户可以覆盖内置角色）。
- 菜单栏“宠物”子菜单列出所有角色；选中后 `PetBrain.switchPack`：
  - 重新加载资产/动画/行为/特效/阴影
  - 保持脚底中心位置，按新画布与倍率重设窗口
  - 重置状态为 idle，清空粒子
- 当前角色 id 和每个角色的倍率写入 `UserDefaults`。

---

## 校验与工具

`--validate-pet` 是角色作者的主要反馈渠道：

- 清单结构、格式版本、必需 `idle`
- 帧存在性、PNG、尺寸 = canvas
- `games.catchSnacks` 的包内安全 PNG 路径与可解码性（道具不限 canvas 尺寸），以及显式 `catchAnimation` 的有效引用
- `idleActions` 引用不存在的 clip 或固定核心语义 → error；动作权重必须为正数
- 路径越界；未登记的额外动画名、缺失可选动画的 warning
- 退出码 0/1，可用于 CI

`--export-preview` 把所有动画排成一张对照图；`--list-pets` 列出发现结果和搜索路径。

---

## 手动验证命令

```bash
# 结构校验
./.build/release/DeskPet --validate-pet Resources/Pets/orange-cat
./.build/release/DeskPet --validate-pet Resources/Pets/slime

# 发现
./.build/release/DeskPet --list-pets

# 渲染预览
./.build/release/DeskPet --export-preview Resources/Pets/orange-cat /tmp/cat.png
./.build/release/DeskPet --export-preview Resources/Pets/slime /tmp/slime.png

# 真实窗口渲染（1 秒后退出）
./.build/release/DeskPet --pet slime --snapshot-window /tmp/slime-view.png

# 依次预览当前角色声明的日常动作
./.build/release/DeskPet --pet orange-cat --demo-actions

# 打包运行
./build.sh
open "build/MacPet.app" --args --pet orange-cat
```

---

## 已知限制 / 路线图

- 固定核心行为状态机 + 可配置一次性日常动作；无脚本/插件。
- 单个角色在场。
- 仅 PNG，逐帧文件；暂不支持精灵图集。
- 仅水平镜像，无按朝向切帧。
- 阴影形状/颜色固定，可配尺寸和透明度；粒子形状固定，颜色可配。
- 说话气泡固定样式/字体，一次只显示一句，无打字机动画、语音或按情绪分支。
- 设置页只暴露常用参数；没有导入/导出配置、没有全局预设。
- 无开机自启、无签名/公证流程。

下一步优先级建议：精灵图集支持 → 每朝向帧 → 自定义粒子素材 → 行为脚本/插件 → 多角色。
