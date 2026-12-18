//
//  SJInvoke.m
//  sijia_invoke
//
//  Created by Sijia on 2025/4/2.
//

#import "SJInvoke.h"

@interface SJInvoke ()

@property (nonatomic, strong) NSPointerArray *pluginPointers;

@end

@implementation SJInvoke

#pragma mark - Instance

+ (instancetype)shared {
    static SJInvoke *instance;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

#pragma mark - Init

- (instancetype)init {
    self = [super init];
    if (self) {
        _pluginPointers = [NSPointerArray weakObjectsPointerArray];
    }
    return self;
}

#pragma mark - Plugins

- (void)addFlutterPlugin:(SJInvokePlugin *)plugin {
    if (plugin == nil) {
        return;
    }

    @synchronized (self.pluginPointers) {
        [self.pluginPointers compact];
        for (NSUInteger index = 0; index < self.pluginPointers.count; index++) {
            if ([self.pluginPointers pointerAtIndex:index] == (__bridge void *)plugin) {
                return;
            }
        }
        [self.pluginPointers addPointer:(__bridge void *)plugin];
    }
}

- (void)removeFlutterPlugin:(SJInvokePlugin *)plugin {
    @synchronized (self.pluginPointers) {
        for (NSUInteger index = self.pluginPointers.count; index > 0; index--) {
            void *pointer = [self.pluginPointers pointerAtIndex:index - 1];
            if (pointer == NULL || pointer == (__bridge void *)plugin) {
                [self.pluginPointers removePointerAtIndex:index - 1];
            }
        }
    }
}

- (NSArray<SJInvokePlugin *> *)getPluginList {
    NSMutableArray<SJInvokePlugin *> *list = [NSMutableArray<SJInvokePlugin *> array];
    @synchronized (self.pluginPointers) {
        [self.pluginPointers compact];
        for (NSUInteger index = 0; index < self.pluginPointers.count; index++) {
            void *pointer = [self.pluginPointers pointerAtIndex:index];
            SJInvokePlugin *plugin = (__bridge SJInvokePlugin *)pointer;
            if (plugin) {
                [list addObject:plugin];
            }
        }
    }
    return list;
}

@end
