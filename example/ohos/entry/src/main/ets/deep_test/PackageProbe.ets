import { Any, FlutterEngine, MethodCall, MethodResult } from '@ohos/flutter_ohos'
import process from '@ohos.process'
import SJInvokePlugin from 'sijia_invoke'
import { SJMethodChannel, SJMethodChannelRegistrar } from 'sijia_invoke/src/main/ets/components/plugin/method_channel/SJMethodChannelRegistrar'
import { SJInvokeChannel, SJInvokeChannelRegistrar } from 'sijia_invoke/src/main/ets/components/plugin/invoke_channel/SJInvokeChannelRegistrar'
import { SJMethodChannelTestHandler } from 'sijia_invoke/src/main/ets/components/plugin/method_channel/test_handler/SJMethodChannelTestHandler'
import { DeepTestProbe } from './DeepTestHost'

class ProbeEngine {
  id: string
  reference: WeakRef<FlutterEngine>
  constructor(id: string, engine: FlutterEngine) { this.id = id; this.reference = new WeakRef(engine) }
}
class ProbeObject {
  kind: string
  reference: WeakRef<Object>
  constructor(kind: string, object: Object) { this.kind = kind; this.reference = new WeakRef(object) }
}
class ProbeRequest {
  id: number
  engineId: string
  status: string = 'pending'
  delivered: boolean = false
  callbacks: number = 0
  errorCode: string = ''
  resultEngineId: string = ''
  constructor(id: number, engineId: string) { this.id = id; this.engineId = engineId }
  toMap(): Map<string, Object> {
    return new Map<string, Object>([['requestId', this.id], ['engineId', this.engineId], ['status', this.status],
      ['delivered', this.delivered], ['callbackCount', this.callbacks], ['errorCode', this.errorCode],
      ['resultEngineId', this.resultEngineId]])
  }
}

/** These handlers own values only; the real production registrars dispatch them. */
class DeepMethodHandler extends SJMethodChannel {
  private ownerId: string
  private generation: number
  constructor(ownerId: string, generation: number) {
    super('DeepMethodChannel'); this.ownerId = ownerId; this.generation = generation
  }
  onMethodCall(method: string, args: Map<Object, Object>, result: MethodResult): void {
    if (method === 'throw') throw new Error('deep_expected_native_exception')
    if (method === 'error') {
      result.error('deep_expected_native_error', 'Expected diagnostic error', new Map<Object, Object | null>([['value', args.get('value') ?? null]]))
    } else if (method === 'echo' || method === 'nativeBigInt') {
      const value = method === 'nativeBigInt' ? BigInt('1267650600228229401496703205376') : (args.get('value') ?? null)
      result.success(new Map<Object, Object | null>([['engineId', this.ownerId], ['generation', this.generation],
        ['sequence', args.get('sequence') ?? -1], ['value', value], ['nativeMainThread', process.pid === process.tid]]))
    } else result.notImplemented()
  }
}
class DeepFfiHandler extends SJInvokeChannel {
  constructor() { super('DeepInvokeChannel') }
  onMethodCall(method: string, args: Map<Object, Object>): Map<Object, Object> {
    PackageProbe.ffiCalls++
    if (method === 'throw') throw new Error('deep_expected_ffi_exception')
    if (method === 'error') return new Map<Object, Object>([['code', -1], ['error', 'deep_expected_ffi_error']])
    if (method !== 'echo' && method !== 'nativeBigInt') {
      return new Map<Object, Object>([['code', -1], ['error', 'deep_unknown_ffi_method']])
    }
    const value = method === 'nativeBigInt' ? BigInt('1267650600228229401496703205376') : (args.get('value') ?? null)
    // The production handler signature predates nullable codec values. This type-only
    // adaptation keeps the actual null/bigint packet intact for the codec boundary.
    return new Map<Object, Object | null>([['value', value], ['sequence', args.get('sequence') ?? -1],
      ['nativeMainThread', process.pid === process.tid]]) as Map<Object, Object>
  }
}

/** Example-only test hooks. No private plugin access and no engine ownership. */
export class PackageProbe implements DeepTestProbe {
  static ffiCalls: number = 0
  private static engines: Array<ProbeEngine> = []
  private static objects: Array<ProbeObject> = []
  private static requests: Map<number, ProbeRequest> = new Map()
  private static nextRequest: number = 0
  private static generation: number = 0
  private static duplicateCallbacks: number = 0
  private static directCalls: number = 0

  snapshot(): Map<string, Object> {
    const engines = PackageProbe.engines.map((record: ProbeEngine) => new Map<string, Object>([
      ['engineId', record.id], ['alive', record.reference.deref() !== undefined]]))
    const requests: Array<Map<string, Object>> = []
    let pending = 0
    for (const item of PackageProbe.requests.values()) {
      requests.push(item.toMap()); if (item.status === 'pending') pending++
    }
    const live: Map<string, Object> = new Map()
    for (const kind of ['plugin', 'methodHandler']) {
      live.set(kind, PackageProbe.objects.filter((item: ProbeObject) => item.kind === kind && item.reference.deref() !== undefined).length)
    }
    return new Map<string, Object>([['ffiCalls', PackageProbe.ffiCalls], ['directCalls', PackageProbe.directCalls],
      ['pendingCalls', pending], ['duplicateCallbacks', PackageProbe.duplicateCallbacks], ['requests', requests],
      ['engines', engines], ['weakObjectAlive', live], ['handlerGeneration', PackageProbe.generation]])
  }

  onMethodCall(call: MethodCall, result: MethodResult, engine: FlutterEngine): boolean {
    if (!call.method.startsWith('probe.')) return false
    const args: Map<Object, Object> = call.args instanceof Map ? call.args as Map<Object, Object> : new Map()
    if (call.method === 'probe.snapshot') { result.success(this.snapshot()); return true }
    if (call.method === 'probe.markEngine') {
      const id = args.get('engineId')
      if (typeof id !== 'string' || id.length === 0) { result.error('deep_invalid_arguments', 'engineId required', null); return true }
      if (!PackageProbe.engines.some((item: ProbeEngine) => item.reference.deref() === engine)) {
        PackageProbe.engines.push(new ProbeEngine(id, engine))
      }
      const plugin = engine.getPlugins()?.get('SJInvokePlugin')
      if (plugin instanceof SJInvokePlugin) PackageProbe.objects.push(new ProbeObject('plugin', plugin))
      this.registerHandlers(engine, id)
      SJInvokeChannelRegistrar.addInvokeChannel(new DeepFfiHandler())
      result.success(new Map<string, Object>([['engineId', id], ['registered', true]])); return true
    }
    if (call.method === 'probe.dartReceived') {
      const id = args.get('requestId')
      if (typeof id === 'number') { const item = PackageProbe.requests.get(id); if (item) item.delivered = true }
      result.success(true); return true
    }
    if (call.method === 'probe.request') {
      const id = args.get('requestId')
      const item = typeof id === 'number' ? PackageProbe.requests.get(id) : undefined
      result.success(item?.toMap() ?? new Map<string, Object>([['status', 'missing']]))
      return true
    }
    if (!['probe.removeHandlers', 'probe.registerHandlers', 'probe.detachPlugin', 'probe.attachPlugin',
      'probe.invokeDart', 'probe.enqueueDart', 'probe.notifyDart'].includes(call.method)) return false
    const targetId = args.get('targetEngineId')
    const target = typeof targetId === 'string' ? PackageProbe.engines.find((item: ProbeEngine) => item.id === targetId)?.reference.deref() : engine
    if (!target) { result.error('deep_engine_gone', String(targetId), null); return true }
    const id = PackageProbe.engines.find((item: ProbeEngine) => item.reference.deref() === target)?.id ?? 'unmarked'
    if (call.method === 'probe.removeHandlers') {
      SJMethodChannelRegistrar.removeMethodChannelsForEngine(target); result.success(true); return true
    }
    if (call.method === 'probe.registerHandlers') {
      this.registerHandlers(target, id); result.success(PackageProbe.generation); return true
    }
    if (call.method === 'probe.detachPlugin') {
      const registry = target.getPlugins()
      const hadPlugin = registry?.has('SJInvokePlugin') ?? false
      registry?.remove('SJInvokePlugin')
      result.success(hadPlugin); return true
    }
    if (call.method === 'probe.attachPlugin') {
      const registry = target.getPlugins()
      if (!registry) { result.error('deep_registry_gone', id, null); return true }
      // SDK get() returns an EmptyPlugin sentinel for absence, so only has()
      // can decide whether this recovery action must add the real plugin.
      if (!registry.has('SJInvokePlugin')) {
        const plugin = new SJInvokePlugin()
        registry.add(plugin)
        PackageProbe.objects.push(new ProbeObject('plugin', plugin))
      }
      if (!(registry.get('SJInvokePlugin') instanceof SJInvokePlugin)) {
        result.error('deep_plugin_restore_failed', 'The engine registry has no real SJInvokePlugin.', null); return true
      }
      this.registerHandlers(target, id)
      result.success(new Map<string, Object>([['registered', registry.has('SJInvokePlugin')], ['engineId', id]])); return true
    }
    if (call.method === 'probe.invokeDart' || call.method === 'probe.enqueueDart' || call.method === 'probe.notifyDart') {
      const method = args.get('method')
      if (typeof method !== 'string') { result.error('deep_invalid_arguments', 'method required', null); return true }
      const clazz = typeof args.get('clazz') === 'string' ? args.get('clazz') as string : 'DeepDartHandler'
      const given = args.get('arguments')
      const payload: Map<Object, Object> = given instanceof Map ? new Map(given as Map<Object, Object>) : new Map()
      if (call.method === 'probe.notifyDart') {
        SJInvokePlugin.invokeFlutterEngine(target, clazz, method, payload, null)
        result.success(true); return true
      }
      const item = new ProbeRequest(++PackageProbe.nextRequest, id)
      PackageProbe.requests.set(item.id, item)
      payload.set('requestId', item.id)
      const direct = call.method === 'probe.invokeDart'
      if (direct) PackageProbe.directCalls++
      const callback = PackageProbe.makeCallback(this, item, direct ? result : null)
      SJInvokePlugin.invokeFlutterEngine(target, clazz, method, payload, callback)
      if (!direct) result.success(new Map<string, Object>([['requestId', item.id]]))
      this.pruneRequests()
      return true
    }
    return false
  }

  private registerHandlers(engine: FlutterEngine, id: string): void {
    const handler = new DeepMethodHandler(id, ++PackageProbe.generation)
    SJMethodChannelRegistrar.addMethodChannelForEngine(engine, handler)
    SJMethodChannelRegistrar.addMethodChannelForEngine(engine, new SJMethodChannelTestHandler(engine))
    PackageProbe.objects.push(new ProbeObject('methodHandler', handler))
  }
  // Separate factory: no engine/arguments/completed enqueue caller capture.
  private static makeCallback(owner: PackageProbe, item: ProbeRequest, caller: MethodResult | null): MethodResult {
    return {
      success: (value: Any): void => {
        if (!owner.complete(item, 'success')) return
        if (value instanceof Map && typeof value.get('engineId') === 'string') item.resultEngineId = value.get('engineId') as string
        caller?.success(value)
      },
      error: (code: string, message: string, details: Any): void => {
        if (!owner.complete(item, 'error')) return
        item.errorCode = code
        caller?.error(code, message, details)
      },
      notImplemented: (): void => {
        if (!owner.complete(item, 'notImplemented')) return
        caller?.notImplemented()
      }
    }
  }
  private complete(item: ProbeRequest, status: string): boolean {
    item.callbacks++
    if (item.callbacks !== 1) { PackageProbe.duplicateCallbacks++; return false }
    item.status = status
    return true
  }
  private pruneRequests(): void {
    if (PackageProbe.requests.size <= 256) return
    for (const key of Array.from(PackageProbe.requests.keys())) {
      if (PackageProbe.requests.size <= 256) break
      if (PackageProbe.requests.get(key)?.status !== 'pending') PackageProbe.requests.delete(key)
    }
  }
}
