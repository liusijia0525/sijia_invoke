//
//  SJInvokeChannel.m
//  sijia_invoke
//
//  Created by Sijia on 2024/4/12.
//

#import "SJInvokeChannel.h"
#include <string.h>

static BOOL SJInvokeMethodIsInFamily(const char *method, const char *family) {
    if (method == NULL) {
        return NO;
    }
    while (*method == '_') {
        method++;
    }
    size_t length = strlen(family);
    if (strncmp(method, family, length) != 0) {
        return NO;
    }
    char next = method[length];
    return next < 'a' || next > 'z';
}

@interface SJInvokeChannel()

@property (nonatomic, copy) NSString *name;

@end

@implementation SJInvokeChannel

#pragma mark - 初始化

- (instancetype)initWithName:(NSString *)name {
    self = [super init];
    if (self) {
        _name = [name copy];
    }
    return self;
}

#pragma mark - 返回值所有权

- (BOOL)returnsRetainedForMethod:(NSString *)method {
    const char *name = method.UTF8String;
    return SJInvokeMethodIsInFamily(name, "alloc") ||
           SJInvokeMethodIsInFamily(name, "new") ||
           SJInvokeMethodIsInFamily(name, "copy") ||
           SJInvokeMethodIsInFamily(name, "mutableCopy");
}

#pragma mark - SJInvokeHandler

- (NSDictionary * _Nullable)onMethodCall:(NSString *)method
                               arguments:(NSDictionary *)arguments {
    return @{@"Error": @"请重写<SJInvokeHandler>方法！"};
}

@end
