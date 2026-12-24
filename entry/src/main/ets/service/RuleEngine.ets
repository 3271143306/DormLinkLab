import { Cond, Device, DeviceKind, Env, LogEntry, LogStep, Metric, Rule, RuleAction, actionText, deviceLabel, envText } from '../model/Types';

/** 一次引擎执行的输出 */
export interface EngineResult {
  log: LogEntry;
  /** 需要写回设备的最终动作 */
  actions: RuleAction[];
}

/**
 * 规则引擎：纯函数实现，便于单元测试。
 * 规则按优先级从高到低评估；同一设备被多条规则命中时高优先级生效，低优先级记入冲突说明。
 */
export class RuleEngine {
  public static evalCond(c: Cond, env: Env): boolean {
    let actual: number = env.temp;
    if (c.metric === Metric.HUMIDITY) {
      actual = env.humidity;
    } else if (c.metric === Metric.LIGHT) {
      actual = env.light;
    }
    if (c.op === '>') {
      return actual > c.value;
    }
    if (c.op === '>=') {
      return actual >= c.value;
    }
    if (c.op === '<') {
      return actual < c.value;
    }
    return actual <= c.value;
  }

  /** 规则内多个条件为“且”关系：全部满足才命中 */
  public static matchRule(r: Rule, env: Env): boolean {
    if (!r.enabled || r.conds.length === 0) {
      return false;
    }
    for (let i = 0; i < r.conds.length; i++) {
      if (!RuleEngine.evalCond(r.conds[i], env)) {
        return false;
      }
    }
    return true;
  }

  /** 优先级高的在前，同优先级按 id 小的在前 */
  public static sortRules(rules: Rule[]): Rule[] {
    const list: Rule[] = rules.slice(0);
    list.sort((a: Rule, b: Rule): number => {
      if (a.priority !== b.priority) {
        return b.priority - a.priority;
      }
      return a.id - b.id;
    });
    return list;
  }

  /**
   * 执行一次联动：输出含执行顺序的日志与最终设备动作。
   * @param nowTs 时间戳，测试时可注入固定值
   */
  public static run(rules: Rule[], env: Env, scene: string, nowTs: number, logId: number): EngineResult {
    const sorted: Rule[] = RuleEngine.sortRules(rules);
    const steps: LogStep[] = [];
    const conflicts: string[] = [];
    const actions: RuleAction[] = [];
    const owner: Map<DeviceKind, Rule> = new Map<DeviceKind, Rule>();

    for (let i = 0; i < sorted.length; i++) {
      const r: Rule = sorted[i];
      if (!RuleEngine.matchRule(r, env)) {
        continue;
      }
      const prev: Rule | undefined = owner.get(r.action.kind);
      const devName: string = deviceLabel(r.action.kind);
      if (prev !== undefined && prev.priority >= r.priority) {
        conflicts.push('冲突：' + devName + ' 由「' + prev.name + '」(P' + prev.priority + ') 先占用，本次跳过「' + r.name +
        '」(P' + r.priority + ')');
        continue;
      }
      if (prev !== undefined) {
        // 更高优先级覆盖低优先级动作
        for (let k = 0; k < actions.length; k++) {
          if (actions[k].kind === r.action.kind) {
            actions.splice(k, 1);
            break;
          }
        }
        conflicts.push('冲突：' + devName + ' 的动作由「' + prev.name + '」(P' + prev.priority + ') 改判为更高优先级的「' + r.name +
        '」(P' + r.priority + ')');
      }
      owner.set(r.action.kind, r);
      actions.push(r.action);
      steps.push({
        order: steps.length + 1,
        ruleId: r.id,
        ruleName: r.name,
        text: '第' + (steps.length + 1) + '步 · P' + r.priority + ' 「' + r.name + '」命中 → ' + actionText(r.action)
      });
    }

    const result: string = steps.length === 0 ? '没有规则命中，设备保持原状' :
    ('共执行 ' + steps.length + ' 个动作' + (conflicts.length > 0 ? '，处理 ' + conflicts.length + ' 处冲突' : ''));

    return {
      log: {
        id: logId,
        ts: nowTs,
        scene: scene,
        envText: envText(env),
        steps: steps,
        conflicts: conflicts,
        result: result
      },
      actions: actions
    };
  }
}

/** 把动作写回设备列表，返回新数组（不可变风格，便于触发 UI 刷新） */
export function applyActions(devices: Device[], actions: RuleAction[]): Device[] {
  const next: Device[] = devices.map((d: Device): Device => {
    return { kind: d.kind, power: d.power, level: d.level } as Device;
  });
  for (let i = 0; i < actions.length; i++) {
    const a: RuleAction = actions[i];
    for (let j = 0; j < next.length; j++) {
      if (next[j].kind === a.kind) {
        next[j] = { kind: a.kind, power: a.power, level: a.level } as Device;
      }
    }
  }
  return next;
}
