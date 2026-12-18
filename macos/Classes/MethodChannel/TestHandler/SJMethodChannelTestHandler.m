//
//  SJMethodChannelTestHandler.m
//  sijia_invoke
//
//  Created by Sijia on 2024/4/15.
//

#import "SJMethodChannelTestHandler.h"
#import "SJInvokePlugin.h"

static NSMutableDictionary *SJMethodTestResponse(NSDictionary *arguments,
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

@interface SJMethodChannelTestHandler ()

- (void)roundTripDartWithArguments:(NSDictionary *)arguments
                           source:(SJInvokePlugin * _Nullable)source
                            start:(NSTimeInterval)start
                           result:(FlutterResult)result;

@end

@implementation SJMethodChannelTestHandler

#pragma mark - Initialization

- (instancetype)init {
    self = [super initWithName:@"TestMethodChannel"];
    return self;
}

#pragma mark - Fallback dispatch

- (void)onMethodCall:(NSString *)method
           arguments:(NSDictionary *)arguments
              result:(FlutterResult)result {
    [self onMethodCall:method arguments:arguments source:nil result:result];
}

- (void)onMethodCall:(NSString *)method
           arguments:(NSDictionary *)arguments
              source:(SJInvokePlugin * _Nullable)source
              result:(FlutterResult)result {
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    if ([@"testMethodChannel" isEqualToString:method]) {
        result(@{@"bbb": @"123"});
    } else if ([@"testMapMethodChannel" isEqualToString:method]) {
        result(@{@"bbb": @"456"});
    } else if ([@"testStringMethodChannel" isEqualToString:method]) {
        result(@"bbb, 789");
    } else if ([@"echo" isEqualToString:method]) {
        result(SJMethodTestResponse(arguments,
                                    @"fallback",
                                    start,
                                    @{@"value": arguments[@"value"] ?: [NSNull null]}));
    } else if ([@"testError" isEqualToString:method]) {
        result([FlutterError errorWithCode:@"example_native_error"
                                  message:@"Intentional native test error"
                                  details:SJMethodTestResponse(arguments, @"fallback", start, @{})]);
    } else if ([@"roundTripDart" isEqualToString:method]) {
        [self roundTripDartWithArguments:arguments
                                 source:source
                                  start:start
                                 result:result];
    } else {
        result(FlutterMethodNotImplemented);
    }
}

#pragma mark - Selector dispatch

- (void)sum:(NSDictionary *)arguments
      result:(FlutterResult)result {
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    NSNumber *a = arguments[@"a"];
    NSNumber *b = arguments[@"b"];
    if (![a isKindOfClass:NSNumber.class] || ![b isKindOfClass:NSNumber.class]) {
        result([FlutterError errorWithCode:@"example_invalid_arguments"
                                  message:@"a and b must be numbers"
                                  details:nil]);
        return;
    }
    result(SJMethodTestResponse(arguments,
                                @"selector",
                                start,
                                @{@"sum": @(a.doubleValue + b.doubleValue)}));
}

#pragma mark - Dart round trip

- (void)roundTripDartWithArguments:(NSDictionary *)arguments
                           source:(SJInvokePlugin * _Nullable)source
                            start:(NSTimeInterval)start
                           result:(FlutterResult)result {
    NSString *dartMethod = arguments[@"dartMethod"];
    if (![dartMethod isKindOfClass:NSString.class] || dartMethod.length == 0) {
        result([FlutterError errorWithCode:@"example_invalid_arguments"
                                  message:@"dartMethod must be a nonempty string"
                                  details:nil]);
        return;
    }
    if (!source) {
        result([FlutterError errorWithCode:@"example_missing_source"
                                  message:@"A source Flutter engine is required for roundTripDart."
                                  details:nil]);
        return;
    }

    __block NSUInteger callbackCount = 0;
    __block BOOL replied = NO;
    FlutterResult callback = ^(id dartResult) {
        NSUInteger observedCount;
        @synchronized (self) {
            callbackCount += 1;
            observedCount = callbackCount;
            if (replied) {
#if DEBUG
                NSLog(@"[sijia_invoke][roundTripDart] duplicate callback case=%@ count=%lu",
                      arguments[@"caseId"],
                      (unsigned long)observedCount);
#endif
                return;
            }
            replied = YES;
        }

        NSMutableDictionary *response = SJMethodTestResponse(arguments,
                                                           @"fallback",
                                                           start,
                                                           @{@"nativeCallbackCount": @(observedCount)});
        if ([dartResult isKindOfClass:FlutterError.class]) {
            FlutterError *error = dartResult;
            response[@"nativeStatus"] = @"error";
            response[@"errorCode"] = error.code;
            response[@"errorMessage"] = error.message ?: @"";
        } else if (dartResult == FlutterMethodNotImplemented) {
            response[@"nativeStatus"] = @"notImplemented";
        } else {
            response[@"nativeStatus"] = @"success";
            response[@"dartResult"] = dartResult ?: [NSNull null];
        }
        result(response);
    };

    [source invokeFlutterClazz:@"TestDartMethodHandler"
                        method:dartMethod
                     arguments:arguments
                        result:callback];
}

@end
