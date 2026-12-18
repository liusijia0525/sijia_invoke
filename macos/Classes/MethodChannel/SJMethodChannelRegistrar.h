//
//  SJMethodChannelRegistrar.h
//  sijia_invoke
//
//  Created by Sijia on 2024/4/15.
//

#import <Foundation/Foundation.h>
#import "SJMethodChannelTestHandler.h"

NS_ASSUME_NONNULL_BEGIN

@class SJMethodChannel;
@class SJInvokePlugin;

@interface SJMethodChannelRegistrar : NSObject

+ (instancetype)shared;

#pragma mark - 通道注册

- (void)addMethodChannel:(SJMethodChannel *)channel;
- (void)removeMethodChannel:(SJMethodChannel *)channel;

#pragma mark - Dart 调用分发

- (void)handle:(NSString *)channel
        method:(NSString *)method
     arguments:(NSDictionary *)arguments
        result:(FlutterResult)result;

/// 保留本次调用的来源实例，供 fallback 处理器定向调用 Flutter。
- (void)handle:(NSString *)channel
        method:(NSString *)method
     arguments:(NSDictionary *)arguments
        source:(SJInvokePlugin * _Nullable)source
        result:(FlutterResult)result;

@end

NS_ASSUME_NONNULL_END
