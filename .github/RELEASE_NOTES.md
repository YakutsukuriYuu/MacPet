## MacPet 桌宠引擎

- **Universal macOS app**（Apple Silicon + Intel），要求 **macOS 13+**
- 内置两个示例角色：像素橘猫、史莱姆
- 支持角色包、说话气泡、地面阴影、粒子特效和独立设置窗口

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
