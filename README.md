# 联动实验室 DormLinkLab

> 《鸿蒙高级应用开发工程师认证》期末大作业 · 主题三「联动实验室——智能宿舍自动化规则编排 App」

学生：王辰雨　学号：20230313143　班级：23 物联网 1 班

## 一、项目简介

「联动实验室」是一个围绕「条件触发 → 设备动作」核心业务闭环打造的 HarmonyOS 应用：
学生自己编排「满足哪些环境条件时，让哪台设备做什么」，再用内置的 Mock 环境发生器（温度 / 湿度 / 光照）检验规则是否按预期联动，全部执行过程以「执行顺序 + 冲突处理」的形式落库成日志。
应用不依赖真实硬件与云平台，所有环境数据由 Mock 传感器产生，规则判定完全由本地规则引擎计算，数据通过 Preferences 持久化，杀掉进程重启后规则、设备、环境、日志全部恢复。

## 二、功能清单

| 模块 | 功能 |
| --- | --- |
| 概览 | 当前 Mock 环境三宫格、三组场景一键演练、手动执行联动、四类设备卡（开关 + 档位条） |
| 规则 | 规则列表、启停开关、新建 / 编辑 / 删除、优先级 P1–P10、单条件与双条件（「且」关系） |
| 环境 | 温度（0–45℃）、湿度（0–100%）、光照（0–2000lux）三路滑块 + 场景预设 |
| 日志 | 每次演练的执行顺序（第 1 步…）、命中规则与优先级、冲突说明、结果汇总、清空 |
| 引擎 | 纯函数规则引擎：条件求值、优先级降序 + 同优先级 id 升序、冲突让位记录 |
| 持久化 | Preferences 同步读写整包 JSON（devices / rules / logs / env） |
| 事件通信 | `@kit.BasicServicesKit` emitter 事件总线，演练完成后广播给界面 |

### 受控设备（4 类）

- 主灯：开/关 + 亮度 0–100%
- 风扇：开/关 + 档位 0–100%
- 空调：开/关 + 制冷温度（数值）
- 窗帘：开/关 + 开合度 0–100%

### 可调整模拟环境数据（3 项）

- 温度 temp（0–45℃）、湿度 humidity（0–100%）、光照 light（0–2000lux）

### 预置规则（6 条，含 3 条双条件规则）

| 规则 | 条件 | 动作 | 优先级 |
| --- | --- | --- | --- |
| 夜间补光 | 光照 < 200 lux | 主灯 开启 · 亮度 70% | P6 |
| 深夜熄灯 | 光照 < 60 lux 且 温度 < 20℃ | 主灯 关闭 | P10 |
| 闷热制冷 | 温度 > 28℃ 且 湿度 > 60% | 空调 开启 · 制冷 24℃ | P8 |
| 高温强风 | 温度 ≥ 30℃ | 风扇 开启 · 3 档 | P5 |
| 强光遮阳 | 光照 > 600 lux | 窗帘 开启 · 开合 30% | P9 |
| 潮湿关窗 | 湿度 > 75% | 窗帘 关闭 | P4 |

其中「夜间补光」与「深夜熄灯」争夺主灯、「强光遮阳」与「潮湿关窗」争夺窗帘，天然构成冲突演示素材：
同一设备被多条规则命中时，引擎按优先级高者生效，并把被让位的一方写入日志的「冲突」区块。

## 三、开发环境

| 项 | 版本 / 说明 |
| --- | --- |
| IDE | DevEco Studio 5.0.5 |
| SDK | HarmonyOS 5.0.5（API 17） |
| 语言 | ArkTS（Stage 模型） |
| UI | ArkUI（声明式组件 + @Builder + @Component/@Prop） |
| 运行设备 | 本地模拟器 Huawei_Phone（x86_64，HarmonyOS 5.0.5） |
| 持久化 | `@kit.ArkData` Preferences |
| 事件 | `@kit.BasicServicesKit` emitter |
| 测试 | Hypium（`@ohos/hypium`）+ Mock 数据 |
| 构建 | hvigor（`assembleHap`，未签名 HAP 可直接安装到模拟器） |

## 四、工程结构

```
entry/src/main/ets
├── entryability/EntryAbility.ets      # 页面入口
├── model/Types.ets                    # 枚举、接口、中文文案工具函数
├── service/RuleEngine.ets             # 规则引擎（纯函数）
├── service/SeedData.ets               # 种子数据（设备/规则/场景）
├── service/RuleStore.ets              # Preferences 持久化
├── service/LinkEventBus.ets           # emitter 事件总线
└── pages/Index.ets                    # 主界面（概览/规则/环境/日志 + 规则编辑浮层）
entry/src/ohosTest/ets/test            # 自动化测试（Hypium）
docs/                                  # 软件需求说明书、截图
```

## 五、运行方法

1. DevEco Studio 打开仓库根目录，等待 Sync 完成（首次会自动拉取 oh_modules 依赖）。
2. 启动本地模拟器 Huawei_Phone（Device Manager → 已创建实例 → 运行）。
3. 选择 `entry` 模块，点击 Run；或在命令行构建：

```bash
# Windows 环境变量（把路径替换成本机 DevEco 安装目录）
set DEVECO_SDK_HOME=D:\DevEco Studio\sdk
set JAVA_HOME=D:\DevEco Studio\jbr
tools\hvigor\bin\hvigorw.bat assembleHap --mode module -p product=default -p buildMode=debug --no-daemon

# 安装到模拟器（未签名 HAP 亦可）
hdc -t 127.0.0.1:5555 install -r entry\build\default\outputs\default\entry-default-unsigned.hap
hdc -t 127.0.0.1:5555 shell aa start -a EntryAbility -b com.dormlink.lab
```

4. 操作路线（完整体验）：**概览选场景/调环境 → 执行联动 → 看设备变化 → 日志看顺序与冲突 → 规则页启停/新建/改优先级 → 退出重启验证恢复**。

## 六、运行截图

截图目录：`docs/screenshots/`

| 文件 | 说明 |
| --- | --- |
| 01_概览初始.jpeg | 首启动态：6 条规则、4 台设备、Mock 环境 30℃/66%/250lux |
| 02_联动执行结果.jpeg | 手动执行联动：空调制冷 24℃、风扇 3 档，记录 1 条日志 |
| 03_规则库.jpeg | 规则库列表与优先级徽标 |
| 04_新建双条件规则.jpeg | 新建规则表单（温度 > 28 且 湿度 > 60 → 空调 开启 3 档） |
| 05_新增规则成功.jpeg | 新增后规则总数 7 条 |
| 06_规则启停控制.jpeg | 停用「夜间补光」，已启用数由 7 降为 6 |
| 07_环境数据调节.jpeg | 滑块把温度调到 42℃，环境数据实时刷新 |
| 08_场景演练_午间高温.jpeg | 一键演练 33℃/70%/900lux：3 个动作、1 处冲突 |
| 09_联动结果_概览.jpeg | 场景执行后的设备状态：风扇 3 档、空调制冷 24℃、窗帘 30% |
| 10_执行日志与冲突.jpeg | 日志按序记录执行步骤，并写明空调被「闷热制冷」(P8) 占用而跳过「自定义规则」(P6) |
| 11_重启后数据恢复.jpeg | 杀进程重启：7 条规则、2 条日志、环境 33/70/900、设备状态全部恢复 |

## 七、自动化测试

`entry/src/ohosTest/ets/test/RuleEngine.test.ets` 覆盖正常、边界、异常三类共 10 条用例（≥ 要求的 6 条）：

- 正常：单条件命中、双条件同时命中、双条件只满足其一不命中
- 边界：阈值相等（`>` 不成立、`>=` 成立）、优先级相同按 id 升序、日志上限截断
- 异常：空规则集、停用规则不参与判定、设备冲突时高优先级生效且低优先级记入 conflicts

执行方式：DevEco Studio 中选中 `entry` → `ohosTest` 运行，或命令行 `hvigorw test`。

## 八、文档

- 软件需求说明书：[`docs/软件需求说明书.md`](docs/软件需求说明书.md)
- 个人报告：`鸿蒙高级应用开发工程师认证-20230313143-王辰雨-期末大作业报告.docx`（随作业提交，不在仓库中）
