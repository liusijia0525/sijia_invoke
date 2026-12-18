import {
  BinaryMessenger,
  FlutterEngine,
  FlutterPluginBinding,
  Log,
  MethodCall,
  MethodCallHandler,
  MethodChannel,
  MethodResult,
} from '@ohos/flutter_ohos'
import NativeInvoke from 'libsijia_invoke.so'
import SJInvokePlugin from './SJInvokePlugin'
import { SJInvokeDart } from './SJInvokeDart'
import { SJMethodChannelRegistrar } from './method_channel/SJMethodChannelRegistrar'

const TAG: string = 'SJInvokeEngineBinding'

/** 每个插件实例的引擎绑定；所有方法在 ArkTS 平台线程执行。 */
export class SJInvokeEngineBinding {
  private plugin: SJInvokePlugin
  private invokeDart: SJInvokeDart = new SJInvokeDart()
  private channel: MethodChannel | null = null
  private messenger: BinaryMessenger | null = null
  private attachingMessenger: BinaryMessenger | null = null
  private engine: WeakRef<FlutterEngine> | null = null
  private nativeAttached: boolean = false
  private engineBindingVersion: number = 0

  constructor(plugin: SJInvokePlugin) {
    this.plugin = plugin
  }

  // 先清理旧绑定；旧回调重入时，后发生的绑定或解绑优先。
  attach(binding: FlutterPluginBinding): void {
    const messenger = binding.getBinaryMessenger()
    if ((this.channel !== null && this.messenger === messenger) || this.attachingMessenger === messenger) {
      return
    }
    const version = ++this.engineBindingVersion
    this.attachingMessenger = messenger
    this.clearBinding()
    if (version !== this.engineBindingVersion) {
      return
    }
    this.attachingMessenger = null
    this.messenger = messenger
    this.engine = new WeakRef(binding.getFlutterEngine())
    this.channel = new MethodChannel(messenger, SJInvokeDart.CHANNEL_NAME)
    try {
      this.channel.setMethodCallHandler(SJInvokeEngineBinding.createMethodCallHandler(new WeakRef(this), version))
      if (version !== this.engineBindingVersion) {
        return
      }
      // C++ 调用的是插件实例的 invoke()，不能把绑定组件注册为原生接收对象。
      const status = NativeInvoke.napiOnAttached(this.plugin)
      if (status !== 0) {
        throw new Error(`native attach returned ${status}`)
      }
    } catch (error) {
      if (version === this.engineBindingVersion) {
        ++this.engineBindingVersion
        this.attachingMessenger = null
        this.clearBinding(true)
      }
      throw new Error(`SJInvokePlugin engine attach failed: ${String(error)}`)
    }
    if (version !== this.engineBindingVersion) {
      return
    }
    this.nativeAttached = true
  }

  detach(binding: FlutterPluginBinding): void {
    const messenger = binding.getBinaryMessenger()
    if (this.messenger === messenger || this.attachingMessenger === messenger) {
      ++this.engineBindingVersion
      this.attachingMessenger = null
      this.clearBinding()
    }
  }

  private clearBinding(rollbackNativeAttach: boolean = false): void {
    const channel = this.channel
    const engine = this.getEngine()
    const nativeAttached = this.nativeAttached || rollbackNativeAttach
    this.channel = null
    this.messenger = null
    this.engine = null
    this.nativeAttached = false
    if (engine !== null) {
      SJMethodChannelRegistrar.removeMethodChannelsForEngine(engine)
    }

    // 请求表先清空，再释放原生绑定和通道，最后通知快照中的旧调用。
    this.invokeDart.cancelAll(() => {
      if (nativeAttached) {
        try {
          NativeInvoke.napiOnDetached(this.plugin)
        } catch (error) {
          Log.e(TAG, 'Failed to release native binding: %{public}s', String(error))
        }
      }
      if (channel !== null) {
        try {
          channel.setMethodCallHandler(null)
        } catch (error) {
          Log.e(TAG, 'Failed to unregister method channel: %{public}s', String(error))
        }
      }
    })
  }

  getEngine(): FlutterEngine | null {
    return this.engine?.deref() ?? null
  }

  isAttached(): boolean {
    return this.channel !== null
  }

  belongsTo(engine: FlutterEngine): boolean {
    return this.isAttached() && this.getEngine() === engine
  }

  invoke(payload: Map<string, Object>, result: MethodResult | null): void {
    this.invokeDart.invoke(this.channel === null ? null : this.messenger, payload, result)
  }

  // SDK 可持有旧入口；弱引用不保活绑定，版本检查阻止旧请求进入新引擎。
  private static createMethodCallHandler(owner: WeakRef<SJInvokeEngineBinding>, version: number): MethodCallHandler {
    return {
      onMethodCall: (call: MethodCall, result: MethodResult): void => {
        const binding = owner.deref()
        if (binding === undefined || binding.engineBindingVersion !== version || !binding.isAttached()) {
          result.error('sijia_invoke_engine_detached', 'The target Flutter engine has been detached.', null)
          return
        }
        binding.plugin.onMethodCall(call, result)
      }
    }
  }
}
