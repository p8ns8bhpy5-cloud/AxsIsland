#pragma once

#import <Foundation/Foundation.h>

#ifdef THEOS_PACKAGE_SCHEME_ROOTHIDE
#import <roothide.h>
#else
#import <rootless.h>
#endif

static inline NSString *axs_island_resourcePath(NSString *rootfsPath) {
#ifdef THEOS_PACKAGE_SCHEME_ROOTHIDE
    return jbroot(rootfsPath);
#else
    return ROOT_PATH_NS_VAR(rootfsPath);
#endif
}

static inline NSString *axs_island_preferencesPath(void) {
    NSString *path = @"/var/mobile/Library/Preferences/com.axs.island.plist";
#ifdef THEOS_PACKAGE_SCHEME_ROOTHIDE
    return jbroot(path);
#else
    // Mobile user preferences do not use the rootless installation prefix.
    return path;
#endif
}

// 诊断心跳文件：与配置 plist 同目录，Filza 可直接查看。
// 用途：当 SpringBoard 进入安全模式、无法连接电脑取 syslog 时，仍能从该文件
// 判断 dylib 是否被注入、以及激活流程执行到了哪一步（最后一行即崩溃前阶段）。
static inline NSString *axs_island_tracePath(void) {
    NSString *dir = @"/var/mobile/Library/Preferences";
#ifdef THEOS_PACKAGE_SCHEME_ROOTHIDE
    dir = jbroot(dir);
#endif
    return [dir stringByAppendingPathComponent:@"com.axs.island.trace.log"];
}

static inline void axs_island_trace(NSString *stage) {
    @try {
        if (!stage) stage = @"";
        NSDateFormatter *fmt = [[NSDateFormatter alloc] init];
        fmt.dateFormat = @"HH:mm:ss.SSS";
        NSString *line = [NSString stringWithFormat:@"%@ %@\n",
                          [fmt stringFromDate:[NSDate date]], stage];
        NSString *path = axs_island_tracePath();
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
        if (handle) {
            [handle seekToEndOfFile];
            [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [handle closeFile];
        } else {
            [line writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }
    } @catch (NSException *e) {
        (void)e; // 诊断写入绝不能影响主流程
    }
}
