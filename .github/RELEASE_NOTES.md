## MacPet v0.9.0 · 桌宠游戏室

从菜单栏或右键宠物的「游戏」子菜单选一款，和当前宠物一起玩。**v0.8.1 和 v0.8.2 用户可直接点「检查更新…」**。v0.8.0 及更早版本请手动安装。

### 三款新游戏

| 游戏 | 玩法 |
| --- | --- |
| 屋顶追星 | 45 秒，3 条命。点击或按空格起跳，空中再按一次可二段跳。越过障碍、收齐星星，连续三组开始加分。 |
| 潮汐钓场 | 55 秒。等浮漂下沉再按住鼠标或空格收线，张力进入红区就松手。每五条鱼中，第五条是金月鱼。 |
| 星灯小径 | 5 关，不限时。点击方块旋转线路，接通所有星灯。按空格获取提示。 |

![屋顶追星](https://raw.githubusercontent.com/YakutsukuriYuu/MacPet/v0.9.0/docs/images/arcade-rooftop.png)

新游戏可按 Esc 暂停或继续。切换窗口或游戏会自动暂停，退出应用后不保留未完成的对局。原来的「接零食」继续保留。四款游戏每满 10 分获得 1 金币，提前结束不发金币，也不刷新最高分。

### 其他改进

- 修复设置面板覆盖宠物大小、快速切换时丢失设置、拖拽与跳跃冲突，以及多屏回中和活动范围预览偏差。
- 钱包遇到异常数据时备份原始存档，并尽量恢复可用的余额、库存和结算记录。
- 限制角色图像缓存占用，重新加载角色包时提示加载错误。

### 安装

支持 macOS 13 及以上版本，适用于 Apple Silicon 和 Intel Mac。

1. 退出旧版 MacPet，下载 `MacPet-0.9.0-macos-universal.zip` 或 `.dmg`。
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
