// Simulator-only test application. Exercise the real rail and popover presentation
// with fixed list responses, and sample the displayed opacity on each screen refresh.
#import "BotDrawer.h"
#import <QuartzCore/QuartzCore.h>

void AQWLayoutMargins(UIView *game) {} // This host has no AIR canvas.

@interface MapPanelProbe : UIViewController
@property(nonatomic,strong) AQWBotDrawer *drawer;
@property(nonatomic,strong) CADisplayLink *displayLink;
@property(nonatomic,strong) NSMutableArray *results, *samples;
@property(nonatomic,strong) NSDictionary *response;
@property(nonatomic,strong) UIViewController *opened;
@property(nonatomic) CFTimeInterval started;
@property(nonatomic) BOOL sawOpeningFade;
@property(nonatomic) BOOL refreshed, replayed;
@property(nonatomic) NSUInteger framesAfterRefresh;
@end

@implementation MapPanelProbe
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.drawer) return;
    self.view.backgroundColor = UIColor.darkGrayColor;
    self.results = [NSMutableArray array];
    __weak MapPanelProbe *probe = self;
    self.drawer = [[AQWBotDrawer alloc] initWithFrame:self.view.bounds command:^(NSDictionary *request) {
        if ([request[@"action"] isEqual:probe.response[@"mode"]])
            [probe.drawer showDestinations:probe.response];
    }];
    [self.view addSubview:self.drawer];
    [self.drawer showBag:@{@"session":@1, @"classes":@[]}];
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(hostReady:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)hostReady:(CADisplayLink *)link {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive || !self.view.window) return;
    [link invalidate];
    dispatch_async(dispatch_get_main_queue(), ^{ [self openNextPanel]; });
}
- (void)openNextPanel {
    BOOL mobs = self.results.count % 2 == 0;
    NSString *title = mobs ? @"Mobs" : @"Marks";
    self.response = @{@"mode":mobs ? @"mobs" : @"marks", @"session":@1,
        @"location":@{@"area":@"fixture-1",@"cell":@"Enter",@"pad":@"Spawn"},
        @"rows":@[@{@"id":@"2",@"name":@"Wolf",@"cell":@"r7"}]};
    self.samples = [NSMutableArray array];
    self.sawOpeningFade = NO;
    self.refreshed = NO;
    self.replayed = NO;
    self.framesAfterRefresh = 0;
    self.started = CACurrentMediaTime();
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(sample:)];
    [self.displayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    for (UIButton *button in self.drawer.subviews) {
        if ([button isKindOfClass:UIButton.class] &&
            ([button.currentTitle isEqual:title] || [button.configuration.title isEqual:title])) {
            [button sendActionsForControlEvents:UIControlEventTouchUpInside];
            break;
        }
    }
    self.opened = self.presentedViewController;
    [self observeFadeOn:[self panelSurface]];
    [self.drawer showDestinations:self.response]; // A second response during opening.
}
- (UIView *)panelSurface {
    UIPresentationController *presentation = self.opened.presentationController;
    UIView *surface = presentation.containerView;
    if (surface && [self.view isDescendantOfView:surface]) surface = presentation.presentedView;
    return surface;
}
- (BOOL)observeFadeOn:(UIView *)surface {
    CABasicAnimation *fade = (CABasicAnimation *)[surface.layer animationForKey:@"aqw.panel.open"];
    if ([fade.fromValue isEqual:@0] && [fade.toValue isEqual:@1]) {
        self.sawOpeningFade = YES;
        if (self.refreshed) self.replayed = YES;
    }
    return fade != nil;
}
- (void)sample:(CADisplayLink *)link {
    if (!self.opened) self.opened = self.presentedViewController;
    UIView *surface = [self panelSurface];
    BOOL fading = [self observeFadeOn:surface];
    CALayer *shown = surface.layer.presentationLayer;
    BOOL visible = self.opened.viewIfLoaded.window && shown;
    if (visible)
        [self.samples addObject:@(shown.opacity)];
    BOOL timedOut = CACurrentMediaTime() - self.started > 45;
    if (!timedOut) {
        if (!visible) return;
        if (!self.refreshed) {
            // A slow simulator may deliver its first frame long after the tap.
            // Refresh only after the original animation is gone and fully opaque.
            if (fading || shown.opacity < .99 || self.samples.count < 2) return;
            self.refreshed = YES;
            [self.drawer showDestinations:self.response];
            [self.opened.view setNeedsLayout];
            [self.opened.view layoutIfNeeded];
            [self observeFadeOn:surface];
            return;
        }
        self.framesAfterRefresh++;
        if (self.framesAfterRefresh < 3) return;
    }
    [link invalidate];
    BOOL monotonic = YES;
    float previous = 0;
    for (NSNumber *sample in self.samples) {
        if (sample.floatValue + .03 < previous) monotonic = NO;
        previous = sample.floatValue;
    }
    BOOL samePanel = self.opened && self.presentedViewController == self.opened;
    BOOL passed = !timedOut && self.sawOpeningFade && monotonic && previous >= .99 && samePanel && !self.replayed;
    [self.results addObject:@{@"panel":self.response[@"mode"], @"opacity":self.samples, @"passed":@(passed),
        @"sawFade":@(self.sawOpeningFade), @"samePanel":@(samePanel), @"replayedOnRefresh":@(self.replayed),
        @"timedOut":@(timedOut), @"reduceMotion":@(UIAccessibilityIsReduceMotionEnabled())}];
    if (!passed || self.results.count == 4) {
        NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
        NSData *data = [NSJSONSerialization dataWithJSONObject:self.results options:0 error:NULL];
        [data writeToURL:[docs URLByAppendingPathComponent:@"map-panels.json"] atomically:YES];
        return;
    }
    [self dismissViewControllerAnimated:NO completion:^{
        self.opened = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ [self openNextPanel]; });
    }];
}
@end

@interface ProbeDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation ProbeDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [MapPanelProbe new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(ProbeDelegate.class)); }
}
