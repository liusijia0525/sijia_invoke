//
//  SJInvokeChannelRegistrar.m
//  sijia_invoke
//
//  Created by Sijia on 2024/4/12.
//

#import "SJInvokeChannelRegistrar.h"
#import "SJInvokeChannel.h"

#if __has_include(<sijia_base_kit/SJMainThread.h>)
#import <sijia_base_kit/SJMainThread.h>
#else
@import sijia_base_kit;
#endif

#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>

#if TARGET_OS_IPHONE
#import <Flutter/FlutterCodecs.h>
#else
#import <FlutterMacOS/FlutterCodecs.h>
#endif

// 只分发具体处理器声明的方法，排除通道基类及 NSObject 的继承接口。
static Method SJInvokeHandlerMethod(Class handlerClass, SEL selector) {
    Class baseClass = SJInvokeChannel.class;
    if (class_getInstanceMethod(baseClass, selector)) {
        return NULL;
    }
    for (Class currentClass = handlerClass;
         currentClass && currentClass != baseClass;
         currentClass = class_getSuperclass(currentClass)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(currentClass, &count);
        Method match = NULL;
        for (unsigned int index = 0; index < count; index++) {
            if (sel_isEqual(method_getName(methods[index]), selector)) {
                match = methods[index];
                break;
            }
        }
        free(methods);
        if (match) {
            return match;
        }
    }
    return NULL;
}

static BOOL SJInvokeIsObjectType(const char *type) {
    while (*type && strchr("rnNoORV", *type)) {
        type++;
    }
    return type[0] == '@' && type[1] != '?';
}

static BOOL SJInvokeHasValidSignature(NSMethodSignature *signature) {
    return signature && signature.numberOfArguments == 3 &&
           SJInvokeIsObjectType(signature.methodReturnType) &&
           SJInvokeIsObjectType([signature getArgumentTypeAtIndex:2]);
}

static BOOL SJInvokeIsInitializerName(NSString *method) {
    const char *name = method.UTF8String;
    if (name == NULL) {
        return NO;
    }
    while (*name == '_') {
        name++;
    }
    return strncmp(name, "init", 4) == 0 && (name[4] < 'a' || name[4] > 'z');
}

static NSData *SJInvokeErrorEnvelope(FlutterStandardMethodCodec *codec,
                                     NSString *code,
                                     NSString *message,
                                     id details) {
    FlutterError *error = [FlutterError errorWithCode:code message:message details:details];
    return [codec encodeErrorEnvelope:error];
}

@interface SJInvokeChannelRegistrar()

@property (nonatomic, strong) NSMutableDictionary<NSString *, SJInvokeChannel *> *channels;

@end

@implementation SJInvokeChannelRegistrar

#pragma mark - 初始化

+ (instancetype)shared {
    static SJInvokeChannelRegistrar *instance;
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

- (void)addInvokeChannel:(SJInvokeChannel *)channel {
    if (!channel || !channel.name || channel.name.length == 0) {
        return;
    }
    @synchronized (self.channels) {
        self.channels[channel.name] = channel;
    }
}

- (void)removeInvokeChannel:(SJInvokeChannel *)channel {
    if (!channel || !channel.name || channel.name.length == 0) {
        return;
    }
    @synchronized (self.channels) {
        // 旧处理器注销时，保留同名的新注册。
        if (self.channels[channel.name] == channel) {
            [self.channels removeObjectForKey:channel.name];
        }
    }
}

#pragma mark - Dart 调用分发

- (NSData *)handle:(NSString *)channel message:(NSData *)message {
    FlutterStandardMethodCodec *codec = [FlutterStandardMethodCodec sharedInstance];
    if (![channel isKindOfClass:NSString.class] || channel.length == 0 ||
        ![message isKindOfClass:NSData.class]) {
        return SJInvokeErrorEnvelope(codec,
                                     @"sijia_invoke_invalid_arguments",
                                     @"A channel name and encoded method call are required.",
                                     nil);
    }

    SJInvokeChannel *handler;
    @synchronized (self.channels) {
        handler = self.channels[channel];
    }
    if (handler == nil) {
        return SJInvokeErrorEnvelope(codec,
                                     @"SJInvokeChannelRegistrar",
                                     @"The channel is not found.",
                                     @{@"channel": channel});
    }

    FlutterMethodCall *call = [codec decodeMethodCall:message];
    NSString *method = call.method;
    NSDictionary *arguments = call.arguments;
    if (![method isKindOfClass:NSString.class] || method.length == 0 ||
        [method containsString:@":"] || ![arguments isKindOfClass:NSDictionary.class]) {
        return SJInvokeErrorEnvelope(codec,
                                     @"sijia_invoke_invalid_arguments",
                                     @"A method name without colons and dictionary arguments are required.",
                                     @{@"channel": channel});
    }

    SEL selector = NSSelectorFromString([NSString stringWithFormat:@"%@:", method]);
    Method implementation = SJInvokeHandlerMethod(handler.class, selector);
    if (implementation && SJInvokeIsInitializerName(method)) {
        return SJInvokeErrorEnvelope(codec,
                                     @"sijia_invoke_invalid_signature",
                                     @"Initializer-family methods cannot be invoked as RPCs.",
                                     @{@"channel": channel, @"method": method});
    }
    NSMethodSignature *signature = implementation
        ? [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(implementation)]
        : nil;
    if (implementation && !SJInvokeHasValidSignature(signature)) {
        return SJInvokeErrorEnvelope(codec,
                                     @"sijia_invoke_invalid_signature",
                                     @"An invoke handler method must accept a dictionary and return an object.",
                                     @{@"channel": channel, @"method": method});
    }

    __block id result = nil;
    [SJMainThread sync:^{
        if (!implementation) {
            result = [handler onMethodCall:method arguments:arguments];
            return;
        }

        BOOL returnsRetained = [handler returnsRetainedForMethod:method];
        NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
        invocation.target = handler;
        invocation.selector = selector;
        NSDictionary *invocationArguments = arguments;
        [invocation setArgument:&invocationArguments atIndex:2];
        [invocation retainArguments];
        [invocation invoke];

        __unsafe_unretained id returned = nil;
        [invocation getReturnValue:&returned];
        // getReturnValue 复制原始指针，由声明的所有权约定决定是否接管 +1。
        result = returnsRetained ? (__bridge_transfer id)(__bridge void *)returned : returned;
    }];
    return [codec encodeSuccessEnvelope:result];
}

@end
