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
  "squashStretch": true
}
```

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `defaultScale` | `4` | 新角色的默认放大倍率 |
| `presets` | 默认倍率 ±1 | 菜单“大小”里提供的倍率 |
| `mirrorForFacing` | `true` | 向左走时水平镜像 |
| `squashStretch` | `true` | 起跳/落地的垂直压缩拉伸 |

窗口尺寸 = `canvas.width × scale` 点 × `canvas.height × scale` 点。

---

## 4. 动画

`animations` 是一个字典，键是**语义状态名**，值是该状态的帧序列：

```json
"animations": {
  "idle":  { "frames": ["frames/idle1.png", "frames/idle2.png"], "fps": 1.2, "loop": true },
  "walk":  { "frames": ["frames/walk0.png", "frames/walk1.png"], "fps": 8,   "loop": true },
  "blink": { "frames": ["frames/blink.png"],                    "fps": 8,   "loop": false }
}
```

| 语义键 | 必需 | 用途 |
| --- | --- | --- |
| `idle` | **是** | 发呆、以及所有缺失动画的兜底 |
| `walk` | 否 | 走动；缺失时走动会用 idle 帧 |
| `blink` | 否 | 眨眼覆盖层；缺失则不眨眼 |
| `sleep` | 否 | 睡觉；缺失时睡觉仍会发生，但显示 idle |
| `happy` | 否 | 点击/逗它 |
| `drag` | 否 | 被鼠标拎起 |
| `fall` | 否 | 下落/跳跃空中 |

动画字段：

| 字段 | 说明 |
| --- | --- |
| `frames` | 帧文件路径，相对于角色包根目录 |
| `fps` | 每秒帧数，可以是小数（0.6 = 每 1.67 秒一帧） |
| `loop` | 是否循环，默认 `true`。非循环动画会停在最后一帧 |

说明：

- `idle`/`walk` 循环使用全局时钟，因此被眨眼打断后不会重置走路节奏；其它状态进入时从第 1 帧开始播放。
- 引擎运行时会自动组合：`blink` 覆盖 `idle/walk`；其它状态按当前行为取对应动画。
- 未识别的动画键会被忽略并给出 warning，方便拼写检查。
- 行为参数（走多久、睡多久等）在 `behavior` 里配置，不在动画里。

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
  "blinkDuration": 0.14
}
```

| 字段 | 默认 | 说明 |
| --- | --- | --- |
| `walkSpeed` | 55 | 走路速度，点/秒 |
| `walkDuration` | 1.4–3.4 | 每次连续走动的秒数范围 |
| `idleDelay` | 2.0–4.5 | 两次行为决策之间的秒数范围 |
| `sleepAfter` | 90 | 无互动多少秒后自动睡；`autoSleep: false` 可关闭 |
| `happyDuration` | 0.95 | 点击开心持续秒数 |
| `jumpVelocity` | 560 | 双击起跳的初速度 |
| `gravity` | 2200 | 下落重力 |
| `blinkEvery` | 2.5–6.5 | 眨眼间隔范围 |
| `blinkDuration` | 0.14 | 眨眼持续秒数 |

引擎的**行为逻辑本身是固定的**（发呆/走/睡/拖拽/抛掷/开心），角色包调的是参数；自定义新行为需要扩展引擎，参见 [ENGINE.md](ENGINE.md)。

用户在 App 的“设置…”里可以覆盖其中一部分（倍率、走路速度、自动睡觉、跳跃力度、说话节奏、粒子开关、阴影），覆盖保存在本地，不会修改 `pet.json`。角色包仍应提供一套合理的默认值。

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
| `width` | 20 | 阴影宽度（艺术像素，会乘缩放） |
| `height` | 4 | 阴影高度（艺术像素） |
| `opacity` | 0.62 | 接触地面时的最大不透明度 |

阴影在独立的点击穿透窗口里，始终贴在地面线上；宠物跳起时会自动缩小、变淡。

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

## 10. 完整示例

见 [`Resources/Pets/orange-cat/pet.json`](../Resources/Pets/orange-cat/pet.json)（32×36，7 种动画）和 [`Resources/Pets/slime/pet.json`](../Resources/Pets/slime/pet.json)（24×28，没有 blink，验证兜底）。

---

## 11. 校验、预览与安装

```bash
# 校验（错误 + 警告）
./.build/release/DeskPet --validate-pet Resources/Pets/slime

# 把所有动画渲染成一张预览图
./.build/release/DeskPet --export-preview Resources/Pets/slime /tmp/slime.png

# 列出引擎能发现的角色
./.build/release/DeskPet --list-pets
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
- 必需字段缺失、帧缺失、尺寸不一致 → 角色加载失败，引擎会跳过并在日志/`--list-pets` 中提示。
- 可选动画/特效缺失 → 回退或关闭，不会让角色不可用。
- 引擎升级会保持 `formatVersion` 向后兼容；破坏性变更会提升版本号。
