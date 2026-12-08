#import "AxsIslandRuntime.h"
#import <objc/message.h>

@implementation AxsIslandRuntime

+ (Class)axs_island_classNamed:(NSString *)name {
    if (name.length == 0) return nil;
    return NSClassFromString(name);
}

+ (BOOL)axs_island_classExists:(NSString *)name {
    return [self axs_island_classNamed:name] != nil;
}

+ (id)axs_island_sharedInstance:(NSString *)className {
    Class cls = [self axs_island_classNamed:className];
    if (!cls) return nil;
    NSArray<NSString *> *sels = @[
        @"sharedInstance", @"sharedActivityManager", @"sharedManager",
        @"defaultManager", @"sharedController", @"shared", @"sharedResource"
    ];
    for (NSString *selName in sels) {
        SEL sel = NSSelectorFromString(selName);
        if ([cls respondsToSelector:sel]) {
            id obj = [self axs_island_invokeClass:className sel:sel args:@[]];
            if (obj) return obj;
        }
    }
    return nil;
}

+ (BOOL)axs_island_responds:(id)obj sel:(SEL)sel {
    return obj && sel && [obj respondsToSelector:sel];
}

+ (id)axs_island_call:(id)obj sel:(SEL)sel {
    return [self axs_island_invoke:obj sel:sel args:@[]];
}

+ (id)axs_island_call:(id)obj sel:(SEL)sel arg:(id)arg {
    return [self axs_island_invoke:obj sel:sel args:arg ? @[arg] : @[]];
}

+ (id)axs_island_call:(id)obj sel:(SEL)sel arg1:(id)arg1 arg2:(id)arg2 {
    NSMutableArray *args = [NSMutableArray array];
    if (arg1) [args addObject:arg1];
    if (arg2) [args addObject:arg2];
    return [self axs_island_invoke:obj sel:sel args:args];
}

+ (BOOL)axs_island_bool:(id)obj sel:(SEL)sel {
    id result = [self axs_island_invoke:obj sel:sel args:@[]];
    return [result respondsToSelector:@selector(boolValue)] ? [result boolValue] : NO;
}

+ (NSInteger)axs_island_integer:(id)obj sel:(SEL)sel {
    id result = [self axs_island_invoke:obj sel:sel args:@[]];
    return [result respondsToSelector:@selector(integerValue)] ? [result integerValue] : 0;
}

+ (double)axs_island_double:(id)obj sel:(SEL)sel {
    id result = [self axs_island_invoke:obj sel:sel args:@[]];
    return [result respondsToSelector:@selector(doubleValue)] ? [result doubleValue] : 0;
}

#pragma mark - NSInvocation core

+ (void)axs_island_setArgument:(NSInvocation *)inv atIndex:(NSUInteger)index type:(const char *)type value:(id)value {
    if (!type) return;
    if (strcmp(type, @encode(id)) == 0 || strcmp(type, "@") == 0) {
        id arg = value == (id)kCFNull ? nil : value;
        [inv setArgument:&arg atIndex:index];
    } else if (strcmp(type, ":") == 0) {
        SEL sel = [value isKindOfClass:[NSString class]] ? NSSelectorFromString(value) : NULL;
        [inv setArgument:&sel atIndex:index];
    } else if (strcmp(type, @encode(BOOL)) == 0 || strcmp(type, "c") == 0 || strcmp(type, "B") == 0) {
        BOOL v = [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO;
        [inv setArgument:&v atIndex:index];
    } else if (strcmp(type, @encode(char)) == 0) {
        char v = (char)([value respondsToSelector:@selector(intValue)] ? [value intValue] : 0);
        [inv setArgument:&v atIndex:index];
    } else if (strcmp(type, @encode(int)) == 0 || strcmp(type, "i") == 0) {
        int v = [value respondsToSelector:@selector(intValue)] ? [value intValue] : 0;
        [inv setArgument:&v atIndex:index];
    } else if (strcmp(type, @encode(NSInteger)) == 0 || strcmp(type, "q") == 0 || strcmp(type, "l") == 0) {
        NSInteger v = [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0;
        [inv setArgument:&v atIndex:index];
    } else if (strcmp(type, @encode(NSUInteger)) == 0 || strcmp(type, "Q") == 0 || strcmp(type, "L") == 0) {
        NSUInteger v = [value respondsToSelector:@selector(unsignedIntegerValue)] ? [value unsignedIntegerValue] : 0;
        [inv setArgument:&v atIndex:index];
    } else if (strcmp(type, @encode(double)) == 0 || strcmp(type, "d") == 0) {
        double v = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0;
        [inv setArgument:&v atIndex:index];
    } else if (strcmp(type, @encode(float)) == 0 || strcmp(type, "f") == 0) {
        float v = [value respondsToSelector:@selector(floatValue)] ? [value floatValue] : 0;
        [inv setArgument:&v atIndex:index];
    } else {
        // 结构体 / 指针等第一版不支持，传 0 / NULL。
        NSUInteger zero = 0;
        [inv setArgument:&zero atIndex:index];
    }
}

+ (id)axs_island_returnValue:(NSInvocation *)inv type:(const char *)type {
    if (!type || strcmp(type, "v") == 0) return nil;
    if (strcmp(type, @encode(id)) == 0 || strcmp(type, "@") == 0) {
        __unsafe_unretained id raw = nil;
        [inv getReturnValue:&raw];
        return raw;
    }
    if (strcmp(type, @encode(BOOL)) == 0 || strcmp(type, "c") == 0 || strcmp(type, "B") == 0) {
        BOOL v = NO;
        [inv getReturnValue:&v];
        return @(v);
    }
    if (strcmp(type, @encode(NSInteger)) == 0 || strcmp(type, "q") == 0 || strcmp(type, "l") == 0) {
        NSInteger v = 0;
        [inv getReturnValue:&v];
        return @(v);
    }
    if (strcmp(type, @encode(NSUInteger)) == 0 || strcmp(type, "Q") == 0 || strcmp(type, "L") == 0) {
        NSUInteger v = 0;
        [inv getReturnValue:&v];
        return @(v);
    }
    if (strcmp(type, @encode(int)) == 0 || strcmp(type, "i") == 0) {
        int v = 0;
        [inv getReturnValue:&v];
        return @(v);
    }
    if (strcmp(type, @encode(double)) == 0 || strcmp(type, "d") == 0) {
        double v = 0;
        [inv getReturnValue:&v];
        return @(v);
    }
    if (strcmp(type, @encode(float)) == 0 || strcmp(type, "f") == 0) {
        float v = 0;
        [inv getReturnValue:&v];
        return @(v);
    }
    // 结构体返回值（如 CGSize）不支持，返回 nil。
    return nil;
}

+ (id)axs_island_invoke:(id)obj sel:(SEL)sel args:(NSArray *)args {
    if (!obj || !sel) return nil;
    if (![obj respondsToSelector:sel]) return nil;
    NSMethodSignature *sig = [obj methodSignatureForSelector:sel];
    if (!sig) return nil;
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = obj;
    inv.selector = sel;
    inv.retainsArguments = YES;
    NSUInteger argCount = sig.numberOfArguments;
    for (NSUInteger i = 2; i < argCount; i++) {
        NSUInteger idx = i - 2;
        const char *type = [sig getArgumentTypeAtIndex:i];
        id value = idx < args.count ? args[idx] : nil;
        [self axs_island_setArgument:inv atIndex:i type:type value:value];
    }
    [inv invoke];
    return [self axs_island_returnValue:inv type:sig.methodReturnType];
}

+ (id)axs_island_invokeClass:(NSString *)className sel:(SEL)sel args:(NSArray *)args {
    Class cls = [self axs_island_classNamed:className];
    if (!cls || !sel) return nil;
    if (![cls respondsToSelector:sel]) return nil;
    NSMethodSignature *sig = [cls methodSignatureForSelector:sel];
    if (!sig) return nil;
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = cls;
    inv.selector = sel;
    inv.retainsArguments = YES;
    NSUInteger argCount = sig.numberOfArguments;
    for (NSUInteger i = 2; i < argCount; i++) {
        NSUInteger idx = i - 2;
        const char *type = [sig getArgumentTypeAtIndex:i];
        id value = idx < args.count ? args[idx] : nil;
        [self axs_island_setArgument:inv atIndex:i type:type value:value];
    }
    [inv invoke];
    return [self axs_island_returnValue:inv type:sig.methodReturnType];
}

+ (id)axs_island_allocInit:(NSString *)className initSel:(SEL)initSel args:(NSArray *)args {
    Class cls = [self axs_island_classNamed:className];
    if (!cls || !initSel) return nil;
    id allocated = [cls alloc];
    if (!allocated) return nil;
    if (![allocated respondsToSelector:initSel]) return nil;
    NSMethodSignature *sig = [allocated methodSignatureForSelector:initSel];
    if (!sig) return nil;
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = allocated;
    inv.selector = initSel;
    inv.retainsArguments = YES;
    NSUInteger argCount = sig.numberOfArguments;
    for (NSUInteger i = 2; i < argCount; i++) {
        NSUInteger idx = i - 2;
        const char *type = [sig getArgumentTypeAtIndex:i];
        id value = idx < args.count ? args[idx] : nil;
        [self axs_island_setArgument:inv atIndex:i type:type value:value];
    }
    [inv invoke];
    __unsafe_unretained id raw = nil;
    [inv getReturnValue:&raw];
    // init 族返回 +1，转移给 ARC。
    return (__bridge_transfer id)raw;
}

@end
