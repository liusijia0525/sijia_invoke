import { SJLogUtils } from 'sijia_base_kit/src/main/ets/components/plugin/log/SJLogUtils'
import process from '@ohos.process'
import systemDateTime from '@ohos.systemDateTime'
import { SJInvokeChannel } from '../SJInvokeChannel'

export class SJInvokeChannelTestHandler extends SJInvokeChannel {
  constructor() {
    super('TestInvokeChannel')
  }

  onMethodCall(method: string, args: Map<Object, Object>): Map<Object, Object> {
    const startedUs = systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, true) / 1000
    // codec 参数可能包含 bigint 和 typed array，日志不再尝试 JSON 序列化完整参数。
    SJLogUtils.i(`onMethodCall(), method=${method}, caseId=${args.get('caseId') ?? ''}`, null, 'SJInvokeChannelTestHandler')
    if (method === 'throwForTest') {
      throw new Error('example_native_exception')
    }
    if (method === 'testError') {
      return new Map<Object, Object>([['code', -1], ['error', 'example_native_error']])
    }
    if (method === 'sum' || method === 'echo') {
      const response = new Map<Object, Object>()
      response.set('caseId', args.get('caseId') ?? '')
      response.set('dispatch', 'fallback')
      response.set('nativeMainThread', process.pid === process.tid)
      if (method === 'echo') {
        const value = args.get('value')
        if (value !== undefined) {
          response.set('value', value)
        }
      } else {
        const a = args.get('a')
        const b = args.get('b')
        if (typeof a !== 'number' || typeof b !== 'number') {
          throw new Error('a and b must be numbers')
        }
        response.set('sum', a + b)
      }
      response.set('nativeElapsedUs', systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, true) / 1000 - startedUs)
      return response
    }
    let map: Map<Object, Object> = new Map()
    map.set('aaa', '123')
    return map
  }
}
