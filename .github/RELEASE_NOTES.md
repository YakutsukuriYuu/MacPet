## MacPet 桌宠引擎

- **Universal macOS app**（Apple Silicon + Intel），要求 **macOS 13+**
- 内置两个示例角色：像素橘猫、史莱姆
- 角色包、说话气泡、地面阴影、粒子特效、日常小动作和独立设置窗口
- 新增 **活动范围框选、金币钱包、食物商店与游戏金币奖励**

### 本次更新

- **自定义活动范围**：菜单栏或右键 **活动范围 → 框选范围…**，拖出矩形后松手确认；Esc 或右键取消。宠物走动、拖拽、跳跃和接零食均遵守范围，可显示边框或恢复全屏
- **屏幕与角色适配**：范围按显示器及相对比例保存，跨角色共享；缩放、屏幕变化时自动修正，显示器断开时回退可用屏幕
- **金币与食物商店**：菜单 **商店…** 查看余额和背包；小零食 5 金币、正餐 15 金币，购买后喂给当前宠物，成功才消耗库存
- **游戏赚金币**：完整玩完一局接零食，每 10 分兑换 1 金币；提前结束或取消不发币，同局只结算一次，结果面板显示所得金币
- **本地保存**：金币和库存跨角色共享、即时保存，重启保留；恢复角色默认不会清空钱包
- 106 项自动化测试通过，覆盖范围合法化、坐标对齐、交易、保存、结算防重及现有游戏、角色包兼容；另完成原生框选、游戏赚币、购买与喂食流程验收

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
