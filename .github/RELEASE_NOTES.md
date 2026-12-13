## MacPet v0.8.2 · 橘猫图标与步态修复

**v0.8.1 用户**可从菜单栏选择「检查更新…」。使用 v0.8.0 或更早版本时，请手动下载安装。

### 本次更新

- 为 MacPet 加入橘猫应用图标，适配标准和 Retina 屏幕。
- 修正橘猫后脚着地时的移动方向，重绘八帧行走动画。
- 橘猫自主散步时按实际移动距离换帧，减少调整走路速度或缩放后出现的滑步。已有角色包仍可沿用原来的帧率。

### 安装

支持 macOS 13 及以上版本，适用于 Apple Silicon 和 Intel Mac。

1. 退出旧版 MacPet，下载 `MacPet-0.8.2-macos-universal.zip` 或 `.dmg`。
2. 解压 ZIP 或打开 DMG，将 `MacPet.app` 拖入「应用程序」并替换旧版，然后从「应用程序」启动。
3. 本版本使用 ad-hoc 签名，未经 Apple 公证。若系统阻止首次启动，请在确认下载来源后前往「系统设置 → 隐私与安全性」选择「仍要打开」。

`SHA256SUMS.txt` 可用于校验下载文件。`appcast.xml` 供应用自动更新使用，无需手动下载。

### 自定义角色

把包含 `pet.json` 的角色文件夹放进：

```
~/Library/Application Support/MacPet/Pets/
```

然后菜单栏 🐱 → 宠物 → 重新加载角色列表。角色格式和教程见
[README](https://github.com/YakutsukuriYuu/MacPet) 与
[PET_FORMAT.md](https://github.com/YakutsukuriYuu/MacPet/blob/main/docs/PET_FORMAT.md)。
