import { Any, FlutterEngine, FlutterException, Log, MethodResult, StandardMethodCodec } from '@ohos/flutter_ohos'
import { SJMethodChannel } from './SJMethodChannel'

export { SJMethodChannel } from './SJMethodChannel'

const TAG: string = 'SJMethodChannelRegistrar'

// Manager
export class SJMethodChannelRegistrar {
  private static mChannelHandlerMap: Map<string, SJMethodChannel> = new Map<string, SJMethodChannel>()
  private static mEngineChannelHandlerMaps: WeakMap<FlutterEngine, Map<string, SJMethodChannel>> = new WeakMap()

  private constructor() {
    throw new Error('SJMethodChannelRegistrar is 单例！')
  }

  static addMethodChannel(handler: SJMethodChannel): void {
    if (handler === null || handler === undefined) {
      return
    }
    if (handler.getChannelName() === '') {
      return
    }
    SJMethodChannelRegistrar.mChannelHandlerMap.set(handler.getChannelName(), handler)
  }

  /** 引擎相关的 handler 按 engine 注册；同名全局 handler 继续作为回退。 */
  static addMethodChannelForEngine(engine: FlutterEngine, handler: SJMethodChannel): void {
    if (engine === null || engine === undefined || handler === null || handler === undefined ||
      handler.getChannelName() === '') {
      return
    }
    let handlers = SJMethodChannelRegistrar.mEngineChannelHandlerMaps.get(engine)
    if (handlers === undefined) {
      handlers = new Map<string, SJMethodChannel>()
      SJMethodChannelRegistrar.mEngineChannelHandlerMaps.set(engine, handlers)
    }
    handlers.set(handler.getChannelName(), handler)
  }

  /** 由插件解绑时清理；WeakMap 不额外延长引擎和 handler 的生命周期。 */
  static removeMethodChannelsForEngine(engine: FlutterEngine): void {
    SJMethodChannelRegistrar.mEngineChannelHandlerMaps.delete(engine)
  }

  static onMethodCall(channel: string, method: string, args: Map<Object, Object>, result: MethodResult,
    engine: FlutterEngine | null = null): void {
    // 获取处理程序
    const handler = (engine === null ? undefined :
      SJMethodChannelRegistrar.mEngineChannelHandlerMaps.get(engine)?.get(channel)) ??
      SJMethodChannelRegistrar.mChannelHandlerMap.get(channel)
    if (handler === null || handler === undefined) {
      Log.e(TAG, `onMethodCall(), handler(${channel}) is null`)
      result.notImplemented()
      return
    }

    // 调用默认方法
    try {
      handler!.onMethodCall(method, args, result)
    } catch (e) {
      if (e instanceof FlutterException) {
        let details: Any = e.details
        // 先校验错误信封；不可编码的详情回退为 null，实际结果只回复一次。
        try {
          StandardMethodCodec.INSTANCE.encodeErrorEnvelope(e.code, e.message, details)
        } catch (_) {
          details = null
        }
        result.error(e.code, e.message, details)
        return
      }
      const message = String(e)
      Log.e(TAG, 'onMethodCall(), exception=' + message)
      const details: Map<Object, Object> = new Map<Object, Object>()
      details.set('channel', channel)
      details.set('method', method)
      result.error('sijia_invoke_handler_error', message, details)
    }
  }

  static onError(code: number, error: string): Map<Object, Object> {
    let result: Map<Object, Object> = new Map<Object, Object>()
    result.set('code', code)
    result.set('error', error)
    return result
  }
}
