/**
 * 同步 FFI 通道。处理器必须在 onMethodCall 返回时交还结果 Map。
 * 异步回调请使用 SJMethodChannel。
 */
export abstract class SJInvokeChannel {
  private channel: string

  constructor(channel: string) {
    this.channel = channel
  }

  getChannelName(): string {
    return this.channel
  }

  abstract onMethodCall(method: string, args: Map<Object, Object>): Map<Object, Object>
}
