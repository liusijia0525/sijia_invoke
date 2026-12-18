//
//  SJInvokeChannel.h
//  sijia_invoke
//
//  Created by Sijia on 2024/4/12.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

#pragma mark - 处理调用

@protocol SJInvokeHandler <NSObject>

- (NSDictionary * _Nullable)onMethodCall:(NSString *)method
                               arguments:(NSDictionary *)arguments;

@end

@interface SJInvokeChannel : NSObject <SJInvokeHandler>

@property (nonatomic, copy, readonly) NSString *name;

#pragma mark - 初始化

- (instancetype)initWithName:(NSString *)name;

#pragma mark - 返回值所有权

/// 声明 selector 方法是否转交 +1 返回值：YES 由通道接管释放，NO 按普通 +0 持有。
/// 默认按 alloc/new/copy/mutableCopy 方法族判断，包含前导下划线和小写字符边界规则。
/// 运行时签名不含所有权属性。
/// 显式使用 NS_RETURNS_RETAINED、NS_RETURNS_NOT_RETAINED、 ns_returns_autoreleased
/// 或 objc_method_family 改变默认约定时，子类须覆写此方法； 其余方法调用 super。
/// 此约定不适用于 onMethodCall:arguments: fallback。
/// init 风格 selector 不作为 RPC 调用（即使属性改变其方法族），以免消耗已有 handler。
- (BOOL)returnsRetainedForMethod:(NSString *)method;

@end

NS_ASSUME_NONNULL_END
