import { AppData, Cond, Device, DeviceKind, Env, Metric, Rule, RuleAction, SceneDef } from '../model/Types';

function cond(m: Metric, op: string, v: number): Cond {
  const c: Cond = { metric: m, op: op, value: v };
  return c;
}

function act(k: DeviceKind, power: boolean, level: number): RuleAction {
  const a: RuleAction = { kind: k, power: power, level: level };
  return a;
}

function rule(id: number, name: string, conds: Cond[], action: RuleAction, priority: number): Rule {
  const r: Rule = { id: id, name: name, conds: conds, action: action, priority: priority, enabled: true };
  return r;
}

function env(t: number, h: number, l: number): Env {
  const e: Env = { temp: t, humidity: h, light: l };
  return e;
}

/** 内置 Mock 场景：至少两组，用于环境演练 */
export function buildScenes(): SceneDef[] {
  const s1: SceneDef = { id: 1, name: '夜间安静', desc: '熄灯后光线很暗，温度偏低', env: env(18, 45, 30) };
  const s2: SceneDef = { id: 2, name: '午间高温', desc: '午后阳光直射，闷热潮湿', env: env(33, 70, 900) };
  const s3: SceneDef = { id: 3, name: '阴雨潮湿', desc: '连续降雨，湿度偏高、光线昏暗', env: env(22, 85, 120) };
  return [s1, s2, s3];
}

/** 初始设备状态 */
export function buildDevices(): Device[] {
  const list: Device[] = [];
  list.push({ kind: DeviceKind.LIGHT, power: false, level: 60 } as Device);
  list.push({ kind: DeviceKind.FAN, power: false, level: 1 } as Device);
  list.push({ kind: DeviceKind.AC, power: false, level: 26 } as Device);
  list.push({ kind: DeviceKind.CURTAIN, power: true, level: 80 } as Device);
  return list;
}

/** 预置 6 条规则：2 条由两个条件共同决定，且主灯、窗帘存在潜在冲突 */
export function buildRules(): Rule[] {
  const rules: Rule[] = [];
  rules.push(rule(1, '夜间补光', [cond(Metric.LIGHT, '<', 200)], act(DeviceKind.LIGHT, true, 70), 6));
  rules.push(rule(2, '深夜熄灯', [cond(Metric.LIGHT, '<', 60), cond(Metric.TEMP, '<', 20)], act(DeviceKind.LIGHT, false, 0), 10));
  rules.push(rule(3, '闷热制冷', [cond(Metric.TEMP, '>', 28), cond(Metric.HUMIDITY, '>', 60)], act(DeviceKind.AC, true, 24), 8));
  rules.push(rule(4, '高温强风', [cond(Metric.TEMP, '>=', 30)], act(DeviceKind.FAN, true, 3), 5));
  rules.push(rule(5, '强光遮阳', [cond(Metric.LIGHT, '>', 600)], act(DeviceKind.CURTAIN, true, 30), 9));
  rules.push(rule(6, '潮湿关窗', [cond(Metric.HUMIDITY, '>', 75)], act(DeviceKind.CURTAIN, false, 0), 4));
  return rules;
}

/** 首次启动时的完整数据 */
export function buildDefaultData(): AppData {
  const data: AppData = {
    devices: buildDevices(),
    rules: buildRules(),
    logs: [],
    env: env(30, 66, 250)
  };
  return data;
}
