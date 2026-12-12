//
//  SJInvokePlugin.m
//  sijia_invoke
//
//  Created by Sijia on 2024/4/15.
//

#import "SJInvokePlugin.h"
#import "SJInvoke.h"
#import "SJMethodChannelRegistrar.h"

#if __has_include(<sijia_base_kit/SJArgumentParser.h>) && __has_include(<sijia_base_kit/SJMainThread.h>) && __has_include(<sijia_base_kit/SJFlutterLifecycle.h>)
#import <sijia_base_kit/SJArgumentParser.h>
#import <sijia_base_kit/SJMainThread.h>
#import <sijia_base_kit/SJFlutterLifecycle.h>
#else
@import sijia_base_kit;
#endif

static NSString *const SJInvokePluginKey = @"SJInvokePlugin";

static NSDictionary * _Nullable SJInvokePayload(NSString *clazz,
                                               NSString *method,
                                               NSDictionary *arguments) {
    if (![clazz isKindOfClass:NSString.class] || clazz.length == 0 ||
        ![method isKindOfClass:NSString.class] || method.length == 0 ||
        ![arguments isKindOfClass:NSDictionary.class]) {
        return nil;
    }
    return @{@"clazz": [clazz copy], @"method": [method copy], @"arguments": [arguments copy]};
}

static FlutterError *SJInvokeInvalidArgumentsError(void) {
    return [FlutterError errorWithCode:@"sijia_invoke_invalid_arguments"
                              message:@"Nonempty class and method names and dictionary arguments are required."
                              details:nil];
}

static FlutterError *SJInvokeDetachedError(void) {
    return [FlutterError errorWithCode:@"sijia_invoke_engine_detached"
                               message:@"The target Flutter engine has been detached."
                               details:nil];
}

@interface SJInvokePlugin ()

@property (nonatomic, strong, nullable) FlutterMethodChannel *flutterMethodChannel;
@property (nonatomic, strong) SJFlutterLifecycle *lifecycle;
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, FlutterResult> *pendingResults;
@property (nonatomic) NSUInteger nextRequestID;

+ (nullable SJInvokePlugin *)pluginForEngine:(NSObject<FlutterPluginRegistry> *)engine
                                       error:(FlutterError * _Nullable __autoreleasing *)error;

- (void)sendPayload:(NSDictionary *)payload result:(nullable FlutterResult)result;
- (void)onRequestCompleted:(NSNumber *)requestID value:(nullable id)value;
- (void)detachFromEngine;
- (void)invalidateEngine;

@end

/// macOS 没有插件 detach 回调；由引擎持有的消息处理器负责结束插件生命周期。
@interface SJInvokeMethodCallDelegate : NSObject <FlutterPlugin>

@property (nonatomic, strong) SJInvokePlugin *plugin;

@end

@implementation SJInvokeMethodCallDelegate

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    [SJInvokePlugin registerWithRegistrar:registrar];
}

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
    [self.plugin handleMethodCall:call result:result];
}

- (void)dealloc {
    [_plugin detachFromEngine];
}

@end

@implementation SJInvokePlugin

#pragma mark - Registration

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    [SJMainThread sync:^{
        id<FlutterBinaryMessenger> messenger = registrar.messenger;
        if (!messenger) {
            return;
        }
        FlutterMethodChannel *methodChannel = [FlutterMethodChannel methodChannelWithName:@"sijia_invoke/MethodChannel"
                                                                          binaryMessenger:messenger];
        SJInvokePlugin *pluginInstance = [[SJInvokePlugin alloc] initWithRegistrar:registrar
                                                              flutterMethodChannel:methodChannel];
        if (!pluginInstance) {
            return;
        }
        SJInvokeMethodCallDelegate *delegate = [[SJInvokeMethodCallDelegate alloc] init];
        delegate.plugin = pluginInstance;
        // Replacing the handler releases the old delegate and completes its pending
        // results. A completion may register again; do not publish over that new instance.
        [registrar publish:pluginInstance];
        [registrar addMethodCallDelegate:delegate channel:methodChannel];
    }];
}

#pragma mark - Native to Dart

+ (void)invokeFlutterEngine:(NSObject<FlutterPluginRegistry> *)engine
                      clazz:(NSString *)clazz
                     method:(NSString *)method
                  arguments:(NSDictionary *)arguments
                     result:(FlutterResult _Nullable)result {
    NSDictionary *payload = SJInvokePayload(clazz, method, arguments);
    FlutterResult callback = [result copy];
    [SJMainThread run:^{
        if (!payload) {
            if (callback) {
                callback(SJInvokeInvalidArgumentsError());
            }
            return;
        }
        FlutterError *error = nil;
        SJInvokePlugin *plugin = [self pluginForEngine:engine error:&error];
        if (!plugin) {
            if (callback) {
                callback(error);
            }
            return;
        }
        [plugin sendPayload:payload result:callback];
    }];
}

+ (SJInvokePlugin * _Nullable)pluginForEngine:(NSObject<FlutterPluginRegistry> *)engine
                                        error:(FlutterError * _Nullable __autoreleasing *)error {
    if (!engine) {
        if (error) {
            *error = [FlutterError errorWithCode:@"sijia_invoke_invalid_arguments"
                                         message:@"A target Flutter engine is required."
                                         details:nil];
        }
        return nil;
    }

    id published = [engine valuePublishedByPlugin:SJInvokePluginKey];
    if ([published isKindOfClass:SJInvokePlugin.class]) {
        return published;
    }
    if (error) {
        *error = [FlutterError errorWithCode:@"sijia_invoke_engine_not_registered"
                                     message:@"The selected Flutter engine has not registered SJInvokePlugin."
                                     details:nil];
    }
    return nil;
}

#pragma mark - Lifecycle

- (instancetype)initWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar
             flutterMethodChannel:(FlutterMethodChannel *)methodChannel {
    self = [super init];
    if (self) {
        self.flutterMethodChannel = methodChannel;
        self.pendingResults = [NSMutableDictionary dictionary];
        self.lifecycle = [[SJFlutterLifecycle alloc] initWithAppBackgroundListener:nil
                                                            pageLifecycleListener:nil];
        __weak SJInvokePlugin *weakSelf = self;
        self.lifecycle.engineDetachedListener = ^{
            [weakSelf invalidateEngine];
        };
        [self.lifecycle onAttachedToEngine:registrar];
        if (!self.lifecycle.isEngineAttached) {
            self.flutterMethodChannel = nil;
            return nil;
        }
        [[SJInvoke shared] addFlutterPlugin:self];
    }
    return self;
}

- (void)detachFromEngine {
    [SJMainThread run:^{
        NSObject<FlutterPluginRegistrar> *binding = self.lifecycle.engineBinding;
        if (binding) {
            [self.lifecycle onDetachedFromEngine:binding];
        } else {
            [self invalidateEngine];
        }
    }];
}

- (void)invalidateEngine {
    [[SJInvoke shared] removeFlutterPlugin:self];
    self.flutterMethodChannel = nil;
    NSArray<FlutterResult> *callbacks = self.pendingResults.allValues;
    [self.pendingResults removeAllObjects];
    FlutterError *error = SJInvokeDetachedError();
    for (FlutterResult callback in callbacks) {
        @try {
            callback(error);
        } @catch (NSException *exception) {
            NSLog(@"SJInvokePlugin detach result failed: %@", exception);
        }
    }
}

#pragma mark - Dart call Native

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
    if (!self.lifecycle.isEngineAttached) {
        result(SJInvokeDetachedError());
        return;
    }
    if ([@"invoke" isEqualToString:call.method]) {
        NSString *clazz = [SJArgumentParser getStringFromArgs:call.arguments key:@"clazz" value:@""];
        NSString *method = [SJArgumentParser getStringFromArgs:call.arguments key:@"method" value:@""];
        NSDictionary *arguments = [SJArgumentParser getDictionaryFromArgs:call.arguments key:@"arguments"];
        [[SJMethodChannelRegistrar shared] handle:clazz
                                           method:method
                                        arguments:arguments
                                           source:self
                                           result:result];
    } else {
        result(FlutterMethodNotImplemented);
    }
}

#pragma mark - Native call Dart

- (void)invokeFlutterClazz:(NSString *)clazz
                    method:(NSString *)method
                 arguments:(NSDictionary *)arguments
                    result:(FlutterResult _Nullable)result {
    NSDictionary *payload = SJInvokePayload(clazz, method, arguments);
    FlutterResult callback = [result copy];
    [SJMainThread run:^{
        if (!payload) {
            if (callback) {
                callback(SJInvokeInvalidArgumentsError());
            }
            return;
        }

        [self sendPayload:payload result:callback];
    }];
}

#pragma mark - Request dispatch and completion

- (void)sendPayload:(NSDictionary *)payload result:(FlutterResult _Nullable)result {
    FlutterMethodChannel *channel = self.flutterMethodChannel;
    if (!channel || !self.lifecycle.isEngineAttached) {
        if (result) {
            result(SJInvokeDetachedError());
        }
        return;
    }
    if (!result) {
        [channel invokeMethod:@"invoke" arguments:payload];
        return;
    }

    NSNumber *requestID = @(++self.nextRequestID);
    self.pendingResults[requestID] = [result copy];
    __weak SJInvokePlugin *weakSelf = self;
    [channel invokeMethod:@"invoke" arguments:payload result:^(id value) {
        SJInvokePlugin *plugin = weakSelf;
        [plugin onRequestCompleted:requestID value:value];
    }];
}

- (void)onRequestCompleted:(NSNumber *)requestID value:(id _Nullable)value {
    [SJMainThread run:^{
        FlutterResult callback = self.pendingResults[requestID];
        if (callback) {
            [self.pendingResults removeObjectForKey:requestID];
            callback(value);
        }
    }];
}

@end
