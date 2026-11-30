# 引擎架构

目标：把“桌宠运行时”和“具体角色”彻底分开。引擎负责窗口、渲染、动画播放、物理、交互、阴影和粒子；角色只提供 PNG + `pet.json`。

当前版本是 **内容驱动（content-driven）** 引擎，不是通用脚本引擎：角色可以定义外观、动画、时序参数、特效开关/颜色、阴影和缩放；**行为状态机本身是固定的**（发呆/走/睡/拖拽/抛掷/开心）。自定义全新行为需要扩展引擎。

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
| `PetAnimator.swift` | 语义状态 → 动画帧；循环/非循环采样；缺失动画回退 |
| `PetBrain.swift` | 状态机、物理、漫游、拖拽、压缩回弹、粒子触发、角色切换 |
| `GroundShadow.swift` | 地面软阴影的独立窗口与每帧更新 |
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
- 语义动画：idle / blink / walk / sleep / happy / drag / fall
- 帧率、循环、动画缺失回退
- 行为参数：速度、走路时长、发呆间隔、睡眠时间、跳跃初速度、重力、眨眼节奏
- 粒子开关、颜色与生成锚点
- 环境/点击/拖拽台词、说话频率、气泡颜色与气泡锚点
- 阴影开关、尺寸、透明度
- 默认缩放与可选倍率、是否镜像、是否启用压缩拉伸
- 元信息、`formatVersion`

### 必须改引擎才能做的

- 新的状态（例如“爬窗口边缘”“跟随鼠标”“喂食养成”）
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

## 帧渲染约定

- PNG 解码后按 `scale`（设备像素/艺术像素）用最近邻放大，保证锐利。
- `scale = 用户倍率 × 屏幕 backingScale`。
- 脚底 = 画布底边；窗口底边 = 地面接触线。
- 压缩拉伸绕底边做垂直缩放；顶部透明留白决定可拉伸空间。
- 朝左时水平镜像（`mirrorForFacing`）。
- 渲染结果按 `(帧路径, scale, 朝向, 压缩百分比)` 缓存，重复帧不重复解码/缩放。

---

## 用户设置覆盖层

设置窗口是**引擎级 UI**，不是角色包的一部分。每个角色有一份 `PetOverrides`，存在
`UserDefaults` 的 `petOverrides.<id>` 里，合并顺序是：

```
角色包默认值 → 用户 Overrides → 运行时（倍率/显示状态）
```

当前暴露的字段：

- 倍率（每角色）
- `walkSpeed`、`autoSleep` + `sleepAfter`、`jumpVelocity`
- 说话 `enabled`、`every`（最短/最长）、`duration`
- 六个粒子开关
- 阴影 `enabled`、`opacity`

设置页通过 `SettingsModel` 维护草稿，控件改动后 0.18 秒防抖调用
`PetBrain.setOverrides`；后者持久化并重新解析行为/说话/特效/阴影。`恢复角色默认`
清空 Overrides 并把倍率恢复到角色包的 `defaultScale`。

没有暴露的字段（`walkDuration`、`idleDelay`、`gravity`、`blink`、气泡颜色/台词等）
仍由角色包控制；需要扩大设置面时，扩展 `PetOverrides` 和 `SettingsView` 即可。

## 动画调度

- `PetAnimator` 维护“当前语义状态”和进入时间。
- `idle`/`walk` 循环用全局时钟采样（`index = Int(now × fps) % 帧数`），因此眨眼覆盖不会打乱走路节奏；其它状态从进入时刻开始播放。
- 非循环动画用状态进入时间，停在最后一帧。
- 缺失某状态时回退到 `idle`；缺失 `blink` 时不做眨眼覆盖。
- 眨眼由 `PetBrain` 在 idle/walk 时短暂把语义切到 `blink`。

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
- 路径越界、未知动画名、缺失可选动画 warning
- 退出码 0/1，适合 CI

`--export-preview` 把所有动画排成一张对照图；`--list-pets` 列出发现结果和搜索路径。

---

## 测试清单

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

# 打包运行
./build.sh
open "build/MacPet.app" --args --pet orange-cat
```

---

## 已知限制 / 路线图

- 固定语义状态机；无脚本/插件。
- 单个角色在场。
- 仅 PNG，逐帧文件；暂不支持精灵图集。
- 仅水平镜像，无按朝向切帧。
- 阴影/粒子形状固定，颜色可配。
- 说话气泡固定样式/字体，一次只显示一句，无打字机动画、语音或按情绪分支。
- 设置页只暴露常用参数；没有导入/导出配置、没有全局预设。
- 无开机自启、无签名/公证流程。

下一步优先级建议：精灵图集支持 → 每朝向帧 → 自定义粒子素材 → 行为脚本/插件 → 多角色。
