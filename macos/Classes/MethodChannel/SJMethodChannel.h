//
//  SJMethodChannel.h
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

@class SJInvokePlugin;

#pragma mark - 处理调用

@protocol SJMethodHandler <NSObject>

- (void)onMethodCall:(NSString *)method
           arguments:(NSDictionary *)arguments
              result:(FlutterResult)result;

@end

@interface SJMethodChannel : NSObject <SJMethodHandler>

@property (nonatomic, copy, readonly) NSString *name;

#pragma mark - 初始化

- (instancetype)initWithName:(NSString *)name;

#pragma mark - 来源引擎

/// Fallback 分发时传入当前调用的来源实例；旧分发入口的 source 为 nil。
/// 默认转发到 onMethodCall:arguments:result:，子类可覆写以处理来源引擎。
- (void)onMethodCall:(NSString *)method
           arguments:(NSDictionary *)arguments
              source:(SJInvokePlugin * _Nullable)source
              result:(FlutterResult)result;

@end

NS_ASSUME_NONNULL_END
