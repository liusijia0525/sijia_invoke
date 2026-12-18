//
//  SJMethodChannelRegistrar.m
//  sijia_invoke
//
//  Created by Sijia on 2024/4/15.
//

#import "SJMethodChannelRegistrar.h"
#import "SJMethodChannel.h"

#if __has_include(<sijia_base_kit/SJMainThread.h>)
#import <sijia_base_kit/SJMainThread.h>
#else
@import sijia_base_kit;
#endif

#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>

static BOOL SJMethodChannelDeclaresSelector(Class handlerClass, SEL selector) {
    Class baseClass = SJMethodChannel.class;
    if (class_getInstanceMethod(baseClass, selector)) {
        return NO;
    }
    for (Class currentClass = handlerClass;
         currentClass && currentClass != baseClass;
         currentClass = class_getSuperclass(currentClass)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(currentClass, &count);
        BOOL found = NO;
        for (unsigned int index = 0; index < count; index++) {
            if (method_getName(methods[index]) == selector) {
                found = YES;
                break;
            }
        }
        free(methods);
        if (found) {
            return YES;
        }
    }
    return NO;
}

static const char *SJMethodChannelUnqualifiedType(const char *type) {
    while (*type && strchr("rnNoORV", *type)) {
        type++;
    }
    return type;
}

static BOOL SJMethodChannelHasValidSignature(NSMethodSignature *signature) {
    if (!signature || signature.numberOfArguments != 4 ||
        strcmp(SJMethodChannelUnqualifiedType(signature.methodReturnType), "v") != 0) {
        return NO;
    }
    const char *argumentsType = SJMethodChannelUnqualifiedType([signature getArgumentTypeAtIndex:2]);
    const char *resultType = SJMethodChannelUnqualifiedType([signature getArgumentTypeAtIndex:3]);
    return argumentsType[0] == '@' && argumentsType[1] != '?' && strcmp(resultType, "@?") == 0;
}

@interface SJMethodChannelRegistrar ()

@property (nonatomic, strong) NSMutableDictionary<NSString *, SJMethodChannel *> *channels;

@end

@implementation SJMethodChannelRegistrar

#pragma mark - 初始化

+ (instancetype)shared {
    static SJMethodChannelRegistrar *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [[[self class] alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _channels = [NSMutableDictionary dictionary];
    }
    return self;
}

#pragma mark - 通道注册

- (void)addMethodChannel:(SJMethodChannel *)channel {
    if (!channel || !channel.name || channel.name.length == 0) {
        return;
    }
    @synchronized (self.channels) {
        self.channels[channel.name] = channel;
    }
}

- (void)removeMethodChannel:(SJMethodChannel *)channel {
    if (!channel || !channel.name || channel.name.length == 0) {
        return;
    }
    @synchronized (self.channels) {
        if (self.channels[channel.name] == channel) {
            [self.channels removeObjectForKey:channel.name];
        }
    }
}

#pragma mark - Dart 调用分发

- (void)handle:(NSString *)channel
        method:(NSString *)method
     arguments:(NSDictionary *)arguments
        result:(FlutterResult)result {
    [self handle:channel method:method arguments:arguments source:nil result:result];
}

- (void)handle:(NSString *)channel
        method:(NSString *)method
     arguments:(NSDictionary *)arguments
        source:(SJInvokePlugin * _Nullable)source
        result:(FlutterResult)result {
    if (result == nil) {
        NSLog(@"SJMethodChannelRegistrar:: result is nil");
        return;
    }
    if (![channel isKindOfClass:NSString.class] || channel.length == 0 ||
        ![method isKindOfClass:NSString.class] || method.length == 0 ||
        [method rangeOfString:@":"].location != NSNotFound ||
        ![arguments isKindOfClass:NSDictionary.class]) {
        result([FlutterError errorWithCode:@"sijia_invoke_invalid_arguments"
                                  message:@"channel and method must be nonempty strings, method must not contain ':', and arguments must be a dictionary."
                                  details:nil]);
        return;
    }

    SJMethodChannel *handler;
    @synchronized (self.channels) {
        handler = self.channels[channel];
    }
    if (handler == nil) {
        result(FlutterMethodNotImplemented);
        return;
    }

    NSString *methodCopy = [method copy];
    NSDictionary *argumentsCopy = [arguments copy];
    FlutterResult resultCopy = [result copy];
    dispatch_block_t handleCall = ^{
        SEL selector = NSSelectorFromString([NSString stringWithFormat:@"%@:result:", methodCopy]);
        if (!SJMethodChannelDeclaresSelector(handler.class, selector)) {
            [handler onMethodCall:methodCopy arguments:argumentsCopy source:source result:resultCopy];
            return;
        }

        NSMethodSignature *signature = [handler methodSignatureForSelector:selector];
        if (!SJMethodChannelHasValidSignature(signature)) {
            resultCopy([FlutterError errorWithCode:@"sijia_invoke_invalid_signature"
                                          message:@"Method must return void and accept dictionary arguments and a FlutterResult block."
                                          details:nil]);
            return;
        }

        // 创建与执行均在主线程；保持 target、参数和回调存活至调用结束。
        NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
        NSDictionary *invocationArguments = argumentsCopy;
        FlutterResult invocationResult = resultCopy;
        invocation.target = handler;
        invocation.selector = selector;
        [invocation setArgument:&invocationArguments atIndex:2];
        [invocation setArgument:&invocationResult atIndex:3];
        [invocation retainArguments];
        [invocation invoke];
    };

    [SJMainThread run:handleCall];
}

@end
