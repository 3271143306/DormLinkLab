import { emitter } from '@kit.BasicServicesKit';

/** 规则执行事件：一次演练完成后广播给订阅方（页头提示、日志页刷新） */
export const EVENT_RULE_RUN: string = 'dormlink_rule_run';

export interface RuleRunEvent {
  logId: number;
  scene: string;
  actionCount: number;
  conflictCount: number;
}

/**
 * 应用内事件总线（基于 @kit.BasicServicesKit 的 emitter）。
 * publish 时把本次事件快照存到 lastEvent，订阅方在回调中读取该快照，
 * 避免依赖 emitter 中 Record 载荷的类型约束。
 */
export class LinkEventBus {
  private static lastEvent: RuleRunEvent | undefined = undefined;
  private static handler: ((e: RuleRunEvent) => void) | undefined = undefined;

  public static publish(e: RuleRunEvent): void {
    LinkEventBus.lastEvent = e;
    if (LinkEventBus.handler !== undefined) {
      LinkEventBus.handler(e);
    }
    emitter.emit(EVENT_RULE_RUN);
  }

  public static subscribe(cb: (e: RuleRunEvent) => void): void {
    LinkEventBus.handler = cb;
    emitter.on(EVENT_RULE_RUN, () => {
      const snap: RuleRunEvent | undefined = LinkEventBus.lastEvent;
      if (snap !== undefined) {
        cb(snap);
      }
    });
  }

  public static unsubscribe(): void {
    LinkEventBus.handler = undefined;
    emitter.off(EVENT_RULE_RUN);
  }
}
