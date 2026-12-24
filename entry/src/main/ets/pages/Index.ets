import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  AppData,
  Cond,
  Device,
  DeviceKind,
  Env,
  LogEntry,
  LogStep,
  Metric,
  Rule,
  RuleAction,
  SceneDef,
  actionText,
  deviceLabel,
  deviceValueText,
  metricUnit,
  ruleCondText,
  timeText
} from '../model/Types';
import { buildDefaultData, buildScenes } from '../service/SeedData';
import { applyActions, RuleEngine } from '../service/RuleEngine';
import { RuleStore } from '../service/RuleStore';
import { LinkEventBus, RuleRunEvent } from '../service/LinkEventBus';

const C_PRIMARY: string = '#4F5BF5';
const C_TITLE: string = '#1E2340';
const C_SUB: string = '#7A8199';
const C_CARD: string = '#FFFFFF';
const C_WARN: string = '#D9822B';

const TABS: string[] = ['概览', '规则', '环境', '日志'];
const OPS: string[] = ['>', '>=', '<', '<='];

function metricMax(m: Metric): number {
  if (m === Metric.TEMP) {
    return 45;
  }
  if (m === Metric.HUMIDITY) {
    return 100;
  }
  return 2000;
}

/** 顶部统计项（用 @Prop 组件，保证数据变化时刷新） */
@Component
struct StatCell {
  @Prop value: string = '';
  @Prop label: string = '';

  build() {
    Column({ space: 2 }) {
      Text(this.value)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
      Text(this.label)
        .fontSize(10)
        .fontColor('#D6DBFF')
    }
    .width('25%')
    .alignItems(HorizontalAlign.Start)
  }
}

/** 环境数据小卡 */
@Component
struct EnvMini {
  @Prop name: string = '';
  @Prop value: string = '';
  @Prop unit: string = '';
  @Prop color: string = '#4F5BF5';

  build() {
    Column({ space: 4 }) {
      Text(this.name)
        .fontSize(11)
        .fontColor('#7A8199')
      Row({ space: 3 }) {
        Text(this.value)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.color)
        Text(this.unit)
          .fontSize(11)
          .fontColor('#7A8199')
      }
    }
    .width('32%')
    .alignItems(HorizontalAlign.Start)
    .padding(12)
    .borderRadius(14)
    .backgroundColor('#F7F8FD')
  }
}

/** 设备卡 */
@Component
struct DeviceCard {
  @Prop devName: string = '';
  @Prop power: boolean = false;
  @Prop valueText: string = '';
  @Prop level: number = 0;
  onToggle: (on: boolean) => void = (on: boolean) => {};

  build() {
    Column({ space: 10 }) {
      Row() {
        Row({ space: 6 }) {
          Row()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(this.power ? '#22C55E' : '#C9CEDB')
          Text(this.devName)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1E2340')
        }

        Blank()

        Toggle({ type: ToggleType.Switch, isOn: this.power })
          .selectedColor('#4F5BF5')
          .onChange((on: boolean) => {
            this.onToggle(on);
          })
      }
      .width('100%')

      Text(this.valueText)
        .fontSize(12)
        .fontColor('#7A8199')

      Progress({ value: this.power ? this.level : 0, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(6)
        .color(this.power ? '#4F5BF5' : '#DFE3EE')
        .backgroundColor('#EEF0F7')
    }
    .width('48%')
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(16)
    .backgroundColor('#FFFFFF')
  }
}

/** 选择项胶囊 */
@Component
struct Chip {
  @Prop text: string = '';
  @Prop selected: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.text)
      .fontSize(12)
      .fontColor(this.selected ? '#FFFFFF' : '#7A8199')
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(10)
      .backgroundColor(this.selected ? '#4F5BF5' : '#EDEFF8')
      .onClick(() => {
        this.onTap();
      })
  }
}

/** 环境滑块 */
@Component
struct EnvSlider {
  @Prop name: string = '';
  @Prop value: number = 0;
  @Prop unit: string = '';
  @Prop maxValue: number = 100;
  @Prop color: string = '#4F5BF5';
  onValue: (v: number) => void = (v: number) => {};

  build() {
    Column({ space: 8 }) {
      Row() {
        Text(this.name)
          .fontSize(13)
          .fontColor('#1E2340')
        Blank()
        Text(this.value.toString() + ' ' + this.unit)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.color)
      }
      .width('100%')

      Slider({ value: this.value, min: 0, max: this.maxValue, step: 1 })
        .selectedColor(this.color)
        .trackThickness(5)
        .width('100%')
        .onChange((v: number) => {
          this.onValue(Math.round(v));
        })
    }
    .width('100%')
    .padding(16)
    .borderRadius(16)
    .backgroundColor('#FFFFFF')
  }
}

@Entry
@Component
struct Index {
  @State data: AppData = buildDefaultData();
  // 视图镜像：ArkUI 对对象型 @State 的深层变化追踪不稳定，故用基础类型镜像驱动刷新
  @State rev: number = 0;
  @State sRules: number = 0;
  @State sEnabled: number = 0;
  @State sLogs: number = 0;
  @State sDev: number = 0;
  @State sTemp: number = 0;
  @State sHum: number = 0;
  @State sLight: number = 0;
  @State devOn: boolean[] = [];
  @State devLv: number[] = [];
  @State devName: string[] = [];
  @State devVal: string[] = [];
  @State tab: number = 0;
  @State lastTip: string = '尚未执行联动演练';
  @State showEditor: boolean = false;
  @State draftId: number = -1;
  @State draftName: string = '';
  @State dM1: Metric = Metric.TEMP;
  @State dOp1: string = '>';
  @State dV1: number = 28;
  @State dSecond: boolean = false;
  @State dM2: Metric = Metric.HUMIDITY;
  @State dOp2: string = '>';
  @State dV2: number = 60;
  @State dKind: DeviceKind = DeviceKind.AC;
  @State dPower: boolean = true;
  @State dLevel: number = 3;
  @State dPriority: number = 6;
  private scenes: SceneDef[] = buildScenes();

  aboutToAppear(): void {
    RuleStore.init(getContext(this) as common.UIAbilityContext);
    this.data = RuleStore.load();
    this.sync(this.data);
    LinkEventBus.subscribe((e: RuleRunEvent) => {
      this.lastTip = e.scene + '：' + e.actionCount + ' 个动作，' + e.conflictCount + ' 处冲突';
    });
  }

  aboutToDisappear(): void {
    LinkEventBus.unsubscribe();
  }

  onBackPress(): boolean {
    if (this.showEditor) {
      this.showEditor = false;
      return true;
    }
    return false;
  }

  private commit(next: AppData): void {
    this.data = next;
    this.sync(next);
    RuleStore.save(next);
  }

  /** 把业务数据映射为基础类型视图状态，确保界面随数据变化刷新 */
  private sync(d: AppData): void {
    this.rev = this.rev + 1;
    this.sRules = d.rules.length;
    let n: number = 0;
    for (let i = 0; i < d.rules.length; i++) {
      if (d.rules[i].enabled) {
        n++;
      }
    }
    this.sEnabled = n;
    this.sLogs = d.logs.length;
    this.sDev = d.devices.length;
    this.sTemp = d.env.temp;
    this.sHum = d.env.humidity;
    this.sLight = d.env.light;
    const on: boolean[] = [];
    const lv: number[] = [];
    const nm: string[] = [];
    const vt: string[] = [];
    for (let i = 0; i < d.devices.length; i++) {
      on.push(d.devices[i].power);
      lv.push(d.devices[i].level);
      nm.push(deviceLabel(d.devices[i].kind));
      vt.push(deviceValueText(d.devices[i]));
    }
    this.devOn = on;
    this.devLv = lv;
    this.devName = nm;
    this.devVal = vt;
  }

  private enabledCount(): number {
    let n: number = 0;
    for (let i = 0; i < this.data.rules.length; i++) {
      if (this.data.rules[i].enabled) {
        n++;
      }
    }
    return n;
  }

  private copyData(devices: Device[], rules: Rule[], logs: LogEntry[], env: Env): AppData {
    const d: AppData = { devices: devices, rules: rules, logs: logs, env: env };
    return d;
  }

  private runEngine(scene: string): void {
    const logId: number = (this.data.logs.length > 0 ? this.data.logs[0].id : 0) + 1;
    const res = RuleEngine.run(this.data.rules, this.data.env, scene, Date.now(), logId);
    const logs: LogEntry[] = [res.log].concat(this.data.logs);
    const kept: LogEntry[] = logs.slice(0, 40);
    this.commit(this.copyData(applyActions(this.data.devices, res.actions), this.data.rules, kept, this.data.env));
    LinkEventBus.publish({
      logId: logId,
      scene: scene,
      actionCount: res.log.steps.length,
      conflictCount: res.log.conflicts.length
    });
    promptAction.showToast({ message: res.log.result, duration: 2000 });
    this.lastTip = scene + ' · ' + res.log.result;
  }

  private applyScene(s: SceneDef): void {
    const env: Env = { temp: s.env.temp, humidity: s.env.humidity, light: s.env.light };
    this.commit(this.copyData(this.data.devices, this.data.rules, this.data.logs, env));
    this.runEngine('场景：' + s.name);
  }

  private setEnvValue(m: Metric, v: number): void {
    const env: Env = { temp: this.data.env.temp, humidity: this.data.env.humidity, light: this.data.env.light };
    if (m === Metric.TEMP) {
      env.temp = v;
    } else if (m === Metric.HUMIDITY) {
      env.humidity = v;
    } else {
      env.light = v;
    }
    this.commit(this.copyData(this.data.devices, this.data.rules, this.data.logs, env));
  }

  private toggleDevice(index: number, on: boolean): void {
    const devices: Device[] = this.data.devices.map((d: Device, i: number): Device => {
      if (i === index) {
        const x: Device = { kind: d.kind, power: on, level: d.level };
        return x;
      }
      return d;
    });
    this.commit(this.copyData(devices, this.data.rules, this.data.logs, this.data.env));
  }

  private toggleRule(id: number, on: boolean): void {
    const rules: Rule[] = this.data.rules.map((r: Rule): Rule => {
      if (r.id === id) {
        const x: Rule = {
          id: r.id, name: r.name, conds: r.conds, action: r.action, priority: r.priority, enabled: on
        };
        return x;
      }
      return r;
    });
    this.commit(this.copyData(this.data.devices, rules, this.data.logs, this.data.env));
  }

  private deleteRule(id: number): void {
    const rules: Rule[] = this.data.rules.filter((r: Rule): boolean => r.id !== id);
    this.commit(this.copyData(this.data.devices, rules, this.data.logs, this.data.env));
    promptAction.showToast({ message: '已删除规则', duration: 1500 });
  }

  private openEditor(r?: Rule): void {
    if (r === undefined) {
      this.draftId = -1;
      this.draftName = '自定义规则';
      this.dM1 = Metric.TEMP;
      this.dOp1 = '>';
      this.dV1 = 28;
      this.dSecond = false;
      this.dM2 = Metric.HUMIDITY;
      this.dOp2 = '>';
      this.dV2 = 60;
      this.dKind = DeviceKind.AC;
      this.dPower = true;
      this.dLevel = 3;
      this.dPriority = 6;
    } else {
      this.draftId = r.id;
      this.draftName = r.name;
      this.dM1 = r.conds[0].metric;
      this.dOp1 = r.conds[0].op;
      this.dV1 = r.conds[0].value;
      if (r.conds.length > 1) {
        this.dSecond = true;
        this.dM2 = r.conds[1].metric;
        this.dOp2 = r.conds[1].op;
        this.dV2 = r.conds[1].value;
      } else {
        this.dSecond = false;
        this.dM2 = Metric.HUMIDITY;
        this.dOp2 = '>';
        this.dV2 = 60;
      }
      this.dKind = r.action.kind;
      this.dPower = r.action.power;
      this.dLevel = r.action.level;
      this.dPriority = r.priority;
    }
    this.showEditor = true;
  }

  private confirmEditor(): void {
    if (this.draftName.length === 0) {
      promptAction.showToast({ message: '请填写规则名称', duration: 1500 });
      return;
    }
    const conds: Cond[] = [];
    conds.push({ metric: this.dM1, op: this.dOp1, value: this.dV1 });
    if (this.dSecond) {
      conds.push({ metric: this.dM2, op: this.dOp2, value: this.dV2 });
    }
    const act: RuleAction = { kind: this.dKind, power: this.dPower, level: this.dLevel };
    let maxId: number = 0;
    for (let i = 0; i < this.data.rules.length; i++) {
      if (this.data.rules[i].id > maxId) {
        maxId = this.data.rules[i].id;
      }
    }
    if (this.draftId >= 0) {
      const rules: Rule[] = this.data.rules.map((r: Rule): Rule => {
        if (r.id === this.draftId) {
          const x: Rule = {
            id: r.id, name: this.draftName, conds: conds, action: act, priority: this.dPriority, enabled: r.enabled
          };
          return x;
        }
        return r;
      });
      this.commit(this.copyData(this.data.devices, rules, this.data.logs, this.data.env));
    } else {
      const nr: Rule = {
        id: maxId + 1, name: this.draftName, conds: conds, action: act, priority: this.dPriority, enabled: true
      };
      const rules: Rule[] = this.data.rules.concat([nr]);
      this.commit(this.copyData(this.data.devices, rules, this.data.logs, this.data.env));
    }
    this.showEditor = false;
    promptAction.showToast({ message: '规则已保存', duration: 1500 });
  }

  private clearLogs(): void {
    this.commit(this.copyData(this.data.devices, this.data.rules, [], this.data.env));
  }

  build() {
    Stack() {
      Column() {
        this.header()
        this.tabBar()
        Column() {
          if (this.tab === 0) {
            this.dashboard();
          } else if (this.tab === 1) {
            this.rulesView();
          } else if (this.tab === 2) {
            this.envView();
          } else {
            this.logView();
          }
        }
        .layoutWeight(1)
        .width('100%')
      }
      .width('100%')
      .height('100%')

      if (this.showEditor) {
        this.editorOverlay();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F4F5FA')
  }

  @Builder
  header() {
    Column() {
      Row() {
        Column({ space: 4 }) {
          Text('联动实验室')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
          Text('智能宿舍 · 条件触发设备动作的规则编排与演练')
            .fontSize(12)
            .fontColor('#DDE2FF')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Text('Mock 模式')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .borderRadius(20)
          .backgroundColor('#66FFFFFF')
      }
      .width('100%')

      Row() {
        StatCell({ value: this.sRules.toString(), label: '规则总数' })
        StatCell({ value: this.sEnabled.toString(), label: '已启用' })
        StatCell({ value: this.sLogs.toString(), label: '演练记录' })
        StatCell({ value: this.sDev.toString(), label: '受控设备' })
      }
      .width('100%')
      .margin({ top: 18 })
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 26, bottom: 22 })
    .linearGradient({ angle: 150, colors: [['#3D5AFE', 0], ['#6C4CFF', 0.55], ['#9A57FF', 1]] })
  }

  @Builder
  tabBar() {
    Row() {
      ForEach(TABS, (t: string, i: number) => {
        Column({ space: 6 }) {
          Text(t)
            .fontSize(15)
            .fontColor(this.tab === i ? C_PRIMARY : C_SUB)
            .fontWeight(this.tab === i ? FontWeight.Bold : FontWeight.Normal)
          Row()
            .width(22)
            .height(3)
            .borderRadius(2)
            .backgroundColor(this.tab === i ? C_PRIMARY : '#00000000')
        }
        .layoutWeight(1)
        .onClick(() => {
          this.tab = i;
        })
      }, (t: string) => t)
    }
    .width('100%')
    .padding({ top: 14, bottom: 10 })
    .backgroundColor(C_CARD)
    .borderRadius({ topLeft: 24, topRight: 24 })
  }

  @Builder
  dashboard() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 12 }) {
          Row() {
            Text('当前 Mock 环境')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(C_TITLE)
            Blank()
            Text(this.lastTip)
              .fontSize(10)
              .fontColor(C_SUB)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .textAlign(TextAlign.End)
          }

          Row({ space: 10 }) {
            EnvMini({ name: '温度', value: this.sTemp.toString(), unit: '℃', color: '#FF7A45' })
            EnvMini({ name: '湿度', value: this.sHum.toString(), unit: '%', color: '#13A8A8' })
            EnvMini({ name: '光照', value: this.sLight.toString(), unit: 'lux', color: '#F2B600' })
          }
          .width('100%')
        }
        .backgroundColor(C_CARD)
        .borderRadius(18)
        .padding(16)
        .width('100%')

        Column({ space: 12 }) {
          Text('场景演练')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(C_TITLE)
          Text('选择一组预设环境，立即执行全部规则并写入日志')
            .fontSize(11)
            .fontColor(C_SUB)
          Row({ space: 8 }) {
            ForEach(this.scenes, (s: SceneDef) => {
              Column({ space: 2 }) {
                Text(s.name)
                  .fontSize(12)
                  .fontColor('#FFFFFF')
                  .fontWeight(FontWeight.Medium)
                Text('T' + s.env.temp + ' H' + s.env.humidity + ' L' + s.env.light)
                  .fontSize(9)
                  .fontColor('#E4E8FF')
              }
              .layoutWeight(1)
              .padding({ left: 8, right: 8, top: 8, bottom: 8 })
              .borderRadius(12)
              .backgroundColor('#5A6BF0')
              .onClick(() => {
                this.applyScene(s);
              })
            }, (s: SceneDef) => s.id.toString())
          }
          .width('100%')

          Button('按当前环境执行联动')
            .width('100%')
            .height(44)
            .fontSize(15)
            .fontColor('#FFFFFF')
            .backgroundColor(C_PRIMARY)
            .borderRadius(12)
            .onClick(() => {
              this.runEngine('手动演练');
            })
        }
        .backgroundColor(C_CARD)
        .borderRadius(18)
        .padding(16)
        .width('100%')

        Row() {
          Text('设备状态')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(C_TITLE)
            .layoutWeight(1)
          Text('可手动开关，规则执行后被覆盖')
            .fontSize(10)
            .fontColor(C_SUB)
        }
        .width('100%')

        Row({ space: 12 }) {
          DeviceCard({
            devName: this.devName[0], power: this.devOn[0], valueText: this.devVal[0], level: this.devLv[0],
            onToggle: (on: boolean) => {
              this.toggleDevice(0, on);
            }
          })
          DeviceCard({
            devName: this.devName[1], power: this.devOn[1], valueText: this.devVal[1], level: this.devLv[1],
            onToggle: (on: boolean) => {
              this.toggleDevice(1, on);
            }
          })
        }
        .width('100%')

        Row({ space: 12 }) {
          DeviceCard({
            devName: this.devName[2], power: this.devOn[2], valueText: this.devVal[2], level: this.devLv[2],
            onToggle: (on: boolean) => {
              this.toggleDevice(2, on);
            }
          })
          DeviceCard({
            devName: this.devName[3], power: this.devOn[3], valueText: this.devVal[3], level: this.devLv[3],
            onToggle: (on: boolean) => {
              this.toggleDevice(3, on);
            }
          })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 28 })
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
  }

  @Builder
  rulesView() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Column({ space: 2 }) {
            Text('规则库')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(C_TITLE)
            Text('优先级数字越大越先执行，冲突时高优先级生效')
              .fontSize(10)
              .fontColor(C_SUB)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button('+ 新建规则')
            .fontSize(13)
            .height(36)
            .fontColor('#FFFFFF')
            .backgroundColor(C_PRIMARY)
            .borderRadius(18)
            .onClick(() => {
              this.openEditor();
            })
        }
        .width('100%')

        ForEach(this.data.rules, (r: Rule) => {
          this.ruleCard(r)
        }, (r: Rule) => r.id.toString() + '-' + r.enabled.toString() + '-' + this.rev.toString())
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 28 })
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
  }

  @Builder
  ruleCard(r: Rule) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(r.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(r.enabled ? C_TITLE : '#A6ACBF')
          .layoutWeight(1)

        Text('P' + r.priority)
          .fontSize(10)
          .fontColor('#FFFFFF')
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(9)
          .backgroundColor(r.priority >= 8 ? '#EF4444' : (r.priority >= 5 ? C_PRIMARY : '#94A3B8'))

        Toggle({ type: ToggleType.Switch, isOn: r.enabled })
          .selectedColor(C_PRIMARY)
          .onChange((on: boolean) => {
            this.toggleRule(r.id, on);
          })
      }
      .width('100%')

      Row({ space: 6 }) {
        Text(r.conds.length > 1 ? '双条件' : '单条件')
          .fontSize(9)
          .fontColor(C_PRIMARY)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor('#EAEDFF')
        Text(ruleCondText(r))
          .fontSize(12)
          .fontColor(C_SUB)
          .layoutWeight(1)
      }

      Text(actionText(r.action))
        .fontSize(12)
        .fontColor('#3A47C4')

      Row({ space: 16 }) {
        Text('编辑')
          .fontSize(12)
          .fontColor(C_PRIMARY)
          .onClick(() => {
            this.openEditor(r);
          })
        Text('删除')
          .fontSize(12)
          .fontColor('#EF4444')
          .onClick(() => {
            this.deleteRule(r.id);
          })
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(16)
    .backgroundColor(C_CARD)
    .opacity(r.enabled ? 1 : 0.65)
  }

  @Builder
  envView() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 4 }) {
          Text('Mock 环境发生器')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(C_TITLE)
          Text('拖动滑块改变模拟传感器读数，不连接真实硬件')
            .fontSize(11)
            .fontColor(C_SUB)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)

        EnvSlider({
          name: '温度', value: this.sTemp, unit: '℃', maxValue: 45, color: '#FF7A45',
          onValue: (v: number) => {
            this.setEnvValue(Metric.TEMP, v);
          }
        })
        EnvSlider({
          name: '湿度', value: this.sHum, unit: '%', maxValue: 100, color: '#13A8A8',
          onValue: (v: number) => {
            this.setEnvValue(Metric.HUMIDITY, v);
          }
        })
        EnvSlider({
          name: '光照', value: this.sLight, unit: 'lux', maxValue: 2000, color: '#F2B600',
          onValue: (v: number) => {
            this.setEnvValue(Metric.LIGHT, v);
          }
        })

        Column({ space: 10 }) {
          Text('场景预设')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(C_TITLE)
          ForEach(this.scenes, (s: SceneDef) => {
            Row() {
              Column({ space: 2 }) {
                Text(s.name)
                  .fontSize(13)
                  .fontColor(C_TITLE)
                Text(s.desc)
                  .fontSize(10)
                  .fontColor(C_SUB)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text('一键演练')
                .fontSize(11)
                .fontColor(C_PRIMARY)
            }
            .width('100%')
            .padding(10)
            .borderRadius(12)
            .backgroundColor('#F7F8FD')
            .onClick(() => {
              this.applyScene(s);
            })
          }, (s: SceneDef) => 'env' + s.id.toString())
        }
        .width('100%')
        .padding(16)
        .borderRadius(16)
        .backgroundColor(C_CARD)
        .alignItems(HorizontalAlign.Start)

        Button('应用环境并执行联动')
          .width('100%')
          .height(44)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor(C_PRIMARY)
          .borderRadius(12)
          .onClick(() => {
            this.runEngine('手动调节');
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 28 })
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
  }

  @Builder
  logView() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Column({ space: 2 }) {
            Text('执行日志')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(C_TITLE)
            Text('记录触发条件、设备变化与执行顺序')
              .fontSize(10)
              .fontColor(C_SUB)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Text('清空')
            .fontSize(12)
            .fontColor('#EF4444')
            .onClick(() => {
              this.clearLogs();
            })
        }
        .width('100%')

        if (this.data.logs.length === 0) {
          Column({ space: 6 }) {
            Text('还没有演练记录')
              .fontSize(14)
              .fontColor(C_TITLE)
            Text('去「概览」选择场景或「环境」调整数据后执行联动')
              .fontSize(11)
              .fontColor(C_SUB)
          }
          .width('100%')
          .padding(30)
          .borderRadius(16)
          .backgroundColor(C_CARD)
        }

        ForEach(this.data.logs, (l: LogEntry) => {
          this.logCard(l)
        }, (l: LogEntry) => l.id.toString() + '-' + this.rev.toString())
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16, bottom: 28 })
    }
    .scrollBar(BarState.Off)
    .layoutWeight(1)
  }

  @Builder
  logCard(l: LogEntry) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(timeText(l.ts))
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor(C_TITLE)
        Text(l.scene)
          .fontSize(10)
          .fontColor(C_PRIMARY)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor('#EAEDFF')
        Blank()
      }
      .width('100%')

      Text(l.envText)
        .fontSize(10)
        .fontColor(C_SUB)

      Text(l.result)
        .fontSize(11)
        .fontColor('#2F3A8F')

      if (l.steps.length > 0) {
        Column({ space: 4 }) {
          ForEach(l.steps, (s: LogStep) => {
            Text(s.text)
              .fontSize(11)
              .fontColor('#2F3A8F')
              .width('100%')
          }, (s: LogStep) => l.id.toString() + '-' + s.order.toString())
        }
        .width('100%')
        .padding(10)
        .borderRadius(10)
        .backgroundColor('#F5F6FE')
      }

      if (l.conflicts.length > 0) {
        Column({ space: 4 }) {
          ForEach(l.conflicts, (c: string, i: number) => {
            Text(c)
              .fontSize(10)
              .fontColor(C_WARN)
              .width('100%')
          }, (c: string, i: number) => l.id.toString() + 'c' + i.toString())
        }
        .width('100%')
        .padding(10)
        .borderRadius(10)
        .backgroundColor('#FFF7EC')
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(16)
    .backgroundColor(C_CARD)
  }

  @Builder
  editorOverlay() {
    Column() {
      Row() {
        Text(this.draftId >= 0 ? '编辑规则' : '新建规则')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(C_TITLE)
        Blank()
        Text('取消')
          .fontSize(13)
          .fontColor(C_SUB)
          .onClick(() => {
            this.showEditor = false;
          })
      }
      .width('100%')

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 8 }) {
            Text('规则名称')
              .fontSize(12)
              .fontColor(C_SUB)
            TextInput({ text: this.draftName, placeholder: '例如：闷热制冷' })
              .height(42)
              .borderRadius(10)
              .backgroundColor('#F4F6FC')
              .onChange((v: string) => {
                this.draftName = v;
              })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 10 }) {
            Text('触发条件 1')
              .fontSize(12)
              .fontColor(C_SUB)
            Row({ space: 6 }) {
              Chip({
                text: '温度', selected: this.dM1 === Metric.TEMP, onTap: () => {
                  this.dM1 = Metric.TEMP;
                  this.dV1 = Math.min(this.dV1, metricMax(Metric.TEMP));
                }
              })
              Chip({
                text: '湿度', selected: this.dM1 === Metric.HUMIDITY, onTap: () => {
                  this.dM1 = Metric.HUMIDITY;
                  this.dV1 = Math.min(this.dV1, 100);
                }
              })
              Chip({
                text: '光照', selected: this.dM1 === Metric.LIGHT, onTap: () => {
                  this.dM1 = Metric.LIGHT;
                }
              })
            }

            Row({ space: 6 }) {
              ForEach(OPS, (o: string) => {
                Chip({
                  text: o, selected: this.dOp1 === o, onTap: () => {
                    this.dOp1 = o;
                  }
                })
              }, (o: string) => 'a' + o)
            }

            Row() {
              Text('阈值 ' + this.dV1 + metricUnit(this.dM1))
                .fontSize(12)
                .fontColor(C_TITLE)
              Blank()
              Text('范围 0 ~ ' + metricMax(this.dM1).toString())
                .fontSize(10)
                .fontColor(C_SUB)
            }
            .width('100%')

            Slider({ value: this.dV1, min: 0, max: metricMax(this.dM1), step: 1 })
              .selectedColor(C_PRIMARY)
              .width('100%')
              .onChange((v: number) => {
                this.dV1 = Math.round(v);
              })
          }
          .width('100%')
          .padding(14)
          .borderRadius(14)
          .backgroundColor('#F8F9FE')
          .alignItems(HorizontalAlign.Start)

          Row() {
            Text('增加第二条件（与条件 1 为“且”关系）')
              .fontSize(12)
              .fontColor(C_TITLE)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.dSecond })
              .selectedColor(C_PRIMARY)
              .onChange((on: boolean) => {
                this.dSecond = on;
              })
          }
          .width('100%')

          if (this.dSecond) {
            Column({ space: 10 }) {
              Text('触发条件 2')
                .fontSize(12)
                .fontColor(C_SUB)
              Row({ space: 6 }) {
                Chip({
                  text: '温度', selected: this.dM2 === Metric.TEMP, onTap: () => {
                    this.dM2 = Metric.TEMP;
                    this.dV2 = Math.min(this.dV2, metricMax(Metric.TEMP));
                  }
                })
                Chip({
                  text: '湿度', selected: this.dM2 === Metric.HUMIDITY, onTap: () => {
                    this.dM2 = Metric.HUMIDITY;
                    this.dV2 = Math.min(this.dV2, 100);
                  }
                })
                Chip({
                  text: '光照', selected: this.dM2 === Metric.LIGHT, onTap: () => {
                    this.dM2 = Metric.LIGHT;
                  }
                })
              }
              Row({ space: 6 }) {
                ForEach(OPS, (o: string) => {
                  Chip({
                    text: o, selected: this.dOp2 === o, onTap: () => {
                      this.dOp2 = o;
                    }
                  })
                }, (o: string) => 'b' + o)
              }
              Text('阈值 ' + this.dV2 + metricUnit(this.dM2))
                .fontSize(12)
                .fontColor(C_TITLE)
              Slider({ value: this.dV2, min: 0, max: metricMax(this.dM2), step: 1 })
                .selectedColor(C_PRIMARY)
                .width('100%')
                .onChange((v: number) => {
                  this.dV2 = Math.round(v);
                })
            }
            .width('100%')
            .padding(14)
            .borderRadius(14)
            .backgroundColor('#F8F9FE')
            .alignItems(HorizontalAlign.Start)
          }

          Column({ space: 10 }) {
            Text('执行动作')
              .fontSize(12)
              .fontColor(C_SUB)
            Row({ space: 6 }) {
              Chip({
                text: '主灯', selected: this.dKind === DeviceKind.LIGHT, onTap: () => {
                  this.dKind = DeviceKind.LIGHT;
                }
              })
              Chip({
                text: '风扇', selected: this.dKind === DeviceKind.FAN, onTap: () => {
                  this.dKind = DeviceKind.FAN;
                }
              })
              Chip({
                text: '空调', selected: this.dKind === DeviceKind.AC, onTap: () => {
                  this.dKind = DeviceKind.AC;
                }
              })
              Chip({
                text: '窗帘', selected: this.dKind === DeviceKind.CURTAIN, onTap: () => {
                  this.dKind = DeviceKind.CURTAIN;
                }
              })
            }

            Row() {
              Text(this.dPower ? '动作：开启' : '动作：关闭')
                .fontSize(12)
                .fontColor(C_TITLE)
              Blank()
              Toggle({ type: ToggleType.Switch, isOn: this.dPower })
                .selectedColor(C_PRIMARY)
                .onChange((on: boolean) => {
                  this.dPower = on;
                })
            }
            .width('100%')

            if (this.dPower) {
              Text('档位 / 数值：' + this.dLevel)
                .fontSize(12)
                .fontColor(C_TITLE)
              Slider({ value: this.dLevel, min: 0, max: 100, step: 1 })
                .selectedColor(C_PRIMARY)
                .width('100%')
                .onChange((v: number) => {
                  this.dLevel = Math.round(v);
                })
            }

            Text('优先级：P' + this.dPriority + '（1-10，越大越先执行）')
              .fontSize(12)
              .fontColor(C_TITLE)
            Slider({ value: this.dPriority, min: 1, max: 10, step: 1 })
              .selectedColor('#EF4444')
              .width('100%')
              .onChange((v: number) => {
                this.dPriority = Math.round(v);
              })
          }
          .width('100%')
          .padding(14)
          .borderRadius(14)
          .backgroundColor('#F8F9FE')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ top: 14, bottom: 14 })
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)

      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontColor(C_TITLE)
          .backgroundColor('#EFF1F8')
          .borderRadius(12)
          .onClick(() => {
            this.showEditor = false;
          })
        Button(this.draftId >= 0 ? '保存修改' : '创建规则')
          .layoutWeight(1)
          .height(44)
          .fontSize(15)
          .fontColor('#FFFFFF')
          .backgroundColor(C_PRIMARY)
          .borderRadius(12)
          .onClick(() => {
            this.confirmEditor();
          })
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .height('76%')
    .padding({ left: 18, right: 18, top: 18, bottom: 18 })
    .backgroundColor('#FFFFFF')
    .borderRadius({ topLeft: 26, topRight: 26 })
    .shadow({ radius: 24, color: '#22000000', offsetY: -6 })
    .position({ x: 0, y: '20%' })
  }
}
