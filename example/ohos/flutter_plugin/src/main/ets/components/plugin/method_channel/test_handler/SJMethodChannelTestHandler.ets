import { Any, FlutterEngine, MethodResult } from '@ohos/flutter_ohos'
import process from '@ohos.process'
import systemDateTime from '@ohos.systemDateTime'
import { SJLogUtils } from 'sijia_base_kit/src/main/ets/components/plugin/log/SJLogUtils'
import { SJMethodChannel } from '../SJMethodChannel'
import SJInvokePlugin from '../../SJInvokePlugin'

export class SJMethodChannelTestHandler extends SJMethodChannel {
  private engine: WeakRef<FlutterEngine> | null

  constructor(engine: FlutterEngine | null = null) {
    super('TestMethodChannel')
    this.engine = engine === null ? null : new WeakRef(engine)
  }

  onMethodCall(method: string, args: Map<Object, Object>, result: MethodResult): void {
    const startedUs = systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, true) / 1000
    SJLogUtils.i(`onMethodCall(), method=${method}, caseId=${args.get('caseId') ?? ''}`, null, 'SJMethodChannelTestHandler')
    if (method === 'throwForTest') {
      throw new Error('example_native_exception')
    } else if (method === 'testError') {
      result.error('example_native_error', 'Expected native error', null)
    } else if (method === 'sum' || method === 'echo') {
      const response = this.response(args, startedUs)
      response.set('dispatch', 'fallback')
      if (method === 'echo') {
        const value = args.get('value')
        if (value !== undefined) {
          response.set('value', value)
        }
      } else {
        const a = args.get('a')
        const b = args.get('b')
        if (typeof a !== 'number' || typeof b !== 'number') {
          result.error('example_invalid_arguments', 'a and b must be numbers', null)
          return
        }
        response.set('sum', a + b)
      }
      result.success(response)
    } else if (method === 'roundTripDart') {
      const engine = this.engine?.deref()
      if (engine === undefined) {
        result.error('sijia_invoke_engine_not_found', 'Test handler engine is unavailable', null)
        return
      }
      const dartMethod = args.get('dartMethod')
      if (typeof dartMethod !== 'string') {
        result.error('example_invalid_arguments', 'dartMethod must be a string', null)
        return
      }
      let callbackCount = 0
      SJInvokePlugin.invokeFlutterEngine(engine, 'TestDartMethodHandler', dartMethod, args, {
        success: (value: Any) => {
          const response = this.response(args, startedUs)
          response.set('nativeStatus', 'success')
          response.set('nativeCallbackCount', ++callbackCount)
          response.set('dartResult', value)
          result.success(response)
        },
        error: (code: string, message: string, details: Any) => {
          const response = this.response(args, startedUs)
          response.set('nativeStatus', 'error')
          response.set('nativeCallbackCount', ++callbackCount)
          response.set('errorCode', code)
          result.success(response)
        },
        notImplemented: () => {
          const response = this.response(args, startedUs)
          response.set('nativeStatus', 'notImplemented')
          response.set('nativeCallbackCount', ++callbackCount)
          result.success(response)
        }
      })
    } else if (method === 'testMethodChannel') {
      let map: Map<Object, Object> = new Map()
      map.set('bbb', '123')
      result.success(map)
    } else if (method === 'testMapMethodChannel') {
      let map: Map<Object, Object> = new Map()
      map.set('bbb', '456')
      result.success(map)
    } else if (method === 'testStringMethodChannel') {
      result.success('bbb, 789')
    } else {
      result.notImplemented()
    }
  }

  private response(args: Map<Object, Object>, startedUs: number): Map<Object, Object> {
    const response = new Map<Object, Object>()
    response.set('caseId', args.get('caseId') ?? '')
    response.set('nativeMainThread', process.pid === process.tid)
    response.set('nativeElapsedUs', systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, true) / 1000 - startedUs)
    return response
  }
}
