## MacPet v0.8.0

**使用 v0.7.0 或更早版本的用户，请手动安装本次更新。** 从 v0.8.0 起，可通过菜单栏的「检查更新…」获取后续正式版。

### 本次更新

- **应用内更新** 默认每天检查一次 GitHub 最新正式版，后台下载并校验签名，通常在退出时安装。可在菜单栏关闭「自动检查并安装更新」。
- **角色焕新** 橘猫戴上青色项圈和金铃，薄荷色史莱姆长出了随动作摆动的嫩芽。两套角色共更新 110 张动画帧。
- **散步与睡眠** 宠物会根据活动空间选择方向，到边缘停下。开启日常小动作和自动睡眠后，橘猫睡前会打哈欠。
- **窗口恢复** 修复切换桌面或唤醒后宠物可能消失、无法点击的问题。主动隐藏的宠物会保持隐藏。

### 安装

支持 macOS 13 及以上版本，适用于 Apple Silicon 和 Intel Mac。

1. 退出旧版 MacPet，下载 `MacPet-0.8.0-macos-universal.zip` 或 `.dmg`。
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
