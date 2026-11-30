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

至少需要 `idle`。其余状态可以没有，引擎会回退到 idle。

推荐的一套：

| 状态 | 建议帧数 | 内容 |
| --- | --- | --- |
| `idle` | 2–4 | 呼吸、尾巴/耳朵小动作 |
| `walk` | 4–8 | 抬脚/身体起伏；引擎会自动镜像朝左 |
| `blink` | 1 | 闭眼；引擎会随机短暂覆盖 idle/walk |
| `sleep` | 1–2 | 闭眼/蜷缩 |
| `happy` | 1–2 | 被点击时的反应 |
| `drag` | 1–2 | 被拎起来（可以瞪眼/手忙脚乱） |
| `fall` | 1 | 空中/下落 |

命名随意，只要在 `pet.json` 里写对路径。

**朝向**：默认只画朝右的帧，引擎在朝左时水平镜像。如果你的角色左右不对称（比如单边翅膀），把 `rendering.mirrorForFacing` 设为 `false`，并自己画两套帧（当前格式不支持按朝向切帧，建议保持镜像）。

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
- 缺失可选动画的 warning

`--export-preview` 的每一行是一个动画（顺序：idle, blink, walk, sleep, happy, drag, fall，然后是额外动画）。

---

## 5. 安装并选中

1. 菜单栏 🐱 → **宠物** → **打开宠物文件夹**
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
| 走路一顿一顿 | `walk` 的 fps 太低；8–12 比较顺 |
| 向左走时看起来不对 | 你的帧不是朝右画的；改为朝右，或关闭镜像自己处理 |
| 点击爱心颜色不对 | 在 `effects.hearts.tint` 里写 `#RRGGBB` |
| 角色太大/太小 | 调整 `rendering.defaultScale` / `presets`，或缩小画布 |
| 改了文件没反应 | 菜单 **宠物 → 重新加载角色列表** |
| 气泡挡住头 / 飘太高 | 调整 `anchors.speech` 到可见头顶上方 |
| 不说话 | `speech.enabled` 为 false、`lines` 为空，或角色正在睡/下落 |

---

## 7. 分享

- 打包整个角色文件夹（`.zip` 即可），里面保留 `pet.json` 和 `frames/`。
- 写清楚作者、授权协议；引擎默认不改你的素材。
- 建议在描述里注明 `formatVersion: 1` 和目标引擎版本。
- 如果素材来自他人，遵守原素材授权。
