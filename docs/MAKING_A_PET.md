# 制作你自己的桌宠

你不需要写 Swift。一个角色就是一个文件夹：`pet.json` + 若干透明 PNG。

---

## 最快路径：复制一个示例

```bash
cd /Users/yakutsukuriyuu/Documents/Harness/桌宠
python3 tools/new_pet.py "/Users/you/Desktop/my-pet" "我的小宠物"
```

它会把史莱姆示例复制到目标目录，并把 `id` / `name` 改好。然后用 Aseprite、Photoshop、PIL 或任何工具替换 `frames/` 里的 PNG，再按下面步骤校验、预览、安装。

---

## 1. 决定画布

- 先定**单帧像素尺寸**，例如 32×32 的角色，再加顶部留白：`canvas: 32×36`。
- **脚底贴画布最底边**，这样引擎知道地面接触线在哪里。
- 顶部留白是给起跳拉伸/落地压扁用的；建议留 15–30%。没有留白也能跑，只是拉伸到顶会被裁掉。
- 所有帧必须同尺寸、透明背景（RGBA PNG）。

> 引擎按整数倍放大（3/4/5 倍），所以请保持低分辨率像素画，不要先放大导出。

---

## 2. 画帧

至少需要 `idle`。缺失其他核心动画时通常回退到 idle；**缺失 `blink` 会跳过眨眼覆盖**。

推荐的一套：

| 状态 | 建议帧数 | 内容 |
| --- | --- | --- |
| `idle` | 2–4 | 呼吸、尾巴/耳朵小动作 |
| `walk` | 4–8 | 全身步态：交替抬脚和支撑，身体、头部、尾巴协调运动；默认自动镜像朝左 |
| `blink` | 1 | 闭眼；只短暂覆盖普通 idle，走路时跳过 |
| `sleep` | 2–4 | 团卧姿态与轻微呼吸，重新组织身体轮廓、收拢四肢和尾巴 |
| `happy` | 1–2 | 被点击时的反应 |
| `drag` | 1–2 | 被拎起来（可以瞪眼/手忙脚乱） |
| `fall` | 1 | 空中/下落 |

帧文件命名随意，只要在 `pet.json` 里写对路径。固定核心语义键使用上表名称；额外的日常动作在 `animations` 里自定义名称，再用 `idleActions` 登记。

内置新版橘猫的全身步态、团卧睡姿，以及史莱姆的软体动作可作参考：[橘猫帧对照](images/cat.png)、[史莱姆帧对照](images/slime.png)。保持帧间的像素轮廓、色板和脚底接触线一致；走路时安排清晰的支撑脚切换，睡觉时画出完整团卧造型。

**朝向**：默认只画朝右的帧，引擎在朝左时水平镜像。`rendering.mirrorForFacing: false` 只会关闭镜像，各朝向仍播放同一套帧。当前格式不支持按朝向选择两套帧；左右不对称的角色需接受镜像或始终显示同一朝向的取舍。

**完整帧动作**：如果身体起伏、步态或软体变形已画进 PNG，把 `rendering.proceduralMotion` 设为 `false`，避免整窗上下起伏/横摆与帧动作叠加。新版两包都采用此设置。省略时默认 `true`，兼容旧包；物理移动及 `squashStretch` 单独控制。

---

## 3. 写 pet.json

从示例复制最省事：

```bash
cp Resources/Pets/slime/pet.json /path/to/my-pet/pet.json
```

最小可用清单：

```json
{
  "formatVersion": 1,
  "id": "my-pet",
  "name": "我的小宠物",
  "canvas": { "width": 32, "height": 36 },
  "rendering": { "defaultScale": 4, "presets": [3, 4, 5] },
  "animations": {
    "idle": {
      "frames": ["frames/idle1.png", "frames/idle2.png"],
      "fps": 1.2,
      "loop": true
    },
    "walk": {
      "frames": ["frames/walk0.png", "frames/walk1.png", "frames/walk2.png", "frames/walk3.png"],
      "fps": 8,
      "loop": true
    }
  }
}
```

其余字段（行为、粒子、阴影）都有默认值，可以按需补。完整字段说明见 [PET_FORMAT.md](PET_FORMAT.md)。

### 加入日常小动作（可选）

例如给猫加一段梳毛动画：在现有 `animations` 里追加 `groom`，根级加 `idleActions`。下面是合入清单的字段示例；保留原有核心动画和其他设置：

```json
"animations": {
  "idle": { "frames": ["frames/idle1.png", "frames/idle2.png"], "fps": 1.2, "loop": true },
  "groom": { "frames": ["frames/groom0.png", "frames/groom1.png", "frames/groom2.png"], "fps": 6, "loop": false }
},
"idleActions": [
  { "animation": "groom", "weight": 2, "cooldown": 28 }
],
"behavior": {
  "idleActionsEnabled": true,
  "idleActionEvery": { "min": 8, "max": 16 }
},
"rendering": { "proceduralMotion": false }
```

- 动作仍是 `frames` / `fps` / `loop` 的普通 clip；日常动作播放时强制只播一次，写 `loop: true` 也不会循环。
- `weight` 是正数，默认 `1`；`cooldown` 是该动作播放结束后的最短等待秒数（Double，可写小数），默认 `30`。有其他候选动作时，会避免连续选择同名动作。
- `behavior.idleActionsEnabled` 默认 `true`，`idleActionEvery` 是可选秒数范围，默认 `{ "min": 8, "max": 16 }`。设置窗口的“日常小动作”开关可以按角色覆盖启用状态。
- `animation` 必须引用已存在的自定义 clip。禁止引用 `idle` / `walk` / `blink` / `sleep` / `happy` / `drag` / `fall`；这些固定语义名和不存在的 clip 都会校验报错。
- 动作只在地面 idle 的安静期、鼠标未按住时出现；点击、拖拽、跳跃、睡觉、隐藏、切换角色都会优先中断。它不会更新 `lastInteraction` 或延迟自动睡觉，`autoSleep` 到期优先。
- 省略或留空 `idleActions` 就没有日常动作；这些扩展仍使用 `formatVersion: 1`，旧包无需迁移。

可参考猫的 `groom` / `stretch` / `look` / `yawn` 和史莱姆的 `sway` / `puff`。动作完成后会返回普通 idle，安排好起止姿势能让切换更自然；整个过程只配置帧，不需要脚本。

### 定制“接零食”素材（可选）

第一版只有“接零食”这一款游戏。为角色画两张 12×12 或 16×16 的透明 RGBA PNG，使用清晰的单像素描边；普通和金色道具分别保存为 `games/snack.png`、`games/bonus.png`，再往 `pet.json` 根级追加：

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

道具图可以与角色 canvas 不同尺寸，角色动画帧仍需匹配 canvas。图片路径必须相对于角色包根目录，文件须存在且为可解码 PNG；不要写绝对路径、用 `..` 越界，或用符号链接指向包外。`catchAnimation` 可填 `animations` 中已有的核心动画或自定义 clip，显式填写的名称必须存在；专用于接取的 clip 不必加入 `idleActions`。`finishLines` 是结束台词数组，尊重角色及用户设置合并后的说话开关。

菜单栏或右键 **游戏 → 接零食** 可检查实际效果：3 秒准备 + 40 秒，鼠标左右移动，无需按住；普通 / 金色基础 10 / 30 分，连击 5 / 10 个达到 2× / 3×，漏接只断连。结束显示本轮结果、每角色 best 和“再来一局”；切换角色、隐藏、缩放、睡眠或进入设置会结束游戏。

不需要定制时可省略整个 `games` 或其中字段，旧 `formatVersion: 1` 包仍用内置饼干 / 金星、`happy`（缺失时 `idle`），无需迁移。内置猫是小鱼干 / 金色小鱼干，史莱姆是能量球 / 金色能量球。以下命令只用标准库重建其 16×16 道具并补齐默认配置，保留已有 `games` 配置，不改帧和预览；完整生成也保留 `games`，不删除旧帧：

```bash
python3 -I tools/gen_cat.py --games-only
python3 -I tools/gen_slime.py --games-only
```

### 调整特效锚点（可选）

如果你的角色没有填满画布（比如很小的史莱姆），可以加 `anchors` 指定爱心/Zzz/汗滴的生成位置，避免粒子出现在身体中间：

```json
"anchors": { "head": [0.5, 0.75], "zzz": [0.7, 0.7], "sweat": [0.8, 0.55] }
```

### 让它说话（可选）

在 `pet.json` 里加 `speech`，角色就会偶尔自言自语，并在点击/被拎起时说对应的话：

```json
"speech": {
  "enabled": true,
  "every": { "min": 45, "max": 110 },
  "duration": 4.2,
  "lines": {
    "idle":  ["喵～", "今天也要加油呀"],
    "walk":  ["散步中…"],
    "click": ["喵！"],
    "drag":  ["放我下来！"]
  }
},
"anchors": { "speech": [0.5, 0.96] }
```

- `anchors.speech` 是气泡尾巴尖端的落点（x 从左边、y 从底边，0–1）。角色小、头顶低时就把 y 调低；史莱姆用的是 `[0.5, 0.78]`。
- 气泡颜色可以用 `speech.bubble` 覆盖；省略时是奶油底 + 墨色描边。
- 台词越短越好看；长句会自动换行，`maxWidth` 控制最大宽度。
- 用户也可以在 App 的设置窗口里调整说话开关/频率/停留时间；台词本身仍以角色包为准。
- 说话不会和睡觉/下落/拖拽冲突有专门处理：睡觉和下落会自动收起，拖拽会显示 `drag` 台词。

---

## 4. 校验和预览

```bash
# 在仓库根目录
./.build/release/DeskPet --validate-pet "/Users/you/Desktop/my-pet"

# 把所有动画渲染成一张 PNG，直接看效果
./.build/release/DeskPet --export-preview "/Users/you/Desktop/my-pet" /tmp/my-pet.png
```

校验会检查：

- `pet.json` 能否解析、`formatVersion` 是否支持
- 是否有 `idle`
- 每个动画是否有帧、`fps > 0`
- 帧文件是否存在、是否 PNG、尺寸是否等于 `canvas`
- 路径是否越出角色包目录
- `idleActions` 是否引用已存在的自定义 clip，是否误用七个固定语义名称，`weight` 是否为正数
- `games.catchSnacks` 的图片是否使用安全包内路径、存在且能解码为 PNG；道具不要求 canvas 尺寸，显式 `catchAnimation` 必须存在
- 缺失可选动画或额外动画未登记的 warning

`--export-preview` 的每一行是一个动画（顺序：idle, blink, walk, sleep, happy, drag, fall，然后是额外动画）。

安装后还可依次播放当前角色声明的日常动作，检查完整动作和回到 idle 的衔接：

```bash
open "build/MacPet.app" --args --pet my-pet --demo-actions
```

---

## 5. 安装并选中

1. 菜单栏 → **宠物** → **打开宠物文件夹**
2. 把你的角色文件夹整个放进去（里面要有 `pet.json`）
3. **宠物** → **重新加载角色列表**
4. 在 **宠物** 子菜单里点你的角色

也可以不改用户目录，直接启动：

```bash
open "build/MacPet.app" --args --pets-dir "/Users/you/Desktop/my-pets"
```

或指定角色：

```bash
open "build/MacPet.app" --args --pet my-pet
```

---

## 6. 常见坑

| 现象 | 原因 |
| --- | --- |
| 角色不出现 | `pet.json` 解析失败 / 没有 `idle` / 帧尺寸不一致；跑一下 `--validate-pet` |
| 角色悬空或陷进 Dock | 脚底没有贴画布最底边，或底部留了透明行 |
| 跳起来头顶被切 | 顶部没有给拉伸留白，增加 `canvas.height` 或在清单里设 `squashStretch: false` |
| 走路一顿一顿 | `walk` 的 fps 太低或步态缺少支撑脚切换；可从 8–12 fps 调起 |
| 身体动作有重复起伏/脚底打滑 | 帧内已画身体动作，又叠加了整窗运动；设 `rendering.proceduralMotion: false` |
| 向左走时看起来不对 | 默认需画朝右的帧；关闭镜像会让两个朝向都显示同一套帧，不会切换另一组 |
| 点击爱心颜色不对 | 在 `effects.hearts.tint` 里写 `#RRGGBB` |
| 角色太大/太小 | 调整 `rendering.defaultScale` / `presets`，或缩小画布 |
| 改了文件没反应 | 菜单 **宠物 → 重新加载角色列表** |
| 气泡挡住头 / 飘太高 | 调整 `anchors.speech` 到可见头顶上方 |
| 不说话 | `speech.enabled` 为 false、`lines` 为空，或角色正在睡/下落 |
| 日常动作校验报错 | clip 不存在、误用了固定语义名，或 `weight` 不是正数 |
| 等不到日常动作 | 检查 `idleActions`、“日常小动作”开关、间隔和冷却；需地面 idle 且鼠标未按住，自动睡觉到期优先 |

---

## 7. 分享

- 打包整个角色文件夹（`.zip` 即可），里面保留 `pet.json` 和 `frames/`。
- 写清楚作者、授权协议；引擎默认不改你的素材。
- 建议在描述里注明 `formatVersion: 1` 和目标引擎版本。
- 如果素材来自他人，遵守原素材授权。
