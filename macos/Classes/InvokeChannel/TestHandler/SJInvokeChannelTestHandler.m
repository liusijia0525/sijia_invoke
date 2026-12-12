//
//  SJInvokeChannelTestHandler.m
//  sijia_invoke
//
//  Created by Sijia on 2024/4/12.
//

#import "SJInvokeChannelTestHandler.h"

static NSDictionary *SJInvokeTestResponse(NSDictionary *arguments,
                                          NSString *dispatch,
                                          NSTimeInterval start,
                                          NSDictionary *values) {
    NSMutableDictionary *response = [values mutableCopy];
    response[@"caseId"] = arguments[@"caseId"] ?: [NSNull null];
    response[@"dispatch"] = dispatch;
    response[@"nativeMainThread"] = @(NSThread.isMainThread);
    response[@"nativeElapsedUs"] = @((int64_t)((NSProcessInfo.processInfo.systemUptime - start) * 1000000));
    return response;
}

@implementation SJInvokeChannelTestHandler

#pragma mark - Initialization

- (instancetype)init {
    self = [super initWithName:@"TestInvokeChannel"];
    return self;
}

#pragma mark - Fallback dispatch

- (NSDictionary *)onMethodCall:(NSString *)method arguments:(NSDictionary *)arguments {
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    if ([@"echo" isEqualToString:method]) {
        return SJInvokeTestResponse(arguments,
                                    @"fallback",
                                    start,
                                    @{@"value": arguments[@"value"] ?: [NSNull null]});
    }
    return @{@"aaa": @"123"};
}

#pragma mark - Selector dispatch

- (NSDictionary *)sum:(NSDictionary *)arguments {
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    NSNumber *a = arguments[@"a"];
    NSNumber *b = arguments[@"b"];
    if (![a isKindOfClass:NSNumber.class] || ![b isKindOfClass:NSNumber.class]) {
        return SJInvokeTestResponse(arguments,
                                    @"selector",
                                    start,
                                    @{@"Error": @"a and b must be numbers"});
    }
    return SJInvokeTestResponse(arguments,
                                @"selector",
                                start,
                                @{@"sum": @(a.doubleValue + b.doubleValue)});
}

@end
