#import "AxsIslandActivity.h"

@implementation AxsIslandActivity

+ (instancetype)axs_island_activityWithKind:(AxsIslandActivityKind)kind
                      identifier:(NSString *)identifier
                           title:(NSString *)title
                        subtitle:(NSString *)subtitle
                            icon:(UIImage *)icon {
    AxsIslandActivity *a = [[self alloc] init];
    a.kind = kind;
    a.identifier = identifier ?: [NSString stringWithFormat:@"kind-%ld", (long)kind];
    a.title = title ?: @"";
    a.subtitle = subtitle ?: @"";
    a.shortText = @"";
    a.hostedContentSize = CGSizeZero;
    a.icon = icon;
    a.persistent = NO;
    a.duration = 3.5;
    a.preferExpanded = NO;
    return a;
}

@end
