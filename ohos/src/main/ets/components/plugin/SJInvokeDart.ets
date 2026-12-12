import {
  Any,
  BinaryMessenger,
  BinaryReply,
  FlutterException,
  Log,
  MethodCall,
  MethodResult,
  StandardMethodCodec,
} from '@ohos/flutter_ohos'

export type SJInvokeArguments = Map<Object, Object> | Record<string, Object>

const TAG: string = 'SJInvokeDart'
const INVOKE_METHOD: string = 'invoke'

/** Native 调用 Dart 的请求管理；仅在等待回复期间持有调用方的 MethodResult。 */
export class SJInvokeDart {
  static readonly CHANNEL_NAME: string = 'sijia_invoke/MethodChannel'

  private nextRequestId: number = 0
  private pendingResults: Map<number, MethodResult> = new Map()

  /** 参数已由入口校验并复制；result 为 null 时只发送，不登记待回复请求。 */
  invoke(messenger: BinaryMessenger | null, payload: Map<string, Object>, result: MethodResult | null): void {
    if (messenger === null) {
      SJInvokeDart.reportError(result, 'sijia_invoke_engine_detached', 'The target Flutter engine has been detached.')
      return
    }
    if (result === null) {
      try {
        messenger.send(SJInvokeDart.CHANNEL_NAME,
          StandardMethodCodec.INSTANCE.encodeMethodCall(new MethodCall(INVOKE_METHOD, payload)))
      } catch (error) {
        Log.e(TAG, 'Failed to send a call without a result: %{public}s', String(error))
      }
      return
    }
    // 先登记，再发送，使同步返回的回复也能找到对应调用方。
    const requestId = ++this.nextRequestId
    this.pendingResults.set(requestId, result)
    try {
      messenger.send(SJInvokeDart.CHANNEL_NAME,
        StandardMethodCodec.INSTANCE.encodeMethodCall(new MethodCall(INVOKE_METHOD, payload)),
        SJInvokeDart.createReply(new WeakRef(this), requestId))
    } catch (error) {
      const callback = this.takeResult(requestId)
      if (callback !== undefined) {
        SJInvokeDart.reportError(callback, 'sijia_invoke_send_failed', String(error))
      }
    }
  }

  /** 先清空旧请求，再清理绑定，最后通知快照；重入的新请求不会被本轮取消。 */
  cancelAll(beforeCallbacks: () => void): void {
    const callbacks: Array<MethodResult> = Array.from(this.pendingResults.values())
    this.pendingResults.clear()
    beforeCallbacks()
    for (const callback of callbacks) {
      try {
        SJInvokeDart.reportError(callback, 'sijia_invoke_engine_detached', 'The target Flutter engine has been detached.')
      } catch (error) {
        Log.e(TAG, 'Failed to notify a detached call: %{public}s', String(error))
      }
    }
  }

  /** 只捕获弱引用和编号；SDK 保存回复入口时不保活请求表、插件或调用方。 */
  private static createReply(owner: WeakRef<SJInvokeDart>, requestId: number): BinaryReply {
    return {
      reply: (reply: ArrayBuffer | null): void => {
        const invokeDart = owner.deref()
        if (invokeDart !== undefined) {
          invokeDart.onReply(requestId, reply)
        }
      }
    }
  }

  private onReply(requestId: number, reply: ArrayBuffer | null | undefined): void {
    const result = this.takeResult(requestId)
    if (result === undefined) {
      return
    }
    // 鸿蒙 native 可能以 undefined 表示未实现；兼容 null 和零长度 buffer。
    if (reply === null || reply === undefined || reply.byteLength === 0) {
      result.notImplemented()
      return
    }
    let value: Any
    try {
      value = StandardMethodCodec.INSTANCE.decodeEnvelope(reply)
    } catch (error) {
      if (error instanceof FlutterException) {
        SJInvokeDart.reportError(result, error.code, error.message, error.details)
      } else {
        SJInvokeDart.reportError(result, 'sijia_invoke_decode_failed', String(error))
      }
      return
    }
    result.success(value)
  }

  // 通知调用方前先删除；编号跨 cancelAll 保留，避免旧回复命中重绑后的新请求。
  private takeResult(requestId: number): MethodResult | undefined {
    const result = this.pendingResults.get(requestId)
    this.pendingResults.delete(requestId)
    return result
  }

  static makePayload(clazz: string, method: string, args: SJInvokeArguments): Map<string, Object> | null {
    if (typeof clazz !== 'string' || clazz.length === 0 || typeof method !== 'string' || method.length === 0 ||
      args === null || args === undefined || typeof args !== 'object' || args instanceof Array) {
      return null
    }
    const payload = new Map<string, Object>()
    payload.set('clazz', clazz)
    payload.set('method', method)
    payload.set('arguments', args instanceof Map ?
      new Map<Object, Object>(args) : new Map<Object, Object>(Object.entries(args)))
    return payload
  }

  static reportError(result: MethodResult | null, code: string, message: string, details: Any = null): void {
    if (result !== null) {
      result.error(code, message, details)
    } else {
      Log.e(TAG, '%{public}s: %{public}s', code, message)
    }
  }
}
