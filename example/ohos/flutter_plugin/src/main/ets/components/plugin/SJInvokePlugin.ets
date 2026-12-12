import {
  Any,
  FlutterEngine,
  FlutterException,
  FlutterPlugin,
  FlutterPluginBinding,
  Log,
  MethodCall,
  MethodCallHandler,
  MethodResult,
  StandardMethodCodec,
} from '@ohos/flutter_ohos'
import HiLog from '@ohos.hilog'
import { SJInvokeDart, SJInvokeArguments } from './SJInvokeDart'
import { SJInvokeEngineBinding } from './SJInvokeEngineBinding'
import { SJInvokeChannelRegistrar } from './invoke_channel/SJInvokeChannelRegistrar'
import { SJMethodChannelRegistrar } from './method_channel/SJMethodChannelRegistrar'

export { SJInvokeChannelRegistrar, SJInvokeChannel } from './invoke_channel/SJInvokeChannelRegistrar'
export { SJInvokeArguments } from './SJInvokeDart'

const PLUGIN_NAME: string = 'SJInvokePlugin'
const INVOKE_METHOD: string = 'invoke'

/** 公开调用与协议入口；引擎绑定和待回复请求分别交给内部组件。 */
export default class SJInvokePlugin implements FlutterPlugin, MethodCallHandler {
  private engineBinding: SJInvokeEngineBinding = new SJInvokeEngineBinding(this)

  constructor() {
    Log.setLogLevel(HiLog.LogLevel.DEBUG)
  }

  getUniqueClassName(): string {
    return PLUGIN_NAME
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.engineBinding.attach(binding)
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    this.engineBinding.detach(binding)
  }

  // Dart -> Native 的异步 MethodChannel。
  onMethodCall(call: MethodCall, result: MethodResult): void {
    if (call.method === 'getPlatformVersion') {
      result.success('OpenHarmony ^ ^ ')
      return
    }
    if (call.method !== INVOKE_METHOD) {
      result.notImplemented()
      return
    }
    if (!(call.args instanceof Map)) {
      result.error('sijia_invoke_invalid_arguments', 'Map arguments are required.', null)
      return
    }
    const parameters = call.args as Map<Object, Object>
    const clazz = parameters.get('clazz')
    const method = parameters.get('method')
    const argumentsValue = parameters.get('arguments')
    if (typeof clazz !== 'string' || clazz.length === 0 || typeof method !== 'string' || method.length === 0 ||
      (argumentsValue !== null && argumentsValue !== undefined && !(argumentsValue instanceof Map))) {
      result.error('sijia_invoke_invalid_arguments', 'Nonempty class and method names and Map arguments are required.', null)
      return
    }
    const args: Map<Object, Object> = argumentsValue instanceof Map ?
      new Map<Object, Object>(argumentsValue as Map<Object, Object>) : new Map<Object, Object>()
    SJMethodChannelRegistrar.onMethodCall(clazz, method, args, result, this.engineBinding.getEngine())
  }

  // 同步 FFI 响应直接使用标准 codec，保留 Map、数组、typed array 和 bigint 的类型。
  invoke(channel: string, methodCallBuffer: ArrayBuffer): ArrayBuffer {
    if (!this.engineBinding.isAttached()) {
      return SJInvokePlugin.packError('sijia_invoke_engine_detached', 'The target Flutter engine has been detached.')
    }
    let call: MethodCall
    try {
      call = StandardMethodCodec.INSTANCE.decodeMethodCall(methodCallBuffer)
    } catch (error) {
      return SJInvokePlugin.packError('sijia_invoke_invalid_arguments', String(error))
    }
    if (channel.length === 0 || call.method.length === 0 ||
      (call.args !== null && call.args !== undefined && !(call.args instanceof Map))) {
      return SJInvokePlugin.packError('sijia_invoke_invalid_arguments', 'A channel, method and Map arguments are required.')
    }
    const args: Map<Object, Object> = call.args === null || call.args === undefined ? new Map() : call.args as Map<Object, Object>
    let value: Map<Object, Object>
    try {
      value = SJInvokeChannelRegistrar.onMethodCall(channel, call.method, args)
    } catch (error) {
      if (error instanceof FlutterException) {
        return SJInvokePlugin.packError(error.code, error.message, error.details)
      }
      return SJInvokePlugin.packError('sijia_invoke_handler_error', String(error))
    }
    try {
      return SJInvokePlugin.mapToArrayBuffer(value)
    } catch (error) {
      return SJInvokePlugin.packError('sijia_invoke_encode_failed', String(error))
    }
  }

  /** Native -> Dart；明确指定引擎，result 为 null 时仅发送。 */
  static invokeFlutterEngine(engine: FlutterEngine, clazz: string, method: string,
    args: SJInvokeArguments, result: MethodResult | null = null): void {
    const payload = SJInvokeDart.makePayload(clazz, method, args)
    if (payload === null || engine === null || engine === undefined) {
      SJInvokeDart.reportError(result, 'sijia_invoke_invalid_arguments', 'A target engine, class, method and arguments are required.')
      return
    }
    const registered = engine.getPlugins()?.get(PLUGIN_NAME)
    if (!(registered instanceof SJInvokePlugin) || !registered.engineBinding.belongsTo(engine)) {
      SJInvokeDart.reportError(result, 'sijia_invoke_engine_not_registered', 'The selected engine has not registered an attached SJInvokePlugin.')
      return
    }
    registered.engineBinding.invoke(payload, result)
  }

  static mapToArrayBuffer(map: Map<Object, Object>): ArrayBuffer {
    return SJInvokePlugin.pack(StandardMethodCodec.INSTANCE.encodeSuccessEnvelope(map))
  }

  private static packError(code: string, message: string, details: Any = null): ArrayBuffer {
    return SJInvokePlugin.pack(StandardMethodCodec.INSTANCE.encodeErrorEnvelope(code, message, details))
  }

  private static pack(encoded: ArrayBuffer): ArrayBuffer {
    const packet = new ArrayBuffer(4 + encoded.byteLength)
    new DataView(packet).setUint32(0, encoded.byteLength, true)
    new Uint8Array(packet, 4).set(new Uint8Array(encoded))
    return packet
  }
}
