//
//  SJMethodChannel.m
//  sijia_invoke
//
//  Created by Sijia on 2024/4/15.
//

#import "SJMethodChannel.h"

@interface SJMethodChannel ()

@property (nonatomic, copy) NSString *name;

@end

@implementation SJMethodChannel

#pragma mark - 初始化

- (instancetype)initWithName:(NSString *)name {
    self = [super init];
    if (self) {
        _name = [name copy];
    }
    return self;
}

#pragma mark - SJMethodHandler

- (void)onMethodCall:(NSString *)method
           arguments:(NSDictionary *)arguments
              source:(SJInvokePlugin * _Nullable)source
              result:(FlutterResult)result {
    [self onMethodCall:method arguments:arguments result:result];
}

- (void)onMethodCall:(NSString *)method
           arguments:(NSDictionary *)arguments
              result:(FlutterResult)result {
    result(@"请重写<SJMethodHandler>方法！");
}

@end
