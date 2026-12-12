import { MethodResult } from '@ohos/flutter_ohos'

// 抽象类
export abstract class SJMethodChannel {
  private channel: string

  constructor(channel: string) {
    this.channel = channel
  }

  getChannelName(): string {
    return this.channel
  }

  abstract onMethodCall(method: string, args: Map<Object, Object>, result: MethodResult): void
}
