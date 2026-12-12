import { hilog } from '@kit.PerformanceAnalysisKit'
import { SJLogInfo } from 'sijia_base_kit/src/main/ets/components/plugin/log/bridge/SJLogInfo'
import { SJLogBridge, SJLogDelegate } from 'sijia_base_kit/src/main/ets/components/plugin/log/bridge/SJLogBridge'
import {
  SJInvokeChannelRegistrar
} from 'sijia_invoke/src/main/ets/components/plugin/invoke_channel/SJInvokeChannelRegistrar'
import {
  SJMethodChannelRegistrar
} from 'sijia_invoke/src/main/ets/components/plugin/method_channel/SJMethodChannelRegistrar'
import {
  SJMethodChannelTestHandler
} from 'sijia_invoke/src/main/ets/components/plugin/method_channel/test_handler/SJMethodChannelTestHandler'
import {
  SJInvokeChannelTestHandler
} from 'sijia_invoke/src/main/ets/components/plugin/invoke_channel/test_handler/SJInvokeChannelTestHandler'
import SJInvokePlugin from 'sijia_invoke'
import { Any, FlutterEngine } from '@ohos/flutter_ohos'
import { SJLogUtils } from 'sijia_base_kit/src/main/ets/components/plugin/log/SJLogUtils'


const TAG: string = 'FlutterPluginSetup'

export class FlutterPluginSetup {
  /** 初始化 **/
  static setup(engine: FlutterEngine): void {
    FlutterPluginSetup.setupLog()
    FlutterPluginSetup.setupMethodChannel(engine)
    FlutterPluginSetup.setupInvokeChannel()

    // 延迟3秒，调用Flutter方法
    const target = new WeakRef(engine)
    setTimeout(() => {
      const engine = target.deref()
      if (engine === undefined) {
        return
      }
      const argumentsMap = new Map<Object, Object>([['caseId', 'ohos.delayed.sum'], ['a', 20], ['b', 22]])
      SJInvokePlugin.invokeFlutterEngine(engine, 'TestDartMethodHandler', 'sum', argumentsMap, {
        success: (result: Any) => {
          SJLogUtils.i(`invokeFlutterEngine(), result=${result}`, null, TAG)
        },
        error: (code: string, message: string, details: Any) => {
          SJLogUtils.e(`invokeFlutterEngine(), code=${code}, message=${message}`, null, TAG)
        },
        notImplemented: () => {
          SJLogUtils.e('invokeFlutterEngine(), notImplemented', null, TAG)
        }
      })
    }, 3000)
  }

  /** 日志 & 埋点 **/
  static setupLog(): void {
    SJLogBridge.delegate = new FlutterLogDelegate()
  }

  /** Method调用 **/
  static setupMethodChannel(engine: FlutterEngine): void {
    SJMethodChannelRegistrar.addMethodChannelForEngine(engine, new SJMethodChannelTestHandler(engine))
  }

  /** FFI调用 **/
  static setupInvokeChannel(): void {
    SJInvokeChannelRegistrar.addInvokeChannel(new SJInvokeChannelTestHandler())
  }
}

class FlutterLogDelegate implements SJLogDelegate {
  /**
   * Flutter 日志
   */
  log(logInfo: SJLogInfo): void {
    if (logInfo.level === 0) {
      hilog.debug(0x0000, TAG, 'log() %{public}s', logInfo.toString())
    } else if (logInfo.level === 1) {
      hilog.info(0x0000, TAG, 'log() %{public}s', logInfo.toString())
    } else if (logInfo.level === 2) {
      hilog.error(0x0000, TAG, 'log() %{public}s', logInfo.toString())
    } else {
      hilog.error(0x0000, TAG, 'log() level=%{public}s', logInfo.level.toString())
    }
  }

  /**
   * Flutter 埋点
   */
  ut(event: string, extra: Map<Object, Object> | null, config: Map<Object, Object> | null): void {
    hilog.info(0x0000, TAG, 'ut() %{public}s', event + ', ' + extra + ', ' + config)
  }
}
