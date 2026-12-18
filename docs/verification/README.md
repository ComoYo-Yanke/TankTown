# 自动验证记录

所有试玩脚本均在真实游戏窗口（Vulkan / Forward+ / RTX 4050，1440×810）中运行主场景 `res://scenes/Main.tscn`，由脚本调用 `Input.action_press`、`Input.parse_input_event` 与 `CameraRig.apply_mouse_look` 驱动；使用真实 `R` / `Esc` / `Shift` / 鼠标右键的 `InputEvent` 注入验证对应按键路径。以下日志为最终构建上的全量回归结果（2026-12-15）。

| 日志 | 结果 | 说明 |
| --- | --- | --- |
| [playtest_stage3.log](playtest_stage3.log) | 18 / 18 | WASD 加减速/转向（最高 30 km/h）、第三人称相机跟随 |
| [playtest_stage4.log](playtest_stage4.log) | 143 / 143 | 中央准心、环绕镜头、Shift 锁定炮塔、炮塔/火炮自动瞄准与限速、瞄准镜、装填 2.5s 与圆环、散布扩缩圈与 12 发随机落点、后坐力（仅坦克、轻微翘头摇晃、无镜头后坐）、迷彩/悬挂/行驶姿态/排气/静止无抖动、开火火光与白烟、下载音频、履带动画、3 秒生命周期 |
| [playtest_stage5.log](playtest_stage5.log) | 49 / 49 | 5 栋 Kenney 建筑碰撞、8 目标、街道通行、撞墙、炮弹被建筑挡住并爆炸、油桶 2 发/木箱 3 发摧毁与消失 |
| [playtest_stage6.log](playtest_stage6.log) | 84 / 84 | HUD 锚点/容器与实时数值（km/h）、Esc 选项菜单（鼠标、滑条、继续/重置、暂停冻结）、完整清场、清场横幅/音效、R 键重置、炮弹/爆炸清理 |
| [playtest_terrain.log](playtest_terrain.log) | 35 / 35 | 260m 地形、平整市区、丘陵/沟壑、爬坡减速、下坡加速、过沟、压断树木及重置恢复、边界墙 |
| [final_run.log](final_run.log) | 9 / 9 | 120.3 秒真实运行：自动驾驶 19 发摧毁 8 目标（t=87.3s 清场），0 次辅助传送，清场后保持运行满 2 分钟 |
| [capture_vfx.log](capture_vfx.log) | 截图 3 张 | 开火火光、白烟与装填圆环截图（`final_05/06/07`） |
| [final_normal_launch.log](final_normal_launch.log) | 干净日志 | 非测试脚本正常启动 + 正常关闭窗口：仅 Godot 版本与 Vulkan/Forward+ 两行，无任何错误/警告 |

## 说明

- 自动脚本最后直接调用 `quit()` 结束进程，Godot 会在日志末尾打印 `RID allocations ... leaked at exit` / `ObjectDB instances leaked` / `Pages in use exist at exit` 等提示；这是测试进程被强制退出的已知输出，**不是游戏运行时错误**（各日志在退出提示之前没有任何 ERROR/WARNING/SCRIPT ERROR）。
- 正常启动主场景（非测试脚本）并正常关闭窗口时，控制台日志仅有引擎版本与 Vulkan 初始化两行，无任何错误/警告（见 `final_normal_launch.log` 与 `screenshots/final_normal_launch.png`）。早期版本在正常关闭时会因建筑场景嵌套 GLB 实例而打印退出期泄漏提示，现已把 `BuildingA..E.tscn` 展平为直接 `MeshInstance3D` 子节点（并同步更新 `tools/build_buildings.gd`）修复。
- 复现命令见项目根目录 [README.md](../../README.md)。
