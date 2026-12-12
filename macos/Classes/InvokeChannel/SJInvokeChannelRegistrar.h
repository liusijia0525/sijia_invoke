//
//  SJInvokeChannelRegistrar.h
//  sijia_invoke
//
//  Created by Sijia on 2024/4/12.
//

#import <Foundation/Foundation.h>
#import "SJInvokeChannelTestHandler.h"

NS_ASSUME_NONNULL_BEGIN

@class SJInvokeChannel;

@interface SJInvokeChannelRegistrar : NSObject

+ (instancetype)shared;

#pragma mark - 通道注册

- (void)addInvokeChannel:(SJInvokeChannel *)channel;
- (void)removeInvokeChannel:(SJInvokeChannel *)channel;

#pragma mark - Dart 调用分发

- (NSData *)handle:(NSString *)channel message:(NSData *)message;

@end

NS_ASSUME_NONNULL_END
