import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { AppData } from '../model/Types';
import { buildDefaultData } from './SeedData';

const STORE_NAME: string = 'dormlink_store';
const KEY_DATA: string = 'dormlink_data';

/**
 * 数据仓库：使用 Preferences 持久化整包业务数据（设备、规则、日志、环境）。
 * 关闭进程后重新启动仍可恢复。
 */
export class RuleStore {
  private static prefs: preferences.Preferences | undefined = undefined;

  public static init(ctx: common.UIAbilityContext): void {
    if (RuleStore.prefs === undefined) {
      RuleStore.prefs = preferences.getPreferencesSync(ctx, { name: STORE_NAME });
    }
  }

  public static load(): AppData {
    if (RuleStore.prefs === undefined) {
      return buildDefaultData();
    }
    const raw: string = RuleStore.prefs.getSync(KEY_DATA, '') as string;
    if (raw.length === 0) {
      const seed: AppData = buildDefaultData();
      RuleStore.save(seed);
      return seed;
    }
    try {
      const parsed: AppData = JSON.parse(raw) as AppData;
      if (parsed.rules === undefined || parsed.devices === undefined) {
        return buildDefaultData();
      }
      return parsed;
    } catch (err) {
      return buildDefaultData();
    }
  }

  public static save(data: AppData): void {
    if (RuleStore.prefs === undefined) {
      return;
    }
    RuleStore.prefs.putSync(KEY_DATA, JSON.stringify(data));
    RuleStore.prefs.flush();
  }

  /** 清空持久化数据，回到出厂状态（设置页使用） */
  public static reset(): AppData {
    const seed: AppData = buildDefaultData();
    RuleStore.save(seed);
    return seed;
  }
}
