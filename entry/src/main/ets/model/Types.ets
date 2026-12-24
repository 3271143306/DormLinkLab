/**
 * 领域模型定义：环境指标、设备、规则、日志
 */
export enum Metric {
  TEMP = 'TEMP',
  HUMIDITY = 'HUMIDITY',
  LIGHT = 'LIGHT'
}

export enum DeviceKind {
  LIGHT = 'LIGHT',
  FAN = 'FAN',
  AC = 'AC',
  CURTAIN = 'CURTAIN'
}

/** 单个触发条件 */
export interface Cond {
  metric: Metric;
  op: string; // > >= < <=
  value: number;
}

/** 规则命中后对某个设备的下发动作 */
export interface RuleAction {
  kind: DeviceKind;
  power: boolean;
  level: number;
}

/** 一条联动规则 */
export interface Rule {
  id: number;
  name: string;
  conds: Cond[];
  action: RuleAction;
  priority: number;
  enabled: boolean;
}

/** 设备当前状态 */
export interface Device {
  kind: DeviceKind;
  power: boolean;
  level: number;
}

/** Mock 环境数据：温度、湿度、光照 */
export interface Env {
  temp: number;
  humidity: number;
  light: number;
}

/** 环境场景预设 */
export interface SceneDef {
  id: number;
  name: string;
  desc: string;
  env: Env;
}

/** 一次演练中的单步执行记录 */
export interface LogStep {
  order: number;
  ruleId: number;
  ruleName: string;
  text: string;
}

/** 一次引擎执行的完整日志 */
export interface LogEntry {
  id: number;
  ts: number;
  scene: string;
  envText: string;
  steps: LogStep[];
  conflicts: string[];
  result: string;
}

/** 持久化的整包数据 */
export interface AppData {
  devices: Device[];
  rules: Rule[];
  logs: LogEntry[];
  env: Env;
}

export function metricLabel(m: Metric): string {
  if (m === Metric.TEMP) {
    return '温度';
  }
  if (m === Metric.HUMIDITY) {
    return '湿度';
  }
  return '光照';
}

export function metricUnit(m: Metric): string {
  if (m === Metric.TEMP) {
    return '℃';
  }
  if (m === Metric.HUMIDITY) {
    return '%';
  }
  return 'lux';
}

export function deviceLabel(k: DeviceKind): string {
  if (k === DeviceKind.LIGHT) {
    return '主灯';
  }
  if (k === DeviceKind.FAN) {
    return '风扇';
  }
  if (k === DeviceKind.AC) {
    return '空调';
  }
  return '窗帘';
}

/** 设备档位/数值的展示文本 */
export function deviceValueText(d: Device): string {
  if (!d.power) {
    return '关闭';
  }
  if (d.kind === DeviceKind.LIGHT) {
    return '亮度 ' + d.level + '%';
  }
  if (d.kind === DeviceKind.FAN) {
    return d.level + ' 档';
  }
  if (d.kind === DeviceKind.AC) {
    return '制冷 ' + d.level + '℃';
  }
  return '开合 ' + d.level + '%';
}

/** 动作的展示文本 */
export function actionText(a: RuleAction): string {
  const name: string = deviceLabel(a.kind);
  if (!a.power) {
    return name + ' → 关闭';
  }
  if (a.kind === DeviceKind.LIGHT) {
    return name + ' → 开启，亮度 ' + a.level + '%';
  }
  if (a.kind === DeviceKind.FAN) {
    return name + ' → 开启，' + a.level + ' 档';
  }
  if (a.kind === DeviceKind.AC) {
    return name + ' → 开启，制冷 ' + a.level + '℃';
  }
  return name + ' → 开合 ' + a.level + '%';
}

/** 条件的展示文本 */
export function condText(c: Cond): string {
  return metricLabel(c.metric) + ' ' + c.op + ' ' + c.value + metricUnit(c.metric);
}

export function ruleCondText(r: Rule): string {
  if (r.conds.length === 0) {
    return '无条件';
  }
  if (r.conds.length === 1) {
    return condText(r.conds[0]);
  }
  return condText(r.conds[0]) + ' 且 ' + condText(r.conds[1]);
}

export function timeText(ts: number): string {
  const d: Date = new Date(ts);
  const hh: string = d.getHours().toString().padStart(2, '0');
  const mm: string = d.getMinutes().toString().padStart(2, '0');
  const ss: string = d.getSeconds().toString().padStart(2, '0');
  return hh + ':' + mm + ':' + ss;
}

export function envText(e: Env): string {
  return '温度 ' + e.temp + '℃ / 湿度 ' + e.humidity + '% / 光照 ' + e.light + 'lux';
}
