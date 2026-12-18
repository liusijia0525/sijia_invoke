//
//  SJInvokePlugin.h
//  sijia_invoke
//
//  Created by Sijia on 2024/4/15.
//

#import <Foundation/Foundation.h>

#if TARGET_OS_IPHONE
#import <Flutter/Flutter.h>
#else
#import <FlutterMacOS/FlutterMacOS.h>
#endif

NS_ASSUME_NONNULL_BEGIN

@interface SJInvokePlugin : NSObject <FlutterPlugin>

/// macOS 宿主主动调用 engine.shutDownEngine 前，须先在主线程调用
/// [SJFlutterLifecycle onEngineWillShutDown:engine]，使待处理调用收到解绑错误。
/// 引擎/registrar 释放以及插件重新注册也会自动清理旧实例。

#pragma mark - 调用 Flutter 方法

/// 使用指定引擎调用 Flutter；engine 必须非空，发送和结果回调均在主线程执行。
+ (void)invokeFlutterEngine:(NSObject<FlutterPluginRegistry> *)engine
                      clazz:(NSString *)clazz
                     method:(NSString *)method
                  arguments:(NSDictionary *)arguments
                     result:(FlutterResult _Nullable)result;

/// 只调用当前实例所属的引擎，发送和结果回调均在主线程执行。
/// 可通过 [engine valuePublishedByPlugin:@"SJInvokePlugin"] 获取目标实例。
- (void)invokeFlutterClazz:(NSString *)clazz
                    method:(NSString *)method
                 arguments:(NSDictionary *)arguments
                    result:(FlutterResult _Nullable)result;

@end

NS_ASSUME_NONNULL_END
