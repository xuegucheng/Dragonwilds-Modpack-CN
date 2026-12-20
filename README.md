# 符文世界：龙之荒野 · 单人便利整合包

**免费 · 简体中文 · Windows 10/11 Steam 版 · v0.1.0 测试版**

[**下载整合包 ZIP**](https://github.com/xuegucheng/Dragonwilds-Modpack-CN/archive/refs/heads/master.zip)　|　[反馈问题](https://github.com/xuegucheng/Dragonwilds-Modpack-CN/issues)

跑一趟沼泽，最怕传送时才发现符文用完了。默认版自动补充法律符文，回家前按 F9 还能顺手拾取身边的掉落物。保留原版技能解锁、传送冷却和战斗规则。**没有传送石、制符未到 27 级时，补充符文不会直接解锁回家技能。**

> 仅供离线单人游玩。补给的符文会随角色存盘，卸载不会扣回。请勿带入共享世界。未验证当前版本的游戏兼容性或 Steam 成就，重视成就的玩家建议先用测试角色尝试。没有官方背书。

## 三步开始

1. 先正常进游戏存档一次，完全退出。下载上面的 ZIP，解压整个文件夹。不要在压缩包里运行。
2. 双击 **双击安装.cmd**。自动寻找 Steam 游戏目录。若弹出选目录窗口，选择 Steam → 管理 → 浏览本地文件打开的那一层，里面应有 RSDragonwilds 子目录。无需管理员权限。
3. 看到“安装完成”后，从 Steam 启动单人世界。靠近地面掉落物按 **F9**，再检查符文袋。

首次安装会从 [GitHub 下载约 9 MB 的 UE4SS 社区加载器](https://github.com/MichaelRyan2319/RSDragonwilds-UE4SS/releases/tag/v3.0.1-1217-r2)，只接受下方固定校验值的版本。已有 UE4SS 时沿用本机版本，不会自动升级。遇到同名模组会停下，先确认旧版来源和备份，勿直接覆盖。

## 用法

| 功能 | 默认行为 | 调整方式 |
| --- | --- | --- |
| 法律符文补给 | 每秒检查一次，少于 500 枚时补到 500 枚 | Ctrl + F6 切换。退出游戏后编辑已安装的 InfiniteLawRunes/config.txt，TargetCount 是目标数，Enabled 是总开关 |
| 附近拾取 | F9 扫描附近掉落物 | F8 开关木石自动拾取，默认关，若卡顿请关闭。F7 是开发者诊断键 |
| 体力与负重（可选） | 默认版不安装 | 已有 UE4SS 4.x 的玩家可改用「可选含负重版安装.cmd」，同时安装上面两项。主菜单 → 世界设置 → 高级 → 体力与负重，建议只调负重到 2 倍 |

负重版需要加载器 DLL 的主版本号可识别为 4 或更高。若版本识别失败，请先核对加载器，确认兼容后也可自行把 Optional 下的 InfinityStamina 放到下方 Mods 目录。手动放的文件需自行移除。普通版与负重版二选一，不要叠装。中文覆盖安装器、说明、补给配置注释和可选模组菜单。原作者的开发日志保留原文。

安装位置（从 Steam 游戏根目录起）：
`RSDragonwilds\Binaries\Win64\ue4ss\Mods`

## 卸载与存档

- 退出游戏，双击 **双击卸载.cmd**。安装记录和备份在 `%LOCALAPPDATA%\Dragonwilds-Modpack-CN`。卸载会把本包安装的模组目录整体移到 Removed- 开头的文件夹，保留其中改过的配置。
- 本包首次安装的加载器会移走未被更换的 dwmapi.dll，保留 ue4ss 文件夹。依赖这个加载器的其他模组也会暂停工作。安装前已有的加载器会保留。
- 安装时复制 SaveGames 和存在的 SaveCharacters 到同一份 Backup- 目录。要恢复存档，先关闭游戏、确认 Steam 云同步状态，另存当前进度，再将选定备份中两个目录放回 `%LOCALAPPDATA%\RSDragonwilds\Saved`。恢复会回退到备份时的进度。
- 单独的「本地PAK安装.cmd」只处理自己放入 Mods 文件夹的 .pak 及同名 .ucas、.utoc，使用「本地PAK卸载.cmd」移除。默认整合包无需这一步。
- 如 Windows 阻止下载的脚本，请先审阅源码并核实下载来源。确认可信后可在 ZIP 属性里解除锁定，再重新解压。无须关闭安全软件。
- 下载失败可从上述版本页下载 UE4SS-RSDragonwilds.zip 原样放在安装脚本旁，再双击安装。SHA-256 为 `3e6e87f5cf10a58aebf0d75d244f28168c0a5ffd128af36008070b758747cec9`。校验只确认文件一致性。

## 来源与许可

以下原作均按 MIT 授权收录，完整版权和许可见 [licenses](licenses)。本项目维护者提供的安装脚本和中文翻译也采用 [MIT](LICENSE)。游戏及加载器归各自权利人所有，仓库不分发游戏本体和加载器二进制。

| 模组 | 来源 | 本包调整 |
| --- | --- | --- |
| Infinite Law Runes | [geodude-tech](https://github.com/geodude-tech/dragonwilds-mods/tree/2d30e98d4e2233a2c135dd19611eb9f3d0e87950/InfiniteLawRunes) | 中文配置注释 |
| DragonWildsAutoPickup | [fire-olli](https://github.com/fire-olli/DragonWildsAutoPickup/tree/8caa3fdfcda5236bf464324925c1e171f95850db) | 增加启用标记 |
| Boundless Stamina & Weight | [Buloque](https://github.com/Buloque/boundless-stamina-weight/tree/f528d3535c4fd1a21942d54e48ec66204fa8493b) | 合并依赖，汉化菜单与状态 |

遵守 [Jagex 社区模组规范](https://legal.jagex.com/docs/policies/runescape-dragonwilds-community-modding-guidelines)。本包未收录移动加速、跨箱取材、双倍采集或成就补丁。

## 测试范围

已在 Linux PowerShell 7 模拟目录测试默认安装、备份、移除和重装，使用实际加载器 ZIP 验证校验与解压，未运行 DLL。Lua 5.4 已检查脚本语法并运行上游法律符文模拟测试和负重规则测试。尚未验证 Windows PowerShell 5.1、Steam 注册表自动定位、游戏内显示及各插件共同运行。反馈时请附游戏版本、加载器版本、安装方式和报错，隐藏本机用户名和个人路径。
