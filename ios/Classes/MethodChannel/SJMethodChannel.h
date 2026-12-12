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

@end

NS_ASSUME_NONNULL_END
