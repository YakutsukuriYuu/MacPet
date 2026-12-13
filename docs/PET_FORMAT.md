# 角色包格式（formatVersion 1）

一个桌宠角色就是一个文件夹，里面至少包含：

```
my-pet/
├── pet.json          # 角色清单
└── frames/
    ├── idle1.png
    ├── idle2.png
    └── ...
```

引擎只读取这个文件夹，不需要改任何 Swift 代码。所有帧必须是透明 PNG，尺寸与 `canvas` 完全一致。

---

## 1. 目录与安装位置

引擎按以下顺序搜索角色包，遇到相同 `id` 时**先找到的优先**：

1. 命令行 `--pets-dir <目录>` 指定的目录
2. `~/Library/Application Support/MacPet/Pets/`
3. App 内置的 `Contents/Resources/Pets/`
4. 当前工作目录下的 `Resources/Pets/`（开发用）

菜单栏 → 宠物 → **打开宠物文件夹** 会直接打开第 2 个目录。把角色文件夹放进去，再点 **重新加载角色列表** 即可。

---

## 2. 画布与帧

```json
"canvas": { "width": 32, "height": 36 }
```

| 字段 | 说明 |
| --- | --- |
| `width` | 单帧像素宽 |
| `height` | 单帧像素高 |

规则：

- **所有帧的像素尺寸必须等于 canvas**，否则校验失败。
- **脚底贴在画布最底边**。引擎把窗口底边当作地面接触线，地面阴影也画在这里。
- 画布**顶部留出透明空白**给“起跳拉伸 / 落地压扁”。建议留 15–30% 高度；`canvas.height` 是拉伸后的总高度。
- 使用透明 PNG（RGBA）。JPG 会丢透明通道，校验时会给 warning。
- 引擎按整数倍放大（默认 3/4/5 倍），所以像素画建议保持低分辨率，不要预放大。

---

## 3. 渲染与缩放

```json
"rendering": {
  "defaultScale": 4,
  "presets": [3, 4, 5],
  "mirrorForFacing": true,
  "squashStretch": true,
  "proceduralMotion": true
}
```

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `defaultScale` | `4` | 新角色的默认放大倍率 |
| `presets` | 默认倍率 ±1 | 菜单“大小”里提供的倍率 |
| `mirrorForFacing` | `true` | 向左走时水平镜像；设为 false 后各朝向仍使用同一套帧，不支持按朝向切帧 |
| `squashStretch` | `true` | 起跳/落地的垂直压缩拉伸 |
| `proceduralMotion` | `true` | 可选 Bool，是否叠加整窗上下起伏与走路横摆；完整逐帧动作建议设为 false |

窗口尺寸 = `canvas.width × scale` 点 × `canvas.height × scale` 点。

内置新版橘猫和史莱姆均设 `proceduralMotion: false`，让逐帧绘制的身体动作保持自身节奏。此开关不影响物理移动，也不替代 `squashStretch`；省略时保留旧角色的程序化起伏。

---

## 4. 动画

`animations` 是一个字典，键可以是**固定语义状态名**，也可以是通过根级 `idleActions` 或 `games.catchSnacks.catchAnimation` 引用的自定义 clip 名；值都使用相同的帧序列结构：

```json
"animations": {
  "idle":  { "frames": ["frames/idle1.png", "frames/idle2.png"], "fps": 1.2, "loop": true },
  "walk":  { "frames": ["frames/walk0.png", "frames/walk1.png"], "fps": 8,   "loop": true },
  "blink": { "frames": ["frames/blink.png"],                    "fps": 8,   "loop": false }
}
```

| 语义键 | 必需 | 用途 |
| --- | --- | --- |
| `idle` | **是** | 发呆、以及缺失核心语义动画的兜底（blink 除外） |
| `walk` | 否 | 走动；缺失时走动会用 idle 帧 |
| `blink` | 否 | 仅在普通 idle 时覆盖；走路时跳过，缺失则不做眨眼覆盖 |
| `sleep` | 否 | 睡觉；缺失时睡觉仍会发生，但显示 idle |
| `happy` | 否 | 点击/逗它 |
| `drag` | 否 | 被鼠标拎起 |
| `fall` | 否 | 下落/跳跃空中 |

动画字段：

| 字段 | 说明 |
| --- | --- |
| `frames` | 帧文件路径，相对于角色包根目录 |
| `fps` | 每秒帧数，可以是小数（0.6 = 每 1.67 秒一帧） |
| `stridePixels` | 可选正数，表示自主行走时完整循环一次 `walk` 移动的原画像素数。设置后按移动距离换帧，未设置或游戏接管时沿用 `fps`。 |
| `loop` | 是否循环，默认 `true`。核心语义的非循环动画停在最后一帧；通过 idleActions 播放的 clip 强制只播放一次 |

说明：

- `idle`/`walk` 循环使用全局时钟；其它核心语义动画从进入状态时开始播放。
- `blink` 只短暂覆盖普通 `idle`；走路时跳过眨眼覆盖，保留完整步态。
- 自定义日常动作 clip 从第 1 帧开始播放，播完后返回普通 idle。
- 七个固定语义之外的键，需要在 `idleActions` 中引用才会被日常动作调度；`games.catchSnacks.catchAnimation` 可独立引用自定义 clip 用于游戏。其他未登记的额外动画键会给出 warning。
- 行为参数（走多久、睡多久等）在 `behavior` 里配置，不在动画里。

### 4.1 一次性日常动作（idleActions，可选）

根级 `idleActions` 数组把自定义 clip 登记为候选动作。下面是需要合入同一个 `pet.json` 的字段示例；`animations` 中还必须保留 `idle`，并可继续提供其他核心动画：

```json
"animations": {
  "idle": { "frames": ["frames/idle1.png", "frames/idle2.png"], "fps": 1.2, "loop": true },
  "groom": { "frames": ["frames/groom0.png", "frames/groom1.png", "frames/groom2.png"], "fps": 6, "loop": false }
},
"idleActions": [
  { "animation": "groom", "weight": 2, "cooldown": 28 }
]
```

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `animation` | 必填 | `animations` 中已有的自定义 clip 名 |
| `weight` | `1` | 正数，候选动作间的相对抽选权重 |
| `beforeSleep` | `false` | 开启自动睡眠时，标记的动作退出随机抽选，按声明顺序取第一个作为睡前动作。关闭自动睡眠时仍可随机播放。 |
| `cooldown` | `30` | 该动作播放结束后的最短等待秒数，Double，可写小数 |

- `idleActions` 省略或为空时，没有日常动作；旧 `formatVersion: 1` 角色包可直接继续使用。
- **不得引用固定语义** `idle` / `walk` / `blink` / `sleep` / `happy` / `drag` / `fall`；引用这些名称或不存在的 clip 都会校验报错。
- clip 仍只使用 `frames` / `fps` / `loop`；日常动作调度**强制一次播放**，即使 clip 写了 `loop: true` 也不会一直循环。
- 只有地面 `idle` 的安静期、鼠标未按住时才可能触发；冷却结束的候选动作按权重抽选，有其他候选时避免连续同名动作；整体间隔由 `behavior.idleActionEvery` 控制。
- 点击、拖拽、跳跃、睡觉、隐藏、切换角色都优先中断日常动作。
- 日常动作不更新 `lastInteraction`，不会重置无互动计时。引擎按睡前动作的时长提前安排播放，跳过普通抽选间隔，仍遵守冷却和日常动作开关。临睡前不会开始来不及播完的普通动作。若已经在播放，则播完后自动入睡。

内置橘猫使用 `groom`（梳毛）、`stretch`（伸展）、`look`（张望）、`yawn`（哈欠）；史莱姆使用 `sway`（摇摆）、`puff`（鼓起）。这些名称是角色自定义 clip，不是新的固定语义或脚本入口。

---

## 5. 行为参数

```json
"behavior": {
  "walkSpeed": 55,
  "walkDuration": { "min": 1.4, "max": 3.4 },
  "idleDelay": { "min": 2.0, "max": 4.5 },
  "sleepAfter": 90,
  "autoSleep": true,
  "happyDuration": 0.95,
  "jumpVelocity": 560,
  "gravity": 2200,
  "blinkEvery": { "min": 2.5, "max": 6.5 },
  "blinkDuration": 0.14,
  "idleActionsEnabled": true,
  "idleActionEvery": { "min": 8, "max": 16 }
}
```

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `walkSpeed` | 55 | 走路速度，点/秒 |
| `walkDuration` | 1.4–3.4 | 每次连续走动的秒数范围 |
| `idleDelay` | 2.0–4.5 | 两次行为决策之间的秒数范围 |
| `sleepAfter` | 90 | 无互动多少秒后自动睡；日常动作不会重置此计时 |
| `autoSleep` | `true` | 是否自动睡觉；到期时优先于日常动作 |
| `happyDuration` | 0.95 | 点击开心持续秒数 |
| `jumpVelocity` | 560 | 双击起跳的初速度 |
| `gravity` | 2200 | 下落重力 |
| `blinkEvery` | 2.5–6.5 | 眨眼间隔范围 |
| `blinkDuration` | 0.14 | 眨眼持续秒数 |
| `idleActionsEnabled` | `true` | 可选 Bool，是否调度根级 idleActions；设置窗口“日常小动作”可覆盖 |
| `idleActionEvery` | `{ "min": 8, "max": 16 }` | 可选 RangeSpec，日常动作的尝试间隔，单位秒 |

`RangeSpec` 使用 `{ "min": 数值, "max": 数值 }`，允许小数秒；`cooldown` 管单个动作的冷却，`idleActionEvery` 管整体调度间隔。

引擎的**核心行为逻辑是固定的**（发呆/走/睡/拖拽/抛掷/开心），角色包可以调参数并登记一次性日常动作。日常动作只播放帧，不执行脚本；新增行为逻辑需要扩展引擎，参见 [ENGINE.md](ENGINE.md)。

用户在 App 的“设置…”里可以覆盖其中一部分（倍率、走路速度、自动睡觉、跳跃力度、日常小动作开关、说话节奏、粒子开关、阴影），覆盖保存在本地，不会修改 `pet.json`。动作列表、权重、冷却与调度间隔仍由角色包定义；角色包应提供一套合理的默认值。

---

## 6. 粒子特效

```json
"effects": {
  "hearts":   { "enabled": true, "tint": "#E5526E" },
  "zzz":      { "enabled": true, "tint": "#FFEBCD" },
  "dust":     { "enabled": true, "tint": "#AC9680" },
  "sweat":    { "enabled": true },
  "exclaim":  { "enabled": true },
  "sparkles": { "enabled": true, "tint": "#FFE28C" }
}
```

| 键 | 触发时机 |
| --- | --- |
| `hearts` | 点击 / 逗它 |
| `zzz` | 睡觉 |
| `dust` | 落地、起跳、弹跳 |
| `sweat` | 被拖拽 |
| `exclaim` | 被快速抛出 |
| `sparkles` | 起跳瞬间 |

`enabled` 默认 `true`；`tint` 是 `#RRGGBB`，省略时使用默认颜色。粒子的形状由引擎提供，颜色和开关由角色包控制。

### 特效锚点（可选）

粒子默认按画布百分比生成。如果角色没有填满画布，可以覆盖锚点：

```json
"anchors": {
  "head":  [0.5, 0.75],
  "zzz":   [0.68, 0.67],
  "sweat": [0.78, 0.53]
}
```

- `x` 从画布左边起算，`y` 从画布底边起算，范围 0–1。
- `head` 用于爱心，`zzz` 用于睡觉 Zzz，`sweat` 用于拖拽汗滴。
- `speech` 是说话气泡尾巴尖端的锚点，见第 7 节。
- 省略时使用上面的默认值。

---

## 7. 说话（speech）

角色可以偶尔自言自语，也能在被点击或被拎起时说话。气泡是独立的点击穿透窗口，会跟着宠物移动。

```json
"speech": {
  "enabled": true,
  "every": { "min": 45, "max": 110 },
  "duration": 4.2,
  "maxWidth": 220,
  "bubble": {
    "background": "#FFF6E0",
    "text": "#3A2A24",
    "border": "#3A2A24"
  },
  "lines": {
    "idle":  ["喵～", "今天也要加油呀"],
    "walk":  ["散步中…"],
    "click": ["喵！", "别戳啦～"],
    "drag":  ["放我下来！"]
  }
}
```

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | 有台词时为 true | 是否启用说话 |
| `every` | 60–150 | 两次环境台词之间的秒数范围 |
| `duration` | 4.0 | 气泡停留秒数 |
| `maxWidth` | 220 | 气泡最大宽度（点），超出自动换行 |
| `lines.idle` | 空 | 发呆时的环境台词 |
| `lines.walk` | 空 | 走路时的环境台词；缺失时回退到 idle |
| `lines.click` | 空 | 点击 / “逗它一下”时 |
| `lines.drag` | 空 | 被拎起来时 |
| `bubble.background` | `#FFF6E0` | 气泡填充色 |
| `bubble.text` | `#3A2A24` | 文字颜色 |
| `bubble.border` | `#3A2A24` | 描边颜色 |

行为：

- 环境台词只在 idle / walk 时触发；启动后第一次最迟约 12 秒出现。
- 睡觉、下落、隐藏宠物时气泡自动消失；点击/拖拽会立即替换当前气泡。
- 台词多于一句时，相邻两次不会说同一句。
- 点击/拖拽台词只在对应分类存在时才会说，不会用 idle 台词凑数。
- 字体固定 13pt 系统字体（支持中文和 emoji），不随缩放变化；贴图是像素风、文字是 UI 字体。
- 气泡尾巴指向 `anchors.speech`，归一化坐标 `[x, y]`，默认 `[0.5, 0.96]`：

```json
"anchors": { "speech": [0.5, 0.78] }
```

  角色没有填满画布时，把 y 调到可见头顶附近。例如史莱姆用 `[0.5, 0.78]`，橘猫用默认值。

---

## 8. 地面阴影

```json
"shadow": { "enabled": true, "width": 20, "height": 4, "opacity": 0.62 }
```

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | true | 是否显示 |
| `width` | 20 | 接地宽度，角色原始艺术像素，绘制时乘用户倍率 scale |
| `height` | 4 | 接地高度，角色原始艺术像素，绘制时同样乘 scale |
| `opacity` | 0.62 | 接地时的整体绘制 alpha（0–1），作用于软渐变贴图 |

接地时阴影尺寸为 `width × scale`、`height × scale`，整体绘制 alpha 等于配置的 `opacity`；离地后保持原来的比例收缩、淡化。阴影在独立的点击穿透窗口里，贴在地面线上并位于宠物下层；窗口随阴影实际尺寸调整，较大的自定义宽高也能完整绘制。高度公式与边距见 [ENGINE.md 的地面阴影说明](ENGINE.md#地面阴影)。

---

## 9. 元信息

```json
"formatVersion": 1,
"id": "orange-cat",
"name": "像素橘猫",
"author": "DeskPet",
"description": "一句话介绍"
```

- `id` 必须唯一，用于记忆当前角色和倍率。
- 文件夹名建议与 `id` 一致（不一致只会 warning）。
- `formatVersion` 目前必须是 `1`；引擎会拒绝更高版本。

---

### 9.1 接零食（games.catchSnacks，可选）

在 `pet.json` 根级添加 `games`，为引擎内置的“接零食”提供角色素材；第一版只有这一款游戏，规则由引擎固定，角色包不执行脚本：

```json
"games": {
  "catchSnacks": {
    "snackImage": "games/snack.png",
    "bonusImage": "games/bonus.png",
    "catchAnimation": "happy",
    "finishLines": ["吃饱啦，喵～", "小鱼干大丰收！"]
  }
}
```

| 字段 | 省略时 | 说明 |
| --- | --- | --- |
| `snackImage` | 内置饼干 | 普通零食的 PNG，路径相对于角色包根目录 |
| `bonusImage` | 内置金星 | 金色零食的 PNG，路径相对于角色包根目录 |
| `catchAnimation` | `happy`，缺失时 `idle` | 接到零食时播放的 `animations` 键；可引用核心语义或自定义 clip，显式填写的名称必须存在 |
| `finishLines` | 无角色自定义结束台词 | 字符串数组，结束时可显示一句；遵守角色与用户覆盖合并后的说话开关 |

- 图片必须是真实可解码的 PNG，建议 12×12 或 16×16、RGBA 透明背景与清晰描边；**道具图片不要求与角色 `canvas` 同尺寸**，角色动画帧仍必须匹配 canvas。
- 使用角色包内的安全相对路径；禁止绝对路径、`..` 越界，以及通过符号链接指向包外的文件。显式引用的文件必须存在并通过 PNG 校验。
- `catchAnimation` 可直接引用 `animations` 中已有的自定义 clip，无需为了游戏把它登记为 `idleActions`；仅通过游戏使用不会使它成为随机日常动作。不存在的显式动画引用会校验报错。
- 整个 `games`、`catchSnacks` 或其中字段都可省略；旧 `formatVersion: 1` 包无需迁移，仍可使用内置道具和 `happy` / `idle` 回退，不提升格式版本。

从菜单栏或右键 **游戏 → 接零食** 开始，左右移动鼠标，无需按住。3 秒准备后持续 40 秒，普通 / 金色基础分为 10 / 30，连续接到 5 / 10 个达到 2× / 3×；漏接只断连，不扣分。结束结果提供每角色 best 和“再来一局”；对局中会暂时停用角色切换、商店和设置等冲突操作。

---

## 10. 完整示例

见 [`Resources/Pets/orange-cat/pet.json`](../Resources/Pets/orange-cat/pet.json) 和 [`Resources/Pets/slime/pet.json`](../Resources/Pets/slime/pet.json)。新版橘猫以完整帧表现全身步态和团卧睡姿，并提供 `groom` / `stretch` / `look` / `yawn`；史莱姆提供 `sway` / `puff`。两包均关闭 `proceduralMotion`，避免整窗起伏与逐帧动作叠加。静态帧对照：[橘猫](images/cat.png)、[史莱姆](images/slime.png)。

---

## 11. 校验、预览与安装

```bash
# 校验（错误 + 警告）
./.build/release/DeskPet --validate-pet Resources/Pets/slime

# 把所有动画渲染成一张预览图
./.build/release/DeskPet --export-preview Resources/Pets/slime /tmp/slime.png

# 列出引擎能发现的角色
./.build/release/DeskPet --list-pets

# 依次预览角色声明的日常动作
./.build/release/DeskPet --pet slime --demo-actions
```

安装：

1. 菜单栏 → 宠物 → 打开宠物文件夹
2. 把角色文件夹（含 `pet.json`）放进去
3. 菜单栏 → 宠物 → 重新加载角色列表
4. 在“宠物”子菜单里选中它

启动时直接指定：

```bash
open "build/MacPet.app" --args --pet slime
open "build/MacPet.app" --args --pets-dir /path/to/pets
```

---

## 12. 兼容性约定

- 引擎忽略未知字段，方便未来扩展。
- `idleActions`、`behavior.idleActionsEnabled`、`behavior.idleActionEvery`、`rendering.proceduralMotion`、`games.catchSnacks` 都是可选扩展，继续使用 `formatVersion: 1`；旧包不填也能加载，游戏使用内置饼干、金星和 `happy` / `idle`。
- 必需字段缺失、帧缺失、尺寸不一致 → 角色加载失败，引擎会跳过并在日志/`--list-pets` 中提示。
- 可选核心动画/特效缺失 → 回退或关闭；缺失 `blink` 时跳过覆盖。
- 一旦登记 `idleActions`，其 clip 引用就必须有效：不存在的 clip、引用七个固定语义键都会报错；`weight` 必须是正数。
- 引擎升级会保持 `formatVersion` 向后兼容；破坏性变更会提升版本号。
