## MacPet v0.8.1 · 修复无法检查更新

**使用 v0.8.0 或更早版本的用户，请手动下载安装本次更新。** v0.8.0 的更新器无法启动，因此无法在应用内获取这个修复。

### 本次修复

- 修复 v0.8.0 打开「检查更新…」时出现「无法启动更新程序」的问题。现在 Sparkle 同时验证更新清单签名和解压前的安装包签名。
- 打包时实际启动更新器。若初始化失败，构建会停止，避免发布配置有误的版本。

### 安装

支持 macOS 13 及以上版本，适用于 Apple Silicon 和 Intel Mac。

1. 退出旧版 MacPet，下载 `MacPet-0.8.1-macos-universal.zip` 或 `.dmg`。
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
