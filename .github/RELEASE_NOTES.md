## MacPet 桌宠引擎

- **Universal macOS app**（Apple Silicon + Intel），要求 **macOS 13+**
- 内置两个示例角色：像素橘猫、史莱姆
- 角色包、说话气泡、地面阴影、粒子特效、日常小动作和独立设置窗口
- 新增小游戏：**接零食**

### 本次更新

- **角色造型与动画重做**：橘猫 65 张帧图、史莱姆 45 张帧图；完整侧身走路、团卧睡觉、开心与悬空姿态，修正闭眼残留像素
- **日常小动作**：橘猫舔爪洗脸、伸懒腰、歪头观察、打哈欠；史莱姆摇摆、鼓起回弹。角色包用 `idleActions` 声明，旧包保持兼容
- **接零食小游戏**：菜单栏或右键 **游戏 → 接零食**；3 秒准备、40 秒计时，移动鼠标控制宠物。普通零食 10 分、金色 30 分，连击提升倍率，最高纪录按角色保存
- **可定制游戏道具**：角色包可用 `games.catchSnacks` 提供零食图片、接取动画和结束台词；未配置的旧角色包使用内置道具
- **阴影参数修复**：角色包与设置中的阴影宽度、高度、不透明度现在会实际生效
- 新增 62 项自动化测试，CI 会运行测试并校验角色包

### 安装

1. 下载 `MacPet-<version>-macos-universal.zip`（或 `.dmg`）
2. 解压后把 `MacPet.app` 拖进 `Applications`
3. 首次打开：右键 App → **打开**；或执行：

```bash
xattr -dr com.apple.quarantine /Applications/MacPet.app
```

当前构建为 **ad-hoc 签名、未公证**，所以 Gatekeeper 会提示一次。

### 自定义角色

把包含 `pet.json` 的角色文件夹放进：

```
~/Library/Application Support/MacPet/Pets/
```

然后菜单栏 🐱 → 宠物 → 重新加载角色列表。角色格式和教程见
[README](https://github.com/YakutsukuriYuu/MacPet) 与
[PET_FORMAT.md](https://github.com/YakutsukuriYuu/MacPet/blob/main/docs/PET_FORMAT.md)。
