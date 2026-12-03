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
    [self.drawer showDestinations:self.response]; // A second response during opening.
}
- (void)sample:(CADisplayLink *)link {
    if (!self.opened) self.opened = self.presentedViewController;
    UIPresentationController *presentation = self.opened.presentationController;
    UIView *surface = presentation.containerView;
    if (surface && [self.view isDescendantOfView:surface]) surface = presentation.presentedView;
    CALayer *shown = surface.layer.presentationLayer;
    if (self.opened.viewIfLoaded.window && shown) {
        [self.samples addObject:@(shown.opacity)];
        CABasicAnimation *fade = (CABasicAnimation *)[surface.layer animationForKey:@"aqw.panel.open"];
        if ([fade.fromValue isEqual:@0] && [fade.toValue isEqual:@1]) self.sawOpeningFade = YES;
    }
    if (CACurrentMediaTime()-self.started < .8) return;
    [link invalidate];
    [self.drawer showDestinations:self.response]; // Refresh the displayed list.
    [self.opened.view setNeedsLayout];
    [self.opened.view layoutIfNeeded];
    BOOL monotonic = YES;
    float previous = 0;
    for (NSNumber *sample in self.samples) {
        if (sample.floatValue + .03 < previous) monotonic = NO;
        previous = sample.floatValue;
    }
    BOOL samePanel = self.opened && self.presentedViewController == self.opened;
    BOOL replay = [surface.layer animationForKey:@"aqw.panel.open"] != nil;
    BOOL passed = self.sawOpeningFade && monotonic && previous >= .99 && samePanel && !replay;
    [self.results addObject:@{@"panel":self.response[@"mode"], @"opacity":self.samples, @"passed":@(passed),
        @"sawFade":@(self.sawOpeningFade), @"samePanel":@(samePanel), @"replayedOnRefresh":@(replay),
        @"reduceMotion":@(UIAccessibilityIsReduceMotionEnabled())}];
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
