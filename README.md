# 钢铁小镇 · Godot 4.5

[播放 150 BPM 快剪版《钢铁小镇》](video/pulse/SteelTown_Pulse.mp4) · [镜头、配乐和制作方法](video/pulse/README.md)

[观看《黄昏》日照延时与 Godot 制作版](video/dusk/DuskStudio.mp4) · [多车型预告片](video/dusk/Dusk.mp4) · [拍摄说明与音乐署名](video/dusk/README.md)

[观看 80 秒实机与制作拆解](video/district07/SteelTown.mp4) · [录制、剪辑与配乐说明](video/district07/README.md)

按 F5 从主菜单进入游戏。选择模式后点击「开始游戏」。按 Esc 暂停，可通过「游戏设置」调整画质、操作、按键与声音，可继续、重开、返回主菜单或退出。退出需二次确认。

![主菜单](screenshots/session_title.png)

## 游戏设置与驾驶反馈

主菜单和暂停界面共用设置页。性能优先、均衡、画质优先三档均可继续细调。可选限帧、垂直同步、帧率显示、渲染比例、抗锯齿、阴影、植被、粒子、环境光遮蔽和辉光。操作偏好支持单独设置开镜灵敏度、按住或切换开镜、反转纵轴和滚轮速度。点击动作再按新键，已占用的键会交换。Esc 取消，滚轮保留缩放。

[画质选项](screenshots/settings_video.png) · [按键绑定](screenshots/settings_keys.png)

- 中心点始终表示鼠标视线。开镜指向对方存活车辆或无限练习车时，绿点表示预计击穿，红点表示预计不会扣除车体生命，其他情况保持黑色。判断仅针对视线中心的接触点，实际命中仍受炮塔跟随和散布影响。圆环跟随模型实际朝向投影，大小表示散布。
- 爬坡逐渐减速，达到 45° 时不能继续上行，更陡时会向坡下滑动。空格急刹。左右履带会留下有数量上限的印迹，重开清空。
- 遭遇战中出局的车辆保留碰撞，车体变灰并持续燃烧。每次有 30% 概率出现炮塔掀飞动画。

[准心与车辙](screenshots/circles.png) · [爆炸](screenshots/break.png) · [残骸](screenshots/wreck.png)

## 车辆与声音

自由驾驶出生点前方偏左有一辆标注「练习车 ∞」的固定车辆。可反复测试游戏命中反馈和履带动画，不计入清场目标。按 R 同时重置练习车和靶场。

7V7 和练习车共用左右履带状态。触发断履带后，车体立即停止移动与转向，镜头仍可操作。每侧独立计时 10 秒，重复触发同侧不延长时间，暂停时停止计时。两侧都恢复后才能继续行驶。此状态不消耗生命，也不会改变装甲分区。

7V7 双方各有三辆林原、两辆逐风和两辆岩岭。玩家选车后队友补齐阵容，AI 与玩家使用相同车型参数。准备页金色条段表示虚构护板分区，逐风最窄，林原居中，岩岭最宽。

每辆车仍有 5 格生命。碰撞盒上的分区固定，不消耗或恢复。游戏使用虚构的等级判定，正面和上部炮塔区根据车型分级，炮塔区用车体碰撞盒上部近似。未击穿和跳弹不扣生命，弹开轨迹没有二次伤害。超时比较剩余生命。

选择任一模式后，在准备页按 ← / → 或点击车型两侧的箭头查看实车预览。点击开始时保存到 `user://fleet.cfg`。三台车采用独立车体模型，复用原有的履带和悬挂动画。逐风采用圆润的沙色车身，岩岭采用棱角分明的灰蓝车身。遭遇战中的 AI 也使用不同模型，按阵营统一着色。

| 车型 | 极速 | 车体转速 | 炮塔转速 | 火力等级 | 击穿伤害 |
|---|---:|---:|---:|---:|---:|
| [07 林原](screenshots/fleet0.png) | 30 km/h | 36°/s | 38°/s | 2 | 1 |
| [12 逐风](screenshots/swift12.png) | 42 km/h | 50°/s | 58°/s | 1 | 1 |
| [23 岩岭](screenshots/ridge23.png) | 22 km/h | 23°/s | 24°/s | 3 | 2 |

[逐风和岩岭的前侧、后侧和侧面实机对照](screenshots/fleet_views.jpg)

[三款车型的炮声对比](docs/verification/vehicle_audio.wav) 每隔 4 秒切换一次，依次为逐风原声、林原短促混音、岩岭重低音混音。玩家和 AI 依据车型选择相同的音源。

主菜单与准备页循环播放 [暮色小镇](assets/audio/district_dusk.wav)。启动对局即停止，暂停、观战、结算保持无背景音乐。[声音设置](screenshots/mix.png) 可独立调整菜单音乐、引擎、履带、撞击与爆炸的音量。

在遭遇战中，[受击瞬间](screenshots/steel_hit.png) 有短促的方向提示、金属碰撞录音和随机爆炸音效。剩余 3 格开始冒烟，2 格及以下显示严重受损，重开时清除。开镜时隐藏本车的受损烟雾。

## 可破坏街景

沿小镇道路行驶可撞倒 [路灯](screenshots/fallen_lamp.png) 和 [电线杆](screenshots/fallen_line.png)，相连的电线会随之下垂。路边的 [废弃轿车](screenshots/fallen_car.png) 会被压扁。场景共包含 36 盏可撞倒的路灯、14 根电线杆和 8 辆可碾压的轿车。重开会恢复这些物件。

自由驾驶和遭遇战中，地面命中会留下带碎石的 [路面弹坑](screenshots/crater.png) 或 [泥地弹坑](screenshots/dirt_crater.png)。弹坑只影响视觉。按粒子特效档位保留最近 16、36 或 64 处，重开清空。

## 小队遭遇战

[呼啸声试听，先左后右](docs/verification/flyby_stereo.wav)。其他车辆的炮弹从当前观察车辆 9 米内擦过时播放一次，随距离衰减。直接命中与本车开火不会触发。可在游戏设置的「声音」中通过「撞击、爆炸与呼啸」调整。

蓝队由你和六名 AI 队友组成，红队有七名 AI 对手。对战使用自由驾驶的 600 米 × 600 米地图。按 M 查看队友和视野内的敌车，白圈标出当前观察的车辆。双方从东西两侧的外环路出发，相距约 320 米，车身迷彩、队标和生命条均区分阵营。每车 5 格生命，友军会挡住来弹但不扣血。玩家出局后自动观战队友。整队出局会结束比赛，150 秒到时比较两队剩余生命总和，相同则平局。

WASD 驾驶，右键开关镜头，滚轮调整视野，左键开火。双方每次装填 6 秒，右下角显示倒计时。第三人称有闪光、烟雾和后坐动画，开镜时隐藏本车近景特效。按 R 重开，Esc 暂停。自由驾驶继续使用原有的 2.5 秒装填。

可在「设置 → 声音」里分别调整「本车与远处炮声」和「撞击、爆炸与呼啸」。远处的炮声会随距离减弱并减少高频。多车齐射时，主输出会限制峰值。
![开镜视角](screenshots/session_zoom.png)

## 自由驾驶与挑战

中心区保留 8 个训练目标。可随时探索地图、开始越野赛或接取道路清障任务。以下任务快捷键只在自由驾驶中生效。
![新版驾驶视角](screenshots/district_street.png)
![河桥与松林](screenshots/district_bridge.png)
![探索地图](screenshots/district_atlas.png)
![开镜](screenshots/district_bottom.png)

## 道路清障

按 J 接单，地图会标出三个临时封闭的路段。可按任意顺序前往，右上角箭头指向最近的未完成地点。驶入 10 米范围，停稳后按住 E 1.6 秒清理。松开按键或移动车辆会中断进度。通车后警示灯转绿，路障碰撞解除。

任务中按 J 取消，完成后按 J 换一组地点。清障和越野赛互斥，切换模式会结束当前挑战。R 重置场景。详见[进度清单](PROGRESS.md)。

![道路清障](screenshots/work_1.png)

## 南郊与松林

从南郊出发，沿草坡车辙穿过干沟和厂区，再过东桥抵达松林。最佳成绩保存在 `user://pine_run.cfg`。自由驾驶时也可以撞开西村和南郊的木围栏、推动农田里的草捆。

![越野路线](screenshots/ride_field.png)
![农田](screenshots/ride_crash.png)

## 操作方式

| 输入 | 功能 |
| --- | --- |
| `W` / `S` | 前进 / 倒车。倒车时按左让车尾向左，按右让车尾向右。原地转向按车头方向操作。 |
| `A` / `D` | 车体左 / 右转向（最高 36°/s，带角加速度） |
| 鼠标移动 | 旋转第三人称环绕镜头（水平 360°，俯仰约 -85°～+85°，平滑插值） |
| 屏幕中心点与细环 | 固定准心，炮塔按车型转速跟随，火炮俯仰范围 -8°～+22°，细环半径表示散布 |
| 鼠标左键 | 开火（初速 200 m/s，按当前散布随机偏移；开火后装填 2.5 s，装填期间不能开火，环上显示琥珀色进度弧；按住则在装填完成后自动再开火） |
| 鼠标滚轮 | 向上拉近、向下拉远。跟车距离 4.5–16 米，开镜视野 14–38°，分别记忆至本次游戏结束。 |
| J / E | 接取或取消清障任务，停车后按住 E 作业。 |
| T | 前往松林越野赛起点或重新挑战。起步计时，依次正向穿过 10 道黄门，M 查看路线，R 回到自由驾驶并重置场景。 |
| 空格 | 急刹，按住时优先停车并抑制转向，松开后恢复驾驶。 |
| M | 开关探索地图。驶近旧教堂、货运站、西山口、松林、南郊车站点亮地标。R 重置本局进度。 |
| 鼠标右键 | 开镜和退镜均保留鼠标观察方向，位置与视野在约 0.22 秒内平滑切换，可中途反向。默认开镜视野为 26°，接近俯仰边界时短线变红。 |
| `Shift`（按住） | 立即停住旋转。第三人称可自由观察，开镜时镜头与炮塔一起锁定。 |
| `Esc` | 暂停、恢复或进入设置。点击「应用并返回」保存到 `user://game_preferences.cfg`。 |
| `R` | 重置靶场：目标/树木恢复、坦克与镜头归位、装填/散布/后坐/UI 归零 |

游戏进行时鼠标被锁定在屏幕中央并隐藏；打开选项菜单后鼠标可见并可点击滑条/按钮。初始窗口 1440×810（居中），使用 `canvas_items` / `expand` 拉伸。

## 功能清单

- **坦克与炮塔**：运行时用 `Vintage.glb` 的三个独立网格替换原车外观，保留 Quaternius 的履带骨架与轮组。车身和履带分别处理悬挂和坡面姿态。
- **行驶与地形**
  - 速度受坡度影响：上坡变慢（最大约 -50%）、下坡变快（最多约 +40%）
  - 车身姿态：平滑加速度驱动俯仰，弹簧和阻尼控制回正。路面附加晃动的侧倾幅度为 0.16°，俯仰幅度为 0.10°。
  - 坡面贴合：车体按地形坡度倾斜并视觉下压贴地；静止时姿态严格归零（回归测试 30 帧抖动 = 0.0000000）
  - 车体材质将原模型颜色、法线和粗糙度贴图与局部迷彩、积尘混合。车尾格栅、侧板和尾灯共用一个 MultiMesh。
  - 履带使用原 GLB 的前进动画曲线，按实际行程独立采样左右两侧。每移动 0.42 米推进一个链节，倒车反向播放，转弯时内外侧速度不同。
  - 行驶时排气随负载改变，持续给油但受阻时保留引擎声，松油滑行时保留履带声，松油停稳后两路淡出。左右履带各采样五点估算支撑平面，再为每侧六个轮位单独计算压缩和回弹。
- **后坐反馈**：第三人称镜头没有额外震动，开镜位置跟随模型标记点，朝向跟随鼠标。
  - 炮管沿炮架向后滑 0.28 m 后回弹，炮口上跳约 1.5°
  - 车体用欠阻尼弹簧绕 X 轴轻微抬头、回落并带一次轻微反向回摆（冲量 0.22 rad/s，刚度 110、阻尼 9.5），实测约 +0.56° → -0.11° → 0.02°，0.8 s 内停稳
  - 车体不后移、不整体上跳；`CameraRig` 中没有任何后坐/震动代码
- **散布与装填**
  - 准心为屏幕中央小黑点和细散布环，第三人称半径范围为 11.5 至 64 逻辑像素。全速直线行驶时约为 48 像素。
  - 行驶、转向、开火时扩圈，静止时恢复。移动附加散布最高 3.6°，车体转向附加散布最高 1.35°。
  - 炮弹落点在散布角内随机偏移，径向按截断正态 `|N(0, 0.45)|` 分布，大概率靠近中心、全部落在环内
  - 装填进度显示在同一圆环上：装填期间琥珀色弧线从 12 点方向顺时针填满，完成后消失
- **开火与爆炸特效**
  - 第三人称开火时闪光渐隐，烟雾持续约 1.45 秒。开镜时不生成炮口烟雾，镜内隐藏残留烟雾与近景火光，保留后坐反馈和远处命中特效。
  - 镜内采用独立的光学遮罩与游戏分划，边缘有轻微畸变、色差与暗角。简化仪表显示目标数、速度和装填状态。
  - 油桶燃爆时闪光在 0.24 秒内衰减，木箱碎裂扬尘，地面和建筑命中只产生尘土和火星。
  - 命中声和破坏声使用 3D 音源。木箱使用已有木材断裂录音。
- **城市与目标**：72 栋建筑，保留中心区的 5 个油桶和 3 个木箱。重置时恢复各个木板的原始位置与碰撞。
- **自然地形与树木**：600m × 600m 高度场地形，市中心矩形 `|x|≤48, |z|≤46` 保持平整，外围为草地缓坡、10 座小丘陵、3 处干燥沟壑；四周有不可见边界墙；51 棵中心区外围树木和成片松林可被坦克撞倒，按 R 恢复。
- **炮弹** 自由驾驶模式结合 Area3D 和逐帧线段检测，游戏初速 200 m/s。
- **UI**：单一 CanvasLayer + 锚点/容器布局；实时显示速度（km/h）、炮塔角度、火炮俯仰、剩余目标；清场横幅“靶场清空”；暂停/选项菜单（`process_mode = ALWAYS`）；除暂停菜单外 HUD 全部 `mouse_filter = IGNORE`
- **音频（原创合成与 CC0 录音）**：引擎循环（随油门、转向和速度调整）、履带车辆实录循环（专门的履带声，随行驶/转向变调）、开火、爆炸、命中、树木压断、清场音效

## 运行方式

**编辑器**：用 Godot 4.5 导入本目录的 `project.godot`，按 `F5` 运行（主场景 `res://scenes/Game.tscn`）。

**命令行（Windows，本机路径）**：

```powershell
& "D:\Godot_v4.5-stable_mono_win64\Godot_v4.5-stable_mono_win64.exe" --path "F:\GoDotsProgrammes\3d-game-demo"
```

若 `godot` 已在 PATH 中：

```bash
godot --path .
```

首次打开工程时 Godot 会自动导入 `assets/` 下的 GLB/WAV/OGG/PNG（工程已附带 `.import` 与 `.godot` 缓存，可直接运行）。

## 自动验证

流程测试加载 `res://scenes/Game.tscn`，独立场景测试加载 `res://scenes/Main.tscn`，输入走 `Input.action_press` / `Input.parse_input_event`（真实 Shift/Esc/R/鼠标右键事件）与 `CameraRig.apply_mouse_look`（与真实鼠标事件相同的逻辑函数）；脚本每帧重新施加仍应保持的按键，避免窗口失焦清空输入。日志保存在 [docs/verification/](docs/verification/)。

| 脚本 | 覆盖内容 | 结果 |
| --- | --- | --- |
| `tools/playtest_stage3.gd` | 加速/减速/转向（30 km/h）、相机第三人称跟随 | **18 / 18** |
| `tools/playtest_tracks.gd` | 起步、巡航姿态、左右链节行程、倒车、差速转向、碰撞停车、履带声音、复位 | 以 60 Hz 物理帧运行 |
| `tools/playtest_stage4.gd` | 中央准心、鼠标环绕、Shift 锁定炮塔、炮塔/火炮自动瞄准与限速、瞄准镜、装填 2.5 s 与圆环、散布扩缩圈与 12 发随机落点分布、开火 VFX（火球/烟雾/火焰粒子/光）、后坐力（仅坦克、轻微翘头摇晃、无镜头后坐）、下载音频、履带骨骼动画、迷彩/悬挂/行驶姿态/排气、静止无抖动、3 秒生命周期 | **145 / 145** |
| `tools/playtest_stage5.gd` | 5 栋建筑碰撞、8 个目标、街道通行、撞墙停止、炮弹被建筑阻挡并产生爆炸、油桶 2 发/木箱 3 发（分材质破坏效果）、摧毁与消失效果、重置 | **49 / 49** |
| `tools/playtest_stage6.gd` | HUD 锚点/容器结构与实时数值（km/h）、Esc 暂停/选项菜单（真实 Esc、鼠标显示、滑条、继续/重置按钮、暂停冻结）、完整清场、清场横幅与音效、R 键重置、炮弹/爆炸清理 | **84 / 84** |
| `tools/playtest_district.gd` | 路网、探索、林地、停车静音、急刹及履带贴地 | **17 / 17** |
| `tools/playtest_terrain.gd` | 600m 地形、市中心平整、丘陵/沟壑高度与坡度、爬坡减速、下坡加速、穿沟、压断树木与重置恢复、边界墙 | **35 / 35** |
| `tools/capture_vfx.gd` | 抓取开火火光 / 白烟 / 装填圆环截图 | 截图 3 张 |
| `tools/final_run.gd` | 真实自动驾驶 120 秒：19 发摧毁 8 个目标（t=87.3 s 清场）、0 次辅助、清场后持续运行到 120.3 s | **9 / 9** |

运行示例：

```powershell
$G = "D:\Godot_v4.5-stable_mono_win64\Godot_v4.5-stable_mono_win64_console.exe"
& $G --path "F:\GoDotsProgrammes\3d-game-demo" --position 60,60 --script res://tools/playtest_stage4.gd
& $G --path "F:\GoDotsProgrammes\3d-game-demo" --position 60,60 --script res://tools/playtest_terrain.gd
& $G --path "F:\GoDotsProgrammes\3d-game-demo" --position 60,60 --script res://tools/final_run.gd
```

> 自动脚本在结束时直接调用 `quit()`，Godot 会打印 RID / ObjectDB “leaked at exit” 提示；这是强制退出测试进程的已知现象。正常启动主场景并关闭时日志干净（仅 Vulkan/Forward+ 初始化两行，无错误与警告）。

## 截图

| 文件 | 说明 |
| --- | --- |
| `screenshots/final_01_start.png` | 开局：城市、靶标、迷彩坦克、HUD（km/h）、中央小黑点与细散布环、远处自然丘陵 |
| `screenshots/final_02_moving.png` | 移动中：HUD 显示实时车速（km/h），镜头随鼠标环绕 |
| `screenshots/final_03_destroyed.png` | 摧毁目标后：剩余目标 7/8，第一处目标消失 |
| `screenshots/final_04_range_cleared.png` | 清场：“靶场清空”横幅与 0/8 |
| `screenshots/final_05_fire_vfx.png` / `final_06_smoke_reload.png` / `final_07_smoke_cloud.png` | 开火火光、火焰粒子、白色烟雾与装填圆环 |
| `screenshots/final_08_terrain.png` / `final_09_hilltop.png` / `final_10_tree_crushed.png` | 外围丘陵草地与树木、爬坡、压断树木 |
| `screenshots/stage4_scope.png` | 右键瞄准镜：缩放视野 + 暗角遮罩 + 十字分划 |
| `screenshots/stage4_aim_frozen.png` | 按住 Shift 锁定炮塔（环变为淡蓝色） |
| `screenshots/stage6_pause_menu.png` | Esc 暂停/选项菜单 |
| `screenshots/final_normal_launch.png` | 正常启动（非测试脚本）画面 |
| `screenshots/stage1.png` … `stage6_*.png` | 各阶段验收过程截图（保留历史记录） |

## 演示视频（AI 创作）

[`video/city_tank_range_demo_ai.mp4`](video/city_tank_range_demo_ai.mp4) — 1 分 36 秒、1280×720、30 fps 的快剪演示视频：实机快剪 + 制作过程 + 字幕解说（无人声旁白）+ 下载的 CC0 背景音乐（“Cyber Runner Music” — ansimuz，OpenGameArt）。文案、字幕、录制脚本与剪辑均由 AI 完成，画面录自真实游戏运行窗口。制作说明与复现方式见 [video/README.md](video/README.md)。

## 项目结构

```text
project.godot                  Godot 4.5 工程（Forward+、输入映射、主场景、MCP 插件）
scenes/
  Game.tscn                    游戏入口、菜单和人机对战
  Main.tscn                    基础场景：环境/光照、Terrain 地面、Trees、District、中心区 5 栋建筑、8 个目标、Tank、CameraRig、Projectiles、ClearSound、UI
  Tank.tscn                    CharacterBody3D + 碰撞 + TankModel 视觉 + 4 个音频播放器
  CameraRig.tscn (camera_rig)  SpringArm3D + Camera3D（鼠标环绕、瞄准镜缩放、防穿墙）
  Target.tscn                  可摧毁靶标（StaticBody3D，程序化油桶/木箱）
  Projectile.tscn              Area3D 炮弹（碰撞球 0.65、视觉球+拖尾+光）
  Explosion.tscn               爆炸特效（程序化火球/烟雾/火花/闪光/可选音效）
  Tree.tscn                    可压断树木（Area3D 触发，程序化针叶/阔叶树 + 树桩）
  UI.tscn                      CanvasLayer：HUD、ScopeMask、Reticle、清场横幅、PauseMenu
scripts/
  Main.gd                      目标/树木管理、清场、重置、信号
  Tank.gd                      底盘、坡度速度、炮塔/火炮自动瞄准、Shift 锁定、装填、散布、随机落点、后坐力、弹簧车身姿态、履带动画、音频、迷彩、排气、开火 VFX
  CameraRig.gd                 第三人称环绕、瞄准镜、平滑、鼠标输入（无后坐/震动）
  Projectile.gd                Area3D 炮弹飞行/命中/3 秒销毁/爆炸生成
  Explosion.gd                 程序化爆炸特效与生命周期
  Target.gd                    HP、受击反馈、摧毁消失、音效、复位
  Tree.gd                      压断、倒下动画、树桩、复位
  Atlas.gd                     地图与五处地标探索
  District.gd                  街区、桥梁、铁路、碰撞和植被分块
  Foliage.gd                   松树和草丛网格
  Terrain.gd                   600m 高度场生成（HeightMapShape3D + ArrayMesh）、地形采样/坡度、边界墙、种树
  Reticle.gd                   中央小黑点 + 细散布环 + 装填弧 + 瞄准镜分划
  UI.gd                        HUD 实时数值（km/h）、清场横幅、瞄准镜遮罩
  PauseMenu.gd                 Esc 暂停/选项菜单（灵敏度、音量、继续、重置、退出）
assets/
  tank/                        quaternius_tank.glb、TankModel.tscn、tank_camo.gdshader
  buildings/                   5 个 Kenney 建筑 GLB + 共享 colormap + 封装好的 BuildingA..E.tscn
  audio/                       原创合成与 CC0 音频（见 CREDITS.md）
  vfx/                         Kenney Particle Pack 的 fire_01/smoke_05 贴图（烟雾已处理为白色）
  terrain/terrain.gdshader     城市混凝土 ↔ 自然草地/岩石/泥土混合着色器
  ui/scope_mask.gdshader       瞄准镜暗角遮罩
tools/
  build_tank_model.gd          GLB → 规范化 TankModel.tscn（含 TurretPivot/GunPitch/Muzzle/AnimationPlayer）
  build_buildings.gd           Kenney GLB → 带碰撞的 Building*.tscn
  playtest_stage3/4/5/6.gd     各阶段自动试玩（真实窗口）
  playtest_terrain.gd          地形/爬坡/沟壑/压树/边界测试
  final_run.gd                 120 秒真实运行与最终截图
  capture_vfx.gd               开火 VFX 截图脚本
docs/
  verification/                自动试玩原始日志与结果摘要
  licenses/                    Kenney City Kit Industrial / Particle Pack 原始 License.txt
CREDITS.md                     素材来源、作者、许可、处理说明
CLAUDE.md                      项目约束与最终实现说明
```

## 素材来源与许可（摘要，详见 [CREDITS.md](CREDITS.md)）

- **坦克**：[Mint Vintage World War Tank](https://mint.gg/free-3d-models/vintage-world-war-tank) 与 Quaternius Tank 均为 CC0。
- **建筑**：Kenney City Kit (Industrial)（**CC0 1.0**），使用 `building-a/c/e/m/q.glb`
- **特效贴图**：Kenney Particle Pack（**CC0 1.0**），`fire_01.png`、`smoke_05.png`（处理后为纯白烟雾）
- **音效**：全部为下载的 **CC0** 素材 —— OpenGameArt（`racing-car-engine-sound-loops` by domasx2；`Cannon fire` by thimras；`25 CC0 bang / firework SFX` by rubberduck；`Win sound effect` by listener）、Freesound #121531 `tracked vehicle.wav` by cognito perceptu（专门下载的履带车辆实录循环）、Kenney Impact Sounds（命中、树木压断）。**无自生成音频**
- **字体**：Godot `SystemFont` 使用系统微软雅黑等字体回退，未打包字体文件
- **引擎**：Godot Engine 4.5-stable（MIT）；Breakpoint MCP 插件仅用于开发/验证

## 已知问题与说明

1. **Meshy 素材偏差**：Meshy 要求登录 + 付费 Pro 才能下载社区模型 GLB（CC0 Panther 页面按钮显示“下载 PRO”，提示“订阅以下载社区模型”）；经用户确认改用 Quaternius CC0 坦克。下载的 Meshy 公共预览文件（`.meshy` 格式）未用于游戏。
2. **Freesound 音质**：`track_loop.wav` 来源是 Freesound 免登录的 128 kbps HQ MP3 预览（原始无损文件需登录下载）；已转换为 44.1 kHz 单声道 WAV 并交叉淡化循环。若后续能登录 Freesound，可直接替换为原始 WAV 并重新运行 `tools/playtest_stage4.gd`。
3. **中文字体依赖系统字体**：HUD/菜单字体通过 `SystemFont` 调用 `Microsoft YaHei UI` 等；在没有这些字体的平台（如部分 Linux 容器）可能回退为无中文字形的默认字体。
4. **坡面视觉与碰撞**：碰撞体是水平盒体，在坡面上会以上坡侧棱边支撑而抬高（实测中心比地形高约 0.3–0.9 m）；已用“视觉倾斜 + 视觉下压”贴合坡面，但极陡处履带仍可能与地面有轻微穿插。碰撞盒为水平盒也使上下坡的“坦克根节点高度”与地形中心高度存在偏差，自动测试按坡度容许误差判定。
5. **坦克不撞靶标/树木**：坦克碰撞掩码只包含 World(1)，可直接穿过油桶/木箱（避免被卡住）并压断树木；树木是 Area3D 触发器，不是实体障碍。
6. 开镜灵敏度根据视野变化调整，选项菜单内的基础灵敏度对两种模式都生效。
7. 第三人称与开镜都可越过模型的俯仰限制继续观察，黑点固定居中。回到可动范围后模型恢复跟随。
8. **相机极端情况**：SpringArm3D 使用射线 + 0.45 m margin、无 Shape；若坦克紧贴墙面倒车，相机可能贴近炮塔，但不会穿过已检测到的墙体。
9. **自动测试退出提示**：测试脚本 `quit()` 退出时出现 RID/ObjectDB 泄漏警告，是测试进程被强制结束时的 Godot 已知输出；正常启动/关闭无任何报错（`final_normal_launch.png` 与干净日志为证）。
10. **素材下载目录**：`F:/GoDotsProgrammes/3d-game-demo-downloads/` 为制作过程的原始下载/解压/候选文件（约 250 MB），不属于工程，可整体删除；工程内已保留实际使用的素材与许可文件。
11. **MCP 插件**：`project.godot` 保留了初始工程自带的 `BreakpointRuntimeBridge` autoload 与 Breakpoint MCP 插件（仅开发运行监听 127.0.0.1:9081）；它不参与游戏逻辑。MCP 的 `godot_run_project` 因服务端未配置 `GODOT_BIN` 无法启动游戏，故所有运行均使用完整 Godot 路径从命令行/自动脚本启动。
12. 自由驾驶和遭遇战使用同一游戏弹速。每个物理帧检查经过的线段，降低穿过薄物件的概率。

