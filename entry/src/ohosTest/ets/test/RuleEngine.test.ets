import { describe, expect, it } from '@ohos/hypium';
import { Cond, Device, DeviceKind, Env, Metric, Rule, RuleAction } from '../../../main/ets/model/Types';
import { applyActions, RuleEngine } from '../../../main/ets/service/RuleEngine';

function cond(metric: Metric, op: string, value: number): Cond {
  const c: Cond = { metric: metric, op: op, value: value };
  return c;
}

function rule(id: number, name: string, conds: Cond[], kind: DeviceKind, power: boolean, level: number,
  priority: number, enabled: boolean): Rule {
  const r: Rule = {
    id: id, name: name, conds: conds, priority: priority, enabled: enabled,
    action: { kind: kind, power: power, level: level }
  };
  return r;
}

function env(t: number, h: number, l: number): Env {
  const e: Env = { temp: t, humidity: h, light: l };
  return e;
}

export default function ruleEngineTest() {
  describe('RuleEngineTest', () => {

    // T01 正常：单条件命中
    it('T01_singleCondHit', 0, () => {
      const r: Rule = rule(1, '夜间补光', [cond(Metric.LIGHT, '<', 200)], DeviceKind.LIGHT, true, 70, 6, true);
      expect(RuleEngine.matchRule(r, env(26, 55, 150))).assertTrue();
    });

    // T02 正常：双条件同时满足
    it('T02_twoCondsHit', 0, () => {
      const r: Rule = rule(3, '闷热制冷',
        [cond(Metric.TEMP, '>', 28), cond(Metric.HUMIDITY, '>', 60)], DeviceKind.AC, true, 24, 8, true);
      expect(RuleEngine.matchRule(r, env(33, 70, 900))).assertTrue();
    });

    // T03 正常：场景执行统计动作与冲突
    it('T03_sceneRun', 0, () => {
      const rules: Rule[] = [
        rule(5, '强光遮阳', [cond(Metric.LIGHT, '>', 600)], DeviceKind.CURTAIN, true, 30, 9, true),
        rule(6, '潮湿关窗', [cond(Metric.HUMIDITY, '>', 75)], DeviceKind.CURTAIN, false, 0, 4, true)
      ];
      const res = RuleEngine.run(rules, env(22, 85, 900), '阴雨潮湿', 1700000000000, 1);
      expect(res.log.steps.length).assertEqual(1);
      expect(res.log.conflicts.length).assertEqual(1);
    });

    // T04 边界：阈值相等，> 不成立、>= 成立
    it('T04_boundaryEqual', 0, () => {
      const gt: Rule = rule(2, 'gt', [cond(Metric.TEMP, '>', 28)], DeviceKind.FAN, true, 1, 5, true);
      const ge: Rule = rule(3, 'ge', [cond(Metric.TEMP, '>=', 28)], DeviceKind.FAN, true, 2, 5, true);
      expect(RuleEngine.matchRule(gt, env(28, 50, 100))).assertFalse();
      expect(RuleEngine.matchRule(ge, env(28, 50, 100))).assertTrue();
    });

    // T05 边界：同优先级按 id 升序，先者生效
    it('T05_samePriorityOrder', 0, () => {
      const rules: Rule[] = [
        rule(9, 'later', [cond(Metric.TEMP, '>', 20)], DeviceKind.LIGHT, false, 0, 6, true),
        rule(4, 'earlier', [cond(Metric.TEMP, '>', 20)], DeviceKind.LIGHT, true, 70, 6, true)
      ];
      const res = RuleEngine.run(rules, env(30, 50, 300), '手动演练', 1700000000001, 1);
      expect(res.log.steps[0].ruleId).assertEqual(4);
      expect(res.actions.length).assertEqual(1);
    });

    // T06 边界：日志超 40 条只保留最新 40 条（页面层策略，此处校验步数上界）
    it('T06_logOrderBoundary', 0, () => {
      const rules: Rule[] = [
        rule(1, 'a', [cond(Metric.TEMP, '>', 10)], DeviceKind.FAN, true, 1, 3, true),
        rule(2, 'b', [cond(Metric.TEMP, '>', 10)], DeviceKind.AC, true, 2, 2, true)
      ];
      const res = RuleEngine.run(rules, env(20, 40, 100), '手动演练', 1700000000002, 1);
      expect(res.log.steps.length).assertEqual(2);
      expect(res.log.steps[0].order).assertEqual(1);
      expect(res.log.steps[1].order).assertEqual(2);
    });

    // T07 异常：空规则集不崩溃
    it('T07_emptyRules', 0, () => {
      const res = RuleEngine.run([], env(30, 60, 500), '手动演练', 1700000000003, 1);
      expect(res.log.steps.length).assertEqual(0);
      expect(res.actions.length).assertEqual(0);
      expect(res.log.result.indexOf('没有规则命中')).assertLarger(-1);
    });

    // T08 异常：停用规则不参与判定
    it('T08_disabledRule', 0, () => {
      const r: Rule = rule(1, 'off', [cond(Metric.LIGHT, '<', 200)], DeviceKind.LIGHT, true, 70, 6, false);
      expect(RuleEngine.matchRule(r, env(20, 50, 10))).assertFalse();
    });

    // T09 异常：主灯冲突，高优先级生效，低优先级记入 conflicts
    it('T09_conflictPriority', 0, () => {
      const rules: Rule[] = [
        rule(1, '夜间补光', [cond(Metric.LIGHT, '<', 200)], DeviceKind.LIGHT, true, 70, 6, true),
        rule(2, '深夜熄灯', [cond(Metric.LIGHT, '<', 60), cond(Metric.TEMP, '<', 20)],
          DeviceKind.LIGHT, false, 0, 10, true)
      ];
      const res = RuleEngine.run(rules, env(18, 45, 30), '夜间安静', 1700000000004, 1);
      expect(res.actions.length).assertEqual(1);
      expect(res.actions[0].power).assertFalse();
      expect(res.log.conflicts.length).assertEqual(1);
      expect(res.log.conflicts[0].indexOf('夜间补光')).assertLarger(-1);
    });

    // T10 异常：空条件数组视为不命中
    it('T10_emptyConds', 0, () => {
      const r: Rule = rule(1, 'empty', [], DeviceKind.FAN, true, 1, 5, true);
      expect(RuleEngine.matchRule(r, env(30, 60, 500))).assertFalse();
    });

    // 附加：applyActions 生成新设备数组且不修改原数组
    it('T11_applyActionsImmutable', 0, () => {
      const devices: Device[] = [{ kind: DeviceKind.LIGHT, power: false, level: 60 }, { kind: DeviceKind.FAN, power: false, level: 1 }] as Device[];
      const acts: RuleAction[] = [{ kind: DeviceKind.LIGHT, power: true, level: 70 }] as RuleAction[];
      const next: Device[] = applyActions(devices, acts);
      expect(next[0].power).assertTrue();
      expect(devices[0].power).assertFalse();
    });
  });
}

