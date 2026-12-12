//
//  SJInvoke.h
//  sijia_invoke
//
//  Created by Sijia on 2025/4/2.
//

#import <Foundation/Foundation.h>
#import "SJInvokePlugin.h"

NS_ASSUME_NONNULL_BEGIN

@interface SJInvoke : NSObject

#pragma mark - Instance

+ (instancetype)shared;

#pragma mark - Plugins

- (void)addFlutterPlugin:(SJInvokePlugin *)plugin;
- (void)removeFlutterPlugin:(SJInvokePlugin *)plugin;
- (NSArray<SJInvokePlugin *> *)getPluginList;

@end

NS_ASSUME_NONNULL_END
