import { Log } from '@ohos/flutter_ohos'
import { SJInvokeChannel } from './SJInvokeChannel'

export { SJInvokeChannel } from './SJInvokeChannel'

const TAG: string = 'SJInvokeChannelRegistrar'

/**
 * A manager for named channels for communicating with Flutter.
 */
export class SJInvokeChannelRegistrar {
  private static mChannelHandlerMap: Map<string, SJInvokeChannel> = new Map<string, SJInvokeChannel>()

  private constructor() {
    throw new Error('SJMethodChannelRegistrar is 单例！')
  }

  static addInvokeChannel(handler: SJInvokeChannel): void {
    if (handler === null || handler === undefined) {
      return
    }
    if (handler.getChannelName() === '') {
      return
    }
    SJInvokeChannelRegistrar.mChannelHandlerMap.set(handler.getChannelName(), handler)
  }

  static onMethodCall(channel: string, method: string, args: Map<Object, Object>): Map<Object, Object> {
    Log.d(TAG, 'onMethodCall(), channel=%{public}s, method=%{public}s', channel, method)

    // 获取处理程序
    const handler = SJInvokeChannelRegistrar.mChannelHandlerMap.get(channel)
    if (handler === null || handler === undefined) {
      Log.e(TAG, `onMethodCall(), handler(${channel}) is null`)
      return SJInvokeChannelRegistrar.onError(-1, `onMethodCall(), handler(${channel}) is null`)
    }

    // 调用默认方法
    try {
      return handler!.onMethodCall(method, args)
    } catch (e) {
      return SJInvokeChannelRegistrar.onError(-1, `onMethodCall(), exception=${e}`)
    }
  }

  static onError(code: number, error: string): Map<Object, Object> {
    let result: Map<Object, Object> = new Map<Object, Object>()
    result.set('code', code)
    result.set('error', error)
    return result
  }
}
