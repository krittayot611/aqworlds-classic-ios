#import "BotDrawer.h"
#import "SkillEditor.h"
#import "SkillSets.h"
#import <QuartzCore/QuartzCore.h>
#import "SkillTheme.h"

static UILabel *label(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *view = [UILabel new];
    view.text = text;
    view.textColor = color;
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    view.font = [[UIFontMetrics defaultMetrics] scaledFontForFont:font maximumPointSize:size + 6];
    view.adjustsFontForContentSizeCategory = YES;
    return view;
}

static UIButton *button(NSString *title, NSString *spoken, id target, SEL action) {
    UIButton *view = [UIButton buttonWithType:UIButtonTypeSystem];
    [view setTitle:title forState:UIControlStateNormal];
    [view setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    view.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    view.backgroundColor = AQWPanel();
    view.layer.cornerRadius = 10;
    view.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    view.layer.borderColor = AQWKeyline().CGColor;
    view.accessibilityLabel = spoken;
    [view addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    [view.heightAnchor constraintGreaterThanOrEqualToConstant:44].active = YES;
    return view;
}

static UIStackView *stack(NSArray<UIView *> *views, BOOL horizontal, CGFloat spacing) {
    UIStackView *view = [[UIStackView alloc] initWithArrangedSubviews:views];
    view.axis = horizontal ? UILayoutConstraintAxisHorizontal : UILayoutConstraintAxisVertical;
    view.spacing = spacing;
    return view;
}

static void revealPanel(UIView *panel) {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @0;
    fade.toValue = @1;
    fade.duration = .18;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [panel.layer addAnimation:fade forKey:@"aqw.panel.open"];
}

// UIKit installs the popover chrome during layout. Attach the fade in that
// transaction, before the panel's first frame is committed.
@interface AQWMapChoiceList : AQWChoiceList
@property(nonatomic) BOOL openingFadePending;
@end

@implementation AQWMapChoiceList
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    if (!self.openingFadePending) return;
    UIPresentationController *presentation = self.navigationController.presentationController;
    UIView *container = presentation.containerView;
    if (!container || ![self.view isDescendantOfView:container]) return;
    self.openingFadePending = NO;
    // Fade the arrow and background with the table. Keep the game visible if
    // UIKit supplies a shared container.
    UIView *game = presentation.presentingViewController.viewIfLoaded;
    UIView *panel = [game isDescendantOfView:container] ? presentation.presentedView : container;
    revealPanel(panel);
}
@end

@interface AQWBotDrawer () <UIPopoverPresentationControllerDelegate>
@property(nonatomic, copy) AQWBotCommand command;
@property(nonatomic) BOOL expanded, running, pending, autoTarget, pickingClass, travelPending;
@property(nonatomic,strong) AQWSkillSets *sets;
@property(nonatomic,strong) NSUserDefaults *preferences;
@property(nonatomic,strong) NSArray<NSDictionary *> *classes, *skillClasses;
@property(nonatomic,copy) NSString *classID, *equipped;
@property(nonatomic,strong) NSNumber *session;
@property(nonatomic,weak) UIViewController *modal;
@property(nonatomic,weak) AQWMapChoiceList *mapList;
@property(nonatomic,weak) AQWChoiceList *pendingJumpList;
@property(nonatomic,copy) NSString *requestedMapTool, *travelTool, *feedbackTool, *mapFeedback;
@property(nonatomic,strong) UIButton *handle, *mobsButton, *bookmarkButton, *run, *chooseClass, *chooseSet, *addSet, *editSet, *deleteSet;
@property(nonatomic,strong) UILabel *stateLine, *dot;
@property(nonatomic,strong) NSArray<UIButton *> *targets;
@property(nonatomic,strong) UIView *card, *dock;
@property(nonatomic,weak) UIView *gameSurface;
@property(nonatomic) CGAffineTransform originalTransform;
@property(nonatomic,strong) UIStackView *setActions;
@property(nonatomic,strong) UIScrollView *scroll;
@end

// Exercise sheet rows without interrupting the hosted game during the simulator check.
@interface AQWMapControlFixture : AQWBotDrawer
@property(nonatomic,strong) AQWChoiceList *captured;
@property(nonatomic) UIEdgeInsets testInsets;
@property(nonatomic) BOOL testCameraOnLeft;
@end
@implementation AQWMapControlFixture
- (UIEdgeInsets)safeAreaInsets { return self.testInsets; }
- (BOOL)cameraOnLeft { return self.testCameraOnLeft; }
- (void)presentTool:(UIViewController *)page {
    if (![page isKindOfClass:UINavigationController.class]) return;
    UINavigationController *nav = (UINavigationController *)page;
    self.captured = (AQWChoiceList *)nav.topViewController;
    [nav setViewControllers:@[[UIViewController new]] animated:NO];
}
@end

@implementation AQWBotDrawer
- (instancetype)initWithFrame:(CGRect)frame command:(AQWBotCommand)command {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.command = command;
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    self.preferences = prefs;
    self.autoTarget = [prefs boolForKey:@"aqw.rotation.auto"];
    self.sets = [[AQWSkillSets alloc] initWithDefaults:prefs];
    self.classes = @[];
    self.skillClasses = [self.sets classesForBag:self.classes];
    self.classID = self.skillClasses.firstObject[@"id"];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.backgroundColor = UIColor.clearColor;
    self.handle = button(@"Skills", @"Open skill automation", self, @selector(toggle:));
    self.mobsButton = button(@"Mobs", @"Mobs, jump to a monster’s location", self, @selector(mobsTapped:));
    self.bookmarkButton = button(@"Marks", @"Bookmark, save or visit a location", self, @selector(marksTapped:));
    self.dock = [UIView new];
    self.dock.backgroundColor = [AQWCharcoal() colorWithAlphaComponent:.95];
    self.dock.layer.cornerRadius = 11;
    self.dock.layer.borderWidth = 1.0 / UIScreen.mainScreen.scale;
    self.dock.layer.borderColor = AQWKeyline().CGColor;
    self.dock.userInteractionEnabled = NO;
    [self addSubview:self.dock];
    for (UIButton *control in @[self.handle,self.mobsButton,self.bookmarkButton]) {
        control.titleLabel.font = [[UIFontMetrics defaultMetrics] scaledFontForFont:
            [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold] maximumPointSize:18];
        control.titleLabel.adjustsFontForContentSizeCategory = YES;
        control.titleLabel.adjustsFontSizeToFitWidth = YES;
        control.titleLabel.minimumScaleFactor = .72;
        control.titleLabel.numberOfLines = 1;
        control.contentEdgeInsets = UIEdgeInsetsMake(0,1,0,1);
        control.backgroundColor = UIColor.clearColor;
        control.layer.cornerRadius = 9;
        control.layer.borderWidth = 0;
        control.layer.borderColor = AQWSecondary().CGColor;
        [self addSubview:control];
    }
    if (@available(iOS 15.0,*)) {
        NSArray *tiles = @[self.handle,self.mobsButton,self.bookmarkButton];
        NSArray *icons = @[@"slider.horizontal.3",@"mappin.and.ellipse",@"bookmark"];
        for (NSUInteger i=0;i<tiles.count;i++) {
            UIButton *tile=tiles[i];
            UIButtonConfiguration *config = [UIButtonConfiguration plainButtonConfiguration];
            config.title = [tile titleForState:UIControlStateNormal];
            config.image = [UIImage systemImageNamed:icons[i]];
            config.imagePlacement = NSDirectionalRectEdgeTop;
            config.imagePadding = 3;
            config.preferredSymbolConfigurationForImage = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium];
            config.baseForegroundColor = UIColor.whiteColor;
            config.contentInsets = NSDirectionalEdgeInsetsMake(2,1,2,1);
            config.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *incoming) {
                NSMutableDictionary *out = [incoming mutableCopy]; out[NSFontAttributeName] = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold]; return out;
            };
            tile.configuration = config;
        }
    }
    self.card = [UIView new];
    self.card.backgroundColor = AQWCharcoal();
    self.card.layer.cornerRadius = 18;
    self.card.layer.borderWidth = 1;
    self.card.layer.borderColor = AQWKeyline().CGColor;
    self.card.layer.shadowColor = UIColor.blackColor.CGColor;
    self.card.layer.shadowOpacity = .32;
    self.card.layer.shadowOffset = CGSizeMake(0, 4);
    self.card.layer.shadowRadius = 10;
    [self addSubview:self.card];
    UILabel *title = label(@"Skill automation", 20, UIFontWeightBold, UIColor.whiteColor);
    title.accessibilityTraits |= UIAccessibilityTraitHeader;
    UIStackView *header = stack(@[title], YES, 9);
    if (@available(iOS 13.0,*)) {
        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"slider.horizontal.3"]];
        icon.contentMode = UIViewContentModeScaleAspectFit; icon.tintColor = AQWSilver();
        [icon.widthAnchor constraintEqualToConstant:22].active = YES;
        [icon.heightAnchor constraintEqualToConstant:22].active = YES;
        [header insertArrangedSubview:icon atIndex:0];
    }
    header.alignment = UIStackViewAlignmentCenter;
    self.dot = label(@"●", 12, UIFontWeightBold, AQWSecondary());
    self.dot.isAccessibilityElement = NO;
    [self.dot setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    self.stateLine = label(@"Ready", 14, UIFontWeightSemibold, AQWSecondary());
    self.stateLine.numberOfLines = 2;
    UIStackView *status = stack(@[self.dot,self.stateLine], YES, 7);
    UIButton *selected = button(@"Selected", @"Use the selected monster", self, @selector(targetTapped:));
    UIButton *room = button(@"Auto in room", @"Find a monster in this room", self, @selector(targetTapped:));
    room.tag = 1;
    self.targets = @[selected,room];
    UIStackView *targetRow = stack(self.targets, YES, 6);
    targetRow.distribution = UIStackViewDistributionFillEqually;

    self.chooseClass = button(@"Choose class", @"Choose class", self, @selector(classTapped:));
    self.chooseSet = button(@"Choose set", @"Choose saved skill set", self, @selector(setTapped:));
    for (UIButton *b in @[self.chooseClass,self.chooseSet]) {
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        b.contentEdgeInsets = UIEdgeInsetsMake(0,12,0,12);
        b.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    }
    self.addSet = button(@"＋ Add", @"Add skill set", self, @selector(addTapped:));
    self.editSet = button(@"Edit", @"Edit skill set", self, @selector(editTapped:));
    self.deleteSet = button(@"Delete", @"Delete selected skill set", self, @selector(deleteTapped:));
    [self.deleteSet setTitleColor:AQWStopColor() forState:UIControlStateNormal];
    UIStackView *actions = stack(@[self.addSet,self.editSet,self.deleteSet], YES, 5);
    actions.distribution = UIStackViewDistributionFillEqually;
    self.setActions = actions;
    UIStackView *body = stack(@[label(@"Bag class",13,UIFontWeightSemibold,AQWSecondary()),self.chooseClass,
        label(@"Skill set",13,UIFontWeightSemibold,AQWSecondary()),self.chooseSet,actions,
        label(@"Target",13,UIFontWeightSemibold,AQWSecondary()),targetRow],NO,5);
    self.scroll = [UIScrollView new];
    self.scroll.showsHorizontalScrollIndicator = NO;
    self.scroll.indicatorStyle = UIScrollViewIndicatorStyleWhite;
    [self.scroll addSubview:body];
    body.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [body.topAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.topAnchor],
        [body.leadingAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.leadingAnchor],
        [body.trailingAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.trailingAnchor],
        [body.bottomAnchor constraintEqualToAnchor:self.scroll.contentLayoutGuide.bottomAnchor],
        [body.widthAnchor constraintEqualToAnchor:self.scroll.frameLayoutGuide.widthAnchor]
    ]];
    self.run = button(@"Start rotation", @"Start rotation", self, @selector(runTapped:));
    self.run.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    UIStackView *content = stack(@[header,status,self.scroll,self.run], NO, 8);
    [self.card addSubview:content];
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:self.card.topAnchor constant:12],
        [content.leadingAnchor constraintEqualToAnchor:self.card.leadingAnchor constant:14],
        [content.trailingAnchor constraintEqualToAnchor:self.card.trailingAnchor constant:-14],
        [content.bottomAnchor constraintEqualToAnchor:self.card.bottomAnchor constant:-12]
    ]];
    [self refresh];
    return self;
}

- (void)refresh {
    BOOL configurable = !self.running && !self.pending;
    self.card.hidden = !self.expanded;
    NSDictionary *profile = [self.sets selectedFor:self.classID];
    NSString *name = [self displayNameForClass:self.classID];
    BOOL owned = [self className:self.classID] != nil;
    BOOL canStart = owned && profile && self.session;
    self.handle.accessibilityLabel = self.expanded ? @"Close skill automation" : @"Open skill automation";
    self.handle.accessibilityValue = self.running ? @"Running" : @"Stopped";
    self.handle.accessibilityTraits = UIAccessibilityTraitButton | (self.expanded ? UIAccessibilityTraitSelected : 0);
    self.handle.backgroundColor = self.expanded ? AQWPanel() : UIColor.clearColor;
    [self.handle setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    self.handle.layer.borderColor = (self.running ? AQWSilver() : AQWSecondary()).CGColor;
    self.dot.text = self.running ? @"●" : @"○";
    self.dot.textColor = self.running ? AQWSilver() : AQWSecondary();
    for (UIButton *b in self.targets) {
        BOOL active = (b.tag == (NSInteger)self.autoTarget);
        b.enabled = configurable;
        b.backgroundColor = active ? AQWSilver() : AQWPanel();
        [b setTitleColor:active ? AQWCharcoal() : AQWSecondary() forState:UIControlStateNormal];
        b.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
    }
    [self.chooseClass setTitle:name.length ? [name stringByAppendingString:@"  ▾"] : @"No classes" forState:UIControlStateNormal];
    self.chooseClass.accessibilityValue = name;
    [self.chooseSet setTitle:profile ? [profile[@"name"] stringByAppendingString:@"  ▾"] : @"No saved sets" forState:UIControlStateNormal];
    self.chooseSet.accessibilityValue = profile[@"name"];
    self.chooseClass.enabled = configurable && self.skillClasses.count > 0;
    self.chooseSet.enabled = configurable && profile;
    self.addSet.enabled = configurable && self.skillClasses.count > 0;
    self.setActions.hidden = self.skillClasses.count == 0 || self.running;
    self.editSet.enabled = self.deleteSet.enabled = configurable && profile;
    for (UIButton *b in @[self.chooseClass,self.chooseSet,self.addSet,self.editSet,self.deleteSet]) b.alpha = b.enabled ? 1 : .48;
    NSString *verb = self.running ? @"Stop" : [self.classID isEqual:self.equipped] || !name ? @"Start" : @"Equip & start";
    if (!self.running && name && !owned) verb = @"Class not in bag";
    NSString *symbol = self.running ? @"■" : @"▶";
    NSString *buttonTitle = self.pending ? @"One moment…" : [NSString stringWithFormat:@"%@  %@",symbol,verb];
    [self.run setTitle:buttonTitle forState:UIControlStateNormal];
    self.run.accessibilityLabel = verb;
    {
        UIButton *control = self.run;
        control.backgroundColor = self.running ? AQWPanel() : AQWSilver();
        control.layer.borderColor = AQWSilver().CGColor;
        control.layer.borderWidth = self.running ? 1 : 0;
        [control setTitleColor:self.running ? AQWSilver() : AQWCharcoal() forState:UIControlStateNormal];
    }
    self.run.enabled = !self.pending && (self.running || canStart);
    self.run.alpha = self.run.enabled ? 1 : .48;
    [self setNeedsLayout];
}

- (void)attachBesideGame:(UIView *)game {
    UIView *container=game.superview;
    if (!container) return;
    if (self.superview != container || self.gameSurface != game) {
        [self removeFromSuperview];
        self.originalTransform=game.transform;
        self.gameSurface=game;
        self.frame=container.bounds;
        [container insertSubview:self aboveSubview:game];
    }
    [self setNeedsLayout];
    [self layoutIfNeeded];
}
- (void)removeFromSuperview {
    if (self.gameSurface) {
        self.gameSurface.transform = self.originalTransform;
        AQWLayoutMargins(self.gameSurface);
    }
    self.gameSurface=nil;
    [super removeFromSuperview];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    NSNotificationCenter *events = NSNotificationCenter.defaultCenter;
    [events removeObserver:self name:UIDeviceOrientationDidChangeNotification object:nil];
    if (self.window)
        [events addObserver:self selector:@selector(deviceRotated:) name:UIDeviceOrientationDidChangeNotification object:nil];
}
- (void)deviceRotated:(NSNotification *)note {
    [self setNeedsLayout];
    __weak AQWBotDrawer *drawer = self;
    // Rotating between landscapes can leave the bounds and both insets unchanged.
    [self.window.rootViewController.transitionCoordinator animateAlongsideTransition:nil
        completion:^(id<UIViewControllerTransitionCoordinatorContext> context){ [drawer setNeedsLayout]; }];
}
- (BOOL)cameraOnLeft {
    if (self.traitCollection.userInterfaceIdiom != UIUserInterfaceIdiomPhone) return NO;
    UIInterfaceOrientation orientation;
    if (@available(iOS 13.0,*)) orientation = self.window.windowScene.interfaceOrientation;
    else orientation = UIApplication.sharedApplication.statusBarOrientation;
    return orientation == UIInterfaceOrientationLandscapeRight;
}
- (CGFloat)rightGutterEdge {
    // Mirrored landscape insets include the camera on both ends. At mid-height
    // the opposite end can use the entire margin between the canvas and bezel.
    return CGRectGetMaxX(self.bounds) - (self.cameraOnLeft ? 0 : self.safeAreaInsets.right);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect safe = UIEdgeInsetsInsetRect(self.bounds, self.safeAreaInsets);
    if (CGRectIsEmpty(safe)) return;
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat scale = MIN(width/960.,height/550.);
    CGFloat right = self.rightGutterEdge, top = CGRectGetMinY(safe)+2, bottom = CGRectGetMaxY(safe)-2;
    CGFloat sideSpace = right - (width+960.*scale)/2;
    CGFloat topSpace = (height-550.*scale)/2 - top;
    CGFloat bottomSpace = bottom - (height+550.*scale)/2;
    // Use an existing letterbox first. Only a screen with no safe gutter needs
    // two equal side margins. Opening an overlay never changes this geometry.
    BOOL horizontal = sideSpace < 50 && MAX(topSpace,bottomSpace) >= 50;
    CGFloat tileWidth = horizontal ? 52 : MAX(44,MIN(52,sideSpace-20));
    CGFloat dockWidth = horizontal ? 3*tileWidth+8 : tileWidth+4;
    CGFloat dockHeight = horizontal ? 48 : 140;
    BOOL atBottom = horizontal && topSpace < 50;
    // Keep at least eight points clear on either side of the vertical rail.
    CGFloat fit = horizontal ? scale : MIN(scale,2*MAX(1,right-dockWidth-16-width/2)/960.);
    CGFloat gameRight = (width+960.*fit)/2;
    CGFloat gameTop = (height-550.*fit)/2, gameBottom = height-gameTop;
    CGFloat dockX = (gameRight+right-dockWidth)/2;
    CGFloat dockY = MIN(MAX((height-dockHeight)/2,CGRectGetMinY(safe)),CGRectGetMaxY(safe)-dockHeight);
    if (horizontal) {
        dockX = CGRectGetMaxX(safe)-12-dockWidth;
        CGFloat bandMiddle = atBottom ? (gameBottom+CGRectGetMaxY(safe))/2 : (CGRectGetMinY(safe)+gameTop)/2;
        dockY = bandMiddle-dockHeight/2;
    }
    self.dock.frame = CGRectMake(dockX,dockY,dockWidth,dockHeight);
    CGFloat x = dockX+2, y = dockY+2;
    for (UIButton *control in @[self.handle,self.mobsButton,self.bookmarkButton]) {
        control.frame = CGRectMake(x,y,tileWidth,44);
        if (horizontal) x += tileWidth+2;
        else y += 46;
    }

    CGFloat panelRight = horizontal ? CGRectGetMaxX(self.dock.frame) : dockX-4;
    CGFloat panelTop = horizontal && !atBottom ? CGRectGetMaxY(self.dock.frame)+4 : top;
    CGFloat panelBottom = atBottom ? dockY-4 : bottom;
    CGFloat panelWidth = MIN(CGRectGetWidth(safe) >= 900 ? 286 : 248,panelRight-CGRectGetMinX(safe)-2);
    CGFloat panelHeight = MIN(376,panelBottom-panelTop);
    CGFloat panelY = horizontal ? (atBottom ? panelBottom-panelHeight : panelTop) : CGRectGetMidY(safe)-panelHeight/2;
    self.card.frame = CGRectMake(panelRight-panelWidth,panelY,panelWidth,panelHeight);

    UIView *game = self.gameSurface;
    if (game && !CGRectIsEmpty(game.bounds)) {
        CGFloat original = MIN(CGRectGetWidth(game.bounds)/960.,CGRectGetHeight(game.bounds)/550.);
        CGFloat factor = MIN(1.,fit/original);
        CGAffineTransform transform = CGAffineTransformScale(self.originalTransform,factor,factor);
        if (!CGAffineTransformEqualToTransform(transform,game.transform)) game.transform = transform;
        AQWLayoutMargins(game);
    }
}

// Transparent pixels around the controls belong to the game.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
- (void)setExpanded:(BOOL)expanded {
    BOOL changed = _expanded != expanded;
    _expanded = expanded;
    [self refresh];
    if (expanded && changed) {
        self.command(@{@"action":@"bag"});
        self.requestedMapTool = nil;
        if (UIView.areAnimationsEnabled) revealPanel(self.card);
    }
    if (changed && self.window)
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification,expanded ? self.chooseClass : self.handle);
}
- (void)toggle:(id)sender { [self setExpanded:!self.expanded]; }
- (void)targetTapped:(UIButton *)sender {
    self.autoTarget = sender.tag == 1;
    [NSUserDefaults.standardUserDefaults setBool:self.autoTarget forKey:@"aqw.rotation.auto"];
    [self refresh];
}
- (NSString *)className:(NSString *)key {
    for (NSDictionary *entry in self.classes) if ([entry[@"id"] isEqual:key]) return entry[@"name"];
    return nil;
}
- (NSString *)displayNameForClass:(NSString *)key {
    for (NSDictionary *entry in self.skillClasses) if ([entry[@"id"] isEqual:key]) return entry[@"name"];
    return nil;
}
- (NSString *)defaultClassID {
    return [self className:self.equipped] ? self.equipped : self.skillClasses.firstObject[@"id"];
}
- (BOOL)isCurrentSession:(NSNumber *)session {
    return self.session == session || [self.session isEqual:session];
}
- (void)showBag:(NSDictionary *)bag {
    if (![bag[@"classes"] isKindOfClass:NSArray.class] || ![bag[@"session"] isKindOfClass:NSNumber.class]) return;
    BOOL changed = ![self.session isEqual:bag[@"session"]];
    BOOL listChanged = ![self.classes isEqual:bag[@"classes"]];
    self.session = bag[@"session"]; self.classes = bag[@"classes"]; self.equipped = bag[@"equipped"];
    if ([self className:self.equipped]) [self.sets migrateLegacyForEquipped:self.equipped];
    self.skillClasses = [self.sets classesForBag:self.classes];
    for (NSDictionary *entry in self.classes) {
        NSArray *names = entry[@"skills"];
        if (names.count != 4) continue;
        NSString *key = [@"aqw.skills.names." stringByAppendingString:entry[@"id"]];
        if (![names isEqual:[self.preferences arrayForKey:key]])
            [self.preferences setObject:names forKey:key];
    }
    BOOL lost = ![self displayNameForClass:self.classID];
    if (changed || (!self.mapList && (lost || (listChanged && self.pickingClass)))) {
        if (self.modal.presentingViewController) [self.modal dismissViewControllerAnimated:NO completion:nil];
        self.modal = nil; self.mapList = nil; self.pickingClass = NO;
        if (changed) self.requestedMapTool = nil;
    }
    if (changed) { self.mapFeedback=nil; self.feedbackTool=nil; self.travelTool=nil; self.pendingJumpList=nil; self.travelPending=NO; }
    if (changed || lost) {
        self.classID = [self defaultClassID];
        self.pending = NO;
        self.stateLine.text = self.skillClasses.count ? @"Sets shared on this device" : @"Enter a map to see your classes";
    }
    [self refresh];
}
- (void)presentTool:(UIViewController *)vc {
    UIViewController *host = self.window.rootViewController;
    if (!host || host.presentedViewController) return;
    if ([vc isKindOfClass:UINavigationController.class]) {
        CGRect safe = UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets);
        vc.modalPresentationStyle = UIModalPresentationPopover;
        vc.preferredContentSize = CGSizeMake(MIN(CGRectGetWidth(safe)*.78,410),MIN(CGRectGetHeight(safe)-12,510));
        UIPopoverPresentationController *pop = vc.popoverPresentationController;
        UIButton *anchor = self.expanded ? self.handle : [self.requestedMapTool isEqual:@"mobs"] ? self.mobsButton : self.bookmarkButton;
        pop.sourceView = anchor; pop.sourceRect = anchor.bounds;
        pop.permittedArrowDirections = UIPopoverArrowDirectionRight | UIPopoverArrowDirectionUp | UIPopoverArrowDirectionDown;
        pop.backgroundColor = AQWCharcoal(); pop.delegate = self;
    }
    self.modal = vc;
    BOOL mapPanel = vc == self.mapList.navigationController;
    if (mapPanel) self.mapList.openingFadePending = UIView.areAnimationsEnabled;
    [host presentViewController:vc animated:!mapPanel completion:nil];
}
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller {
    return UIModalPresentationNone;
}
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller
                                                              traitCollection:(UITraitCollection *)traits {
    return [self adaptivePresentationStyleForPresentationController:controller];
}
- (void)pickClassThen:(void (^)(void))next {
    if (self.running || self.pending || !self.skillClasses.count) return;
    NSNumber *session = self.session;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSDictionary *entry in self.skillClasses) {
        NSMutableDictionary *r = [entry mutableCopy];
        if ([r[@"id"] isEqual:self.equipped]) r[@"detail"] = @"Equipped";
        [rows addObject:r];
    }
    self.pickingClass = YES;
    AQWChoiceList *list = [[AQWChoiceList alloc] initWithTitle:@"Choose class" rows:rows selected:self.classID searchable:YES choose:^(NSString *key){
        if (![self isCurrentSession:session] || ![self displayNameForClass:key]) return;
        self.pickingClass = NO; self.classID = key; self.stateLine.text = @"Ready"; [self refresh]; if (next) next();
    }];
    [self presentTool:AQWSkillNavigation(list)];
}
- (void)classTapped:(id)sender { [self pickClassThen:nil]; }
- (void)setTapped:(id)sender {
    NSString *key = self.classID; NSNumber *session = self.session;
    NSArray *sets = [self.sets setsFor:key];
    if (!sets.count) return;
    self.pickingClass = NO;
    AQWChoiceList *list = [[AQWChoiceList alloc] initWithTitle:@"Choose skill set" rows:sets selected:[self.sets selectedFor:key][@"id"] searchable:NO choose:^(NSString *setID){
        if (![self isCurrentSession:session] || ![self.classID isEqual:key]) return;
        [self.sets select:setID forClass:key]; [self refresh];
    }];
    [self presentTool:AQWSkillNavigation(list)];
}
- (NSArray *)selectedAbilityNames {
    if (!self.classID.length) return nil;
    return [self.preferences arrayForKey:[@"aqw.skills.names." stringByAppendingString:self.classID]];
}
- (void)openEditor:(NSDictionary *)profile {
    NSString *key = self.classID, *name = [self displayNameForClass:key]; NSNumber *session = self.session;
    if (!name || self.running || self.pending) return;
    self.pickingClass = NO;
    AQWSkillEditor *editor = [[AQWSkillEditor alloc] initForClass:name profile:profile saved:^(NSDictionary *value){
        if (![self isCurrentSession:session] || ![self displayNameForClass:key]) return;
        [self.sets save:value forClass:key];
        self.skillClasses = [self.sets classesForBag:self.classes];
        self.stateLine.text = @"Set saved on this device"; [self refresh];
    }];
    editor.abilityNames = [self selectedAbilityNames];
    [self presentTool:AQWSkillNavigation(editor)];
}
- (void)addTapped:(id)sender { [self pickClassThen:^{ [self openEditor:nil]; }]; }
- (void)editTapped:(id)sender { [self openEditor:[self.sets selectedFor:self.classID]]; }
- (void)deleteTapped:(id)sender {
    NSString *key = self.classID, *name = [self displayNameForClass:key]; NSNumber *session = self.session;
    NSDictionary *profile = [self.sets selectedFor:key];
    if (!profile || !name) return;
    NSString *msg = [NSString stringWithFormat:@"Remove “%@” for %@ from this device?",profile[@"name"],name];
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Delete skill set?" message:msg preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){
        if (![self isCurrentSession:session] || ![self displayNameForClass:key]) return;
        [self.sets remove:profile[@"id"] forClass:key];
        self.skillClasses = [self.sets classesForBag:self.classes];
        if (![self displayNameForClass:self.classID]) self.classID = [self defaultClassID];
        self.stateLine.text = @"Set deleted"; [self refresh];
    }]];
    self.pickingClass = NO; [self presentTool:a];
}
- (void)removeBookmark:(NSDictionary *)entry {
    NSString *key = @"aqw.map.bookmarks";
    NSMutableArray *saved = [[self.preferences arrayForKey:key] mutableCopy];
    [saved removeObject:entry];
    if (saved) [self.preferences setObject:saved forKey:key];
    [self showNotice:@"Bookmark deleted"];
}
- (void)requestMapTool:(NSString *)mode {
    [self setExpanded:NO];
    self.requestedMapTool = mode;
    self.pickingClass = NO;
    self.command(@{@"action":mode,@"session":self.session ?: @0});
}
- (void)mobsTapped:(id)sender { [self requestMapTool:@"mobs"]; }
- (void)marksTapped:(id)sender { [self requestMapTool:@"marks"]; }
- (void)showTravel:(NSString *)problem active:(BOOL)active {
    AQWChoiceList *chosen = self.pendingJumpList;
    if (!active) self.pendingJumpList = nil;
    if (!active && !problem.length && chosen.navigationController.presentingViewController)
        [chosen.navigationController dismissViewControllerAnimated:YES completion:nil];
    self.travelPending = active;
    if (active) { self.feedbackTool=nil; self.mapFeedback=nil; }
    if (problem.length) {
        self.feedbackTool = self.travelTool; self.mapFeedback = problem;
        if (self.window) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,problem);
    }
    [self updateListFeedback:self.mapList];
}
- (void)showNotice:(NSString *)text {
    self.pendingJumpList=nil;
    self.feedbackTool = self.requestedMapTool; self.mapFeedback = text;
    [self updateListFeedback:self.mapList];
    if (text.length && self.window) UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification,text);
}
- (void)updateListFeedback:(AQWChoiceList *)list {
    if (!list) return;
    list.feedback = [self.requestedMapTool isEqual:self.feedbackTool] ? self.mapFeedback : nil;
    __weak AQWBotDrawer *drawer=self;
    if (self.travelPending) list.cancelJump = ^{
        drawer.pendingJumpList = nil;
        drawer.command(@{@"action":@"cancelTravel"});
    };
    else list.cancelJump = nil;
}
- (void)showDestinations:(NSDictionary *)panel {
    NSNumber *session = panel[@"session"];
    if (![session isEqual:self.session]) return;
    NSDictionary *here = panel[@"location"];
    BOOL mobs = [panel[@"mode"] isEqual:@"mobs"];
    NSUserDefaults *prefs = self.preferences;
    NSString *key = @"aqw.map.bookmarks";
    BOOL unavailable = [panel[@"problem"] length] > 0;
    NSArray *entries = mobs ? panel[@"rows"] : [prefs arrayForKey:key];
    if (!entries || (mobs && unavailable)) entries = @[];
    if (unavailable) [self showNotice:panel[@"problem"]];
    if (here) [self showMap:here[@"area"]];
    BOOL marked = NO;
    if (!mobs && here) for (NSDictionary *entry in entries) {
        if ([entry[@"area"] caseInsensitiveCompare:here[@"area"]] == NSOrderedSame &&
            [entry[@"cell"] caseInsensitiveCompare:here[@"cell"]] == NSOrderedSame &&
            [entry[@"pad"] caseInsensitiveCompare:here[@"pad"]] == NSOrderedSame) { marked = YES; break; }
    }
    if ([panel[@"mode"] isEqual:@"saveMark"]) {
        if (!here || unavailable) return;
        if (!marked) [prefs setObject:[entries arrayByAddingObject:here] forKey:key];
        [self showNotice:marked ? @"Location already marked" : @"Location marked on this device"];
        if (self.mapList.view.window && [self.requestedMapTool isEqual:@"marks"])
            [self showDestinations:@{@"mode":@"marks",@"session":session,@"location":here}];
        return;
    }
    if (![self.requestedMapTool isEqual:panel[@"mode"]]) return;
    NSMutableArray *rows = [NSMutableArray array];
    if (!mobs && !marked && here && !unavailable)
        [rows addObject:@{@"id":@"save",@"name":@"＋ Mark current location",
            @"detail":[NSString stringWithFormat:@"%@ · %@, %@",here[@"area"],here[@"cell"],here[@"pad"]]}];
    [entries enumerateObjectsUsingBlock:^(NSDictionary *entry, NSUInteger index, BOOL *stop) {
        NSString *detail = mobs ? [NSString stringWithFormat:@"%@ · #%@",entry[@"cell"],entry[@"id"]] :
            [NSString stringWithFormat:@"%@, %@",entry[@"cell"],entry[@"pad"]];
        [rows addObject:mobs ? @{@"id":entry[@"id"],@"name":entry[@"name"],@"detail":detail} :
            @{@"id":@(index).stringValue,@"name":entry[@"area"],@"detail":detail,@"removable":entry}];
    }];
    NSString *contextText = here ? [NSString stringWithFormat:@"%@ · %@, %@",here[@"area"],here[@"cell"],here[@"pad"]] : nil;
    if (mobs && here) contextText = [contextText stringByAppendingFormat:@"   ·   %lu %@",(unsigned long)rows.count,
        rows.count == 1 ? @"spawn" : @"spawns"];
    void (^choose)(NSString *) = ^(NSString *choice) {
        if (![session isEqual:self.session]) return;
        if (unavailable) { [self showNotice:panel[@"problem"]]; return; }
        if (self.pendingJumpList || self.travelPending) return;
        self.travelTool = mobs ? @"mobs" : @"marks"; self.mapFeedback=nil; self.feedbackTool=nil;
        if ([choice isEqual:@"save"]) {
            self.command(@{@"action":@"saveMark",@"session":session}); return;
        }
        self.pendingJumpList = self.mapList;
        if (mobs) {
            for (NSDictionary *spawn in entries) if ([spawn[@"id"] isEqual:choice]) {
                self.command(@{@"action":@"travel",@"session":session,
                    @"dest":@{@"area":here[@"area"],@"cell":spawn[@"cell"]},@"mob":choice});
                break;
            }
            return;
        }
        NSDictionary *entry = entries[choice.integerValue];
        self.command(@{@"action":@"travel",@"session":session,@"dest":entry});
    };
    AQWMapChoiceList *list = self.mapList;
    UINavigationController *navigation = list.navigationController;
    UIViewController *presented = self.window.rootViewController.presentedViewController;
    BOOL visible = list.viewIfLoaded.window != nil || (navigation && navigation == presented);
    if (presented && (presented != navigation || navigation.isBeingDismissed)) return;
    if (!visible) list = [[AQWMapChoiceList alloc] initWithTitle:mobs ? @"Mobs" : @"Bookmark"
        rows:rows selected:nil searchable:mobs choose:choose];
    __weak AQWBotDrawer *drawer = self;
    if (!mobs) list.removeItem = ^(NSDictionary *entry) {
        if (![session isEqual:drawer.session]) return;
        [drawer removeBookmark:entry];
        [drawer showDestinations:panel];
    };
    list.refreshList = ^{ drawer.mapFeedback=nil; [drawer requestMapTool:mobs ? @"mobs" : @"marks"]; };
    [self updateListFeedback:list];
    [list updateRows:rows context:contextText choose:choose];
    if (!visible) { self.mapList = list; [self presentTool:AQWSkillNavigation(list)]; }
}
- (void)runTapped:(id)sender {
    if (self.pending) return;
    NSDictionary *profile = [self.sets selectedFor:self.classID];
    if (!self.running && (!profile || ![self className:self.classID] || !self.session)) return;
    self.pending = YES; [self refresh];
    self.command(self.running ? @{@"action":@"stop"} :
        @{@"action":@"start", @"session":self.session, @"classId":self.classID, @"auto":@(self.autoTarget), @"steps":profile[@"steps"],
          @"resetOnTarget":profile[@"resetOnTarget"] ?: @NO, @"timeoutMs":profile[@"timeoutMs"] ?: @0});
}
- (void)showMap:(NSString *)map {
    self.mobsButton.accessibilityValue = self.bookmarkButton.accessibilityValue = map;
}
- (void)showState:(NSString *)detail running:(BOOL)running {
    self.running = running; self.pending = NO;
    self.stateLine.text = detail;
    [self refresh];
}

static UIView *ruleField(UITableViewController *editor, NSString *key) {
    UITableView *table=editor.tableView;
    for (NSInteger section=0; section<2; section++) {
        for (NSInteger i=0; i<[editor tableView:table numberOfRowsInSection:section]; i++) {
            UITableViewCell *row=[editor tableView:table cellForRowAtIndexPath:[NSIndexPath indexPathForRow:i inSection:section]];
            if ([row.accessoryView.accessibilityIdentifier isEqual:key]) return row.accessoryView;
            for (UIView *item in row.contentView.subviews)
                if ([item.accessibilityIdentifier isEqual:key]) return item;
        }
    }
    return nil;
}
static BOOL selectRuleSegment(UITableViewController *editor, NSString *key, NSString *title) {
    UIStackView *options=(UIStackView *)ruleField(editor,key);
    for (UIButton *option in options.arrangedSubviews) if ([[option titleForState:UIControlStateNormal] isEqual:title]) {
        [option sendActionsForControlEvents:UIControlEventTouchUpInside];
        UIStackView *updated=(UIStackView *)ruleField(editor,key);
        for (UIButton *selected in updated.arrangedSubviews) if (selected.accessibilityTraits & UIAccessibilityTraitSelected)
            return [[selected titleForState:UIControlStateNormal] isEqual:title] && [selected.backgroundColor isEqual:AQWSilver()]
                && [[selected titleColorForState:UIControlStateNormal] isEqual:AQWCharcoal()];
        return NO;
    }
    return NO;
}
static void typeRuleField(UITableViewController *editor, NSString *key, NSString *text) {
    UITextField *entry=(UITextField *)ruleField(editor,key);
    entry.text=text; [entry sendActionsForControlEvents:UIControlEventEditingChanged];
}
static void finishPage(UIViewController *page) {
    UIBarButtonItem *item=page.navigationItem.rightBarButtonItem;
    [UIApplication.sharedApplication sendAction:item.action to:item.target from:item forEvent:nil];
}
static void captureView(UIView *view, NSString *filename) {
    [view layoutIfNeeded];
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:view.bounds.size];
    UIImage *preview=[renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [view.layer renderInContext:context.CGContext];
    }];
    NSURL *documents=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    [UIImagePNGRepresentation(preview) writeToURL:[documents URLByAppendingPathComponent:filename] atomically:YES];
}
static void captureTable(UITableViewController *page, NSString *filename) {
    page.view.frame=CGRectMake(0,0,510,430);
    [page.tableView reloadData];
    captureView(page.view,filename);
}
static void captureMapList(AQWChoiceList *page, NSString *filename) {
    UINavigationController *nav = AQWSkillNavigation(page);
    nav.view.frame = CGRectMake(0,0,510,330);
    [nav.view layoutIfNeeded];
    [page.tableView reloadData]; [page.tableView layoutIfNeeded];
    captureView(nav.view,filename);
    [nav setViewControllers:@[[UIViewController new]] animated:NO];
}
static NSIndexPath *skillRow(NSInteger index) {
    return [NSIndexPath indexPathForRow:index inSection:1];
}
static UISwitch *stepSwitch(UITableViewController *page, NSInteger section, NSInteger row) {
    NSIndexPath *path=[NSIndexPath indexPathForRow:row inSection:section];
    UIView *control=[page tableView:page.tableView cellForRowAtIndexPath:path].accessoryView;
    return [control isKindOfClass:UISwitch.class] ? (UISwitch *)control : nil;
}
static BOOL performSwipeDelete(UIContextualAction *action, UITableView *table) {
    if (!action) return NO;
    __block BOOL removed=NO;
    action.handler(action,table,^(BOOL done){ removed=done; });
    return removed;
}
// Record the failed native assertion in the same diagnostic read by the AIR smoke test.
static BOOL controlCheckFailed(int line) {
    NSURL *docs = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSFileHandle *log = [NSFileHandle fileHandleForWritingAtPath:[docs URLByAppendingPathComponent:@"aqw-startup.log"].path];
    [log seekToEndOfFile];
    NSString *text = [NSString stringWithFormat:@"Native control check failed at BotDrawer.m line %d\n",line];
    [log writeData:[text dataUsingEncoding:NSUTF8StringEncoding]];
    [log closeFile];
    return NO;
}

static BOOL checkStepEditing(void) {
    __block NSDictionary *saved;
    AQWSkillEditor *editor=[[AQWSkillEditor alloc] initForClass:@"Healer" profile:nil saved:^(NSDictionary *value){ saved=value; }];
    UINavigationController *nav=AQWSkillNavigation(editor);
    editor.abilityNames=@[@"Healing Word",@"Heart Beat",@"Energy Flow",@"Clear Mind"];
    UITableView *table=editor.tableView;
    UISwitch *reset=stepSwitch(editor,0,1);
    if (!reset || reset.on) return controlCheckFailed(__LINE__);
    reset.on=YES; [reset sendActionsForControlEvents:UIControlEventValueChanged];
    nav.view.frame=CGRectMake(0,0,510,540); [nav.view layoutIfNeeded]; [table reloadData];
    captureView(nav.view,@"aqw-set-editor.png");
    if ([editor tableView:table numberOfRowsInSection:1]!=5) return controlCheckFailed(__LINE__);
    [editor tableView:table didSelectRowAtIndexPath:skillRow(4)]; // Add a second occurrence of slot 2.
    AQWChoiceList *slots=(AQWChoiceList *)nav.topViewController;
    [slots tableView:slots.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    if (nav.topViewController!=editor || [editor tableView:table numberOfRowsInSection:1]!=6) return controlCheckFailed(__LINE__);
    [editor tableView:table didSelectRowAtIndexPath:skillRow(4)];
    UITableViewController *step=(UITableViewController *)nav.topViewController;
    UISwitch *cooldown=stepSwitch(step,0,1), *conditions=stepSwitch(step,1,0);
    if (!cooldown || !conditions || cooldown.on || conditions.on) return controlCheckFailed(__LINE__);
    captureTable(step,@"aqw-skill-options.png");
    cooldown=stepSwitch(step,0,1); conditions=stepSwitch(step,1,0);
    for (UISwitch *control in @[cooldown,conditions]) {
        control.on=YES; [control sendActionsForControlEvents:UIControlEventValueChanged];
    }
    finishPage(step);
    if (nav.topViewController!=editor || saved) return controlCheckFailed(__LINE__);
    if ([editor tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]] ||
        [editor tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:skillRow(5)]) return controlCheckFailed(__LINE__);
    UISwipeActionsConfiguration *swipe=[editor tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:skillRow(0)];
    UIContextualAction *remove=swipe.actions.firstObject;
    if (!remove || remove.style!=UIContextualActionStyleDestructive || ![remove.title isEqual:@"Delete"] ||
        swipe.performsFirstActionWithFullSwipe || [editor tableView:table numberOfRowsInSection:1]!=6) return controlCheckFailed(__LINE__);
    if (!performSwipeDelete(remove,table) || performSwipeDelete(remove,table) || saved) return controlCheckFailed(__LINE__);
    finishPage(editor);
    if (![saved[@"resetOnTarget"] isEqual:@YES] || ![saved[@"timeoutMs"] isEqual:@0]) return controlCheckFailed(__LINE__);
    NSArray *steps=saved[@"steps"];
    if (![[steps valueForKey:@"slot"] isEqual:@[@3,@4,@5,@2]] ||
        ![[steps valueForKey:@"wait"] isEqual:@[@NO,@NO,@NO,@YES]] ||
        ![[steps valueForKey:@"rulesEnabled"] isEqual:@[@NO,@NO,@NO,@YES]]) return controlCheckFailed(__LINE__);
    for (NSUInteger i=0; i<steps.count; i++) {
        swipe=[editor tableView:table trailingSwipeActionsConfigurationForRowAtIndexPath:skillRow(0)];
        if (!performSwipeDelete(swipe.actions.firstObject,table)) return controlCheckFailed(__LINE__);
    }
    if (editor.navigationItem.rightBarButtonItem.enabled || [editor tableView:table numberOfRowsInSection:1]!=1) return controlCheckFailed(__LINE__);
    [editor tableView:table didSelectRowAtIndexPath:skillRow(0)];
    slots=(AQWChoiceList *)nav.topViewController;
    [slots tableView:slots.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
    if (!editor.navigationItem.rightBarButtonItem.enabled) return controlCheckFailed(__LINE__);
    finishPage(editor);
    return [saved[@"steps"] isEqual:@[AQWStep(@3)]];
}

+ (BOOL)checkControls {
    NSString *suite = [@"aqw.profileTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    BOOL animated=UIView.areAnimationsEnabled;
    [UIView setAnimationsEnabled:NO];
    @try { return [self checkControlsWithDefaults:defaults]; }
    @finally { [UIView setAnimationsEnabled:animated]; [defaults removePersistentDomainForName:suite]; }
}
+ (BOOL)checkControlsWithDefaults:(NSUserDefaults *)defaults {
    if (!checkStepEditing()) return controlCheckFailed(__LINE__);
    AQWSkillSets *sets = [[AQWSkillSets alloc] initWithDefaults:defaults];
    [defaults setObject:@[@2,@4,@2] forKey:@"aqw.rotation.slots"];
    [sets migrateLegacyForEquipped:@"10"]; [sets migrateLegacyForEquipped:@"20"];
    NSArray *steps = [sets selectedFor:@"10"][@"steps"];
    if (![[steps valueForKey:@"slot"] isEqual:@[@2,@4,@2]] || ![[steps valueForKey:@"wait"] isEqual:@[@YES,@YES,@YES]] ||
        [sets setsFor:@"20"].count) return controlCheckFailed(__LINE__);
    NSDictionary *other = @{@"id":@"second",@"name":@"Boss",@"steps":@[AQWStep(@5)]};
    [sets save:other forClass:@"10"]; [sets select:@"legacy" forClass:@"10"];
    if (![[sets classesForBag:@[]].firstObject[@"name"] isEqual:@"Class #10"]) return controlCheckFailed(__LINE__);
    if (![[sets selectedFor:@"10"][@"id"] isEqual:@"legacy"] || [sets setsFor:@"10"].count!=2) return controlCheckFailed(__LINE__);
    [sets remove:@"second" forClass:@"10"];
    if ([sets setsFor:@"10"].count!=1) return controlCheckFailed(__LINE__);
    __block NSDictionary *saved;
    AQWSkillEditor *editor = [[AQWSkillEditor alloc] initForClass:@"Healer" profile:[sets selectedFor:@"10"]
                                                           saved:^(NSDictionary *value){ saved = value; }];
    UINavigationController *nav = AQWSkillNavigation(editor); [editor loadViewIfNeeded];
    if ([editor tableView:editor.tableView numberOfRowsInSection:1]!=4) return controlCheckFailed(__LINE__);
    [editor tableView:editor.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:1]];
    UITableViewController *step = (UITableViewController *)nav.topViewController;
    [step loadViewIfNeeded];
    if ([step isEqual:editor] || [step numberOfSectionsInTableView:step.tableView]!=3) return controlCheckFailed(__LINE__);
    UISwitch *rules=stepSwitch(step,1,0);
    if (rules.on || !stepSwitch(step,0,1).on) return controlCheckFailed(__LINE__);
    rules.on=YES; [rules sendActionsForControlEvents:UIControlEventValueChanged];
    [step tableView:step.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:1]];
    UITableViewController *rule=(UITableViewController *)nav.topViewController;
    [rule loadViewIfNeeded];
    if ([rule isEqual:step] || ![rule.title isEqual:@"Condition"]) return controlCheckFailed(__LINE__);
    if (!selectRuleSegment(rule,@"kind",@"Mana") || !selectRuleSegment(rule,@"unit",@"#") ||
        !selectRuleSegment(rule,@"op",@"≥")) return controlCheckFailed(__LINE__);
    typeRuleField(rule,@"value",@"12500");
    captureTable(rule,@"aqw-condition-editor.png"); finishPage(rule);
    if (nav.topViewController!=step) return controlCheckFailed(__LINE__);
    [step tableView:step.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:3 inSection:1]];
    rule=(UITableViewController *)nav.topViewController; [rule loadViewIfNeeded];
    if (!selectRuleSegment(rule,@"kind",@"Party HP") || ruleField(rule,@"who")) return controlCheckFailed(__LINE__);
    typeRuleField(rule,@"value",@"35"); finishPage(rule);
    [step tableView:step.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:4 inSection:1]];
    rule=(UITableViewController *)nav.topViewController; [rule loadViewIfNeeded];
    if (!selectRuleSegment(rule,@"kind",@"Aura") || !selectRuleSegment(rule,@"who",@"Target") ||
        !selectRuleSegment(rule,@"op",@"≤")) return controlCheckFailed(__LINE__);
    typeRuleField(rule,@"name",@"  Battle Focus  "); typeRuleField(rule,@"value",@"2");
    captureTable(rule,@"aqw-aura-editor.png"); finishPage(rule);
    finishPage(step); finishPage(editor);
    NSArray *expected=@[
        @{@"kind":@"mp",@"who":@"self",@"op":@"gte",@"unit":@"raw",@"value":@12500},
        @{@"kind":@"partyhp",@"who":@"party",@"op":@"lte",@"unit":@"percent",@"value":@35},
        @{@"kind":@"aura",@"who":@"target",@"op":@"lte",@"name":@"Battle Focus",@"value":@2}];
    if (![[saved[@"steps"] firstObject][@"rules"] isEqual:expected] || ![[saved[@"steps"] firstObject][@"rulesEnabled"] boolValue] ||
        ![[saved[@"steps"] valueForKey:@"slot"] isEqual:[steps valueForKey:@"slot"]]) return controlCheckFailed(__LINE__);
    [sets save:saved forClass:@"10"];
    steps=[[[AQWSkillSets alloc] initWithDefaults:defaults] selectedFor:@"10"][@"steps"];
    if (![[steps firstObject][@"rules"] isEqual:expected]) return controlCheckFailed(__LINE__);
    NSDictionary *a = @{@"id":@"10",@"name":@"Healer"}, *b = @{@"id":@"20",@"name":@"Mage"};
    for (NSValue *size in @[[NSValue valueWithCGSize:CGSizeMake(960,393)],
                            [NSValue valueWithCGSize:CGSizeMake(852,393)],
                            [NSValue valueWithCGSize:CGSizeMake(932,430)],
                            [NSValue valueWithCGSize:CGSizeMake(568,320)],
                            [NSValue valueWithCGSize:CGSizeMake(1024,768)]]) {
        __block NSDictionary *last;
        AQWMapControlFixture *view = [[AQWMapControlFixture alloc] initWithFrame:(CGRect){CGPointZero,size.CGSizeValue}
            command:^(NSDictionary *request){ last=request; }];
        if (size.CGSizeValue.width == 852 || size.CGSizeValue.width == 932) view.testInsets = UIEdgeInsetsMake(0,59,21,59);
        UIView *container=[[UIView alloc] initWithFrame:view.bounds];
        UIView *surface=[[UIView alloc] initWithFrame:view.bounds];
        [container addSubview:surface];
        [view attachBesideGame:surface];
        CGRect bounds=surface.bounds;
        CGFloat fit=MIN(bounds.size.width/960.,bounds.size.height/550.);
        CGRect canvas=CGRectMake((bounds.size.width-960.*fit)/2,(bounds.size.height-550.*fit)/2,960.*fit,550.*fit);
        if (view.testInsets.right) {
            if (CGRectGetMaxX(view.dock.frame) > CGRectGetMaxX(view.bounds)-view.testInsets.right ||
                CGRectGetMinX(view.dock.frame)-CGRectGetMaxX([surface convertRect:canvas toView:view]) < 7.75)
                return controlCheckFailed(__LINE__);
            view.testCameraOnLeft = YES;
            [view setNeedsLayout]; [view layoutIfNeeded];
            if (!CGAffineTransformIsIdentity(surface.transform)) return controlCheckFailed(__LINE__);
        }
        CGRect visible=[surface convertRect:canvas toView:view];
        if (CGRectIntersectsRect(visible,view.dock.frame) || !CGRectContainsRect(CGRectInset(view.bounds,-.25,-.25),visible) ||
            fabs(CGRectGetMidX(visible)-CGRectGetMidX(view.bounds))>.25 || fabs(CGRectGetMidY(visible)-CGRectGetMidY(view.bounds))>.25 ||
            CGRectGetHeight(view.dock.frame)>142) return controlCheckFailed(__LINE__);
        if ((bounds.size.width==1024 || bounds.size.width==960) && !CGAffineTransformIsIdentity(surface.transform)) return controlCheckFailed(__LINE__);
        view.sets = [[AQWSkillSets alloc] initWithDefaults:defaults];
        view.preferences = defaults;
        [view showBag:@{@"session":@1,@"classes":@[a],@"equipped":@"10"}];
        if (![view.classID isEqual:@"10"] || !view.run.enabled) return controlCheckFailed(__LINE__);
        NSDictionary *mark = @{@"area":@"fixture-1234",@"cell":@"r1",@"pad":@"left"};
        [view showDestinations:@{@"session":@1,@"mode":@"saveMark",@"location":mark}];
        [view showBag:@{@"session":@2,@"classes":@[b],@"equipped":@"20"}];
        if ([view className:@"10"] || ![view.classID isEqual:@"20"] || view.run.enabled) return controlCheckFailed(__LINE__);
        [view.chooseClass sendActionsForControlEvents:UIControlEventTouchUpInside];
        AQWChoiceList *shared = view.captured;
        if ([shared tableView:shared.tableView numberOfRowsInSection:0] != 2 ||
            ![[view displayNameForClass:@"10"] isEqual:@"Healer"]) return controlCheckFailed(__LINE__);
        [shared tableView:shared.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:0]];
        if (![view.classID isEqual:@"10"] || !view.editSet.enabled || !view.deleteSet.enabled ||
            view.run.enabled || ![[view.sets selectedFor:@"10"][@"steps"] isEqual:steps]) return controlCheckFailed(__LINE__);
        [view.bookmarkButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        [view showDestinations:@{@"session":@2,@"mode":@"marks",@"problem":@"Enter a map and refresh this list."}];
        shared = view.captured;
        if ([shared tableView:shared.tableView numberOfRowsInSection:0] != 1) return controlCheckFailed(__LINE__);
        NSIndexPath *firstMark = [NSIndexPath indexPathForRow:0 inSection:0];
        if (![[shared tableView:shared.tableView cellForRowAtIndexPath:firstMark].textLabel.text isEqual:mark[@"area"]])
            return controlCheckFailed(__LINE__);
        [shared tableView:shared.tableView didSelectRowAtIndexPath:firstMark];
        if (![last[@"action"] isEqual:@"marks"]) return controlCheckFailed(__LINE__);
        [view removeBookmark:mark];
        [view showBag:@{@"session":@3,@"classes":@[b,a],@"equipped":@"10"}];
        if ([view.skillClasses count] != 2 || !view.run.enabled || [defaults arrayForKey:@"aqw.map.bookmarks"].count)
            return controlCheckFailed(__LINE__);
        if (![AQWAbilityLabel(@[@"Blue Impact"],2) isEqual:@"1: Blue Impact"] ||
            ![AQWAbilityLabel(nil,5) hasPrefix:@"4:"] || ![AQWAbilityLabel(nil,0) length]) return controlCheckFailed(__LINE__);
        NSDictionary *secondMark = @{@"area":@"fixture-5678",@"cell":@"r1",@"pad":@"left"};
        for (NSDictionary *location in @[mark, mark, secondMark]) {
            [view showDestinations:@{@"session":@3,@"mode":@"saveMark",@"location":location}];
        }
        if (![[defaults arrayForKey:@"aqw.map.bookmarks"] isEqual:@[mark,secondMark]]) return controlCheckFailed(__LINE__);
        [view removeBookmark:mark]; [view removeBookmark:secondMark];
        if ([defaults arrayForKey:@"aqw.map.bookmarks"].count) return controlCheckFailed(__LINE__);
        [view layoutIfNeeded];
        CGRect safe = UIEdgeInsetsInsetRect(view.bounds,view.safeAreaInsets);
        CGRect rail = view.dock.frame, middle = view.mobsButton.frame;
        if (hypot(CGRectGetMidX(rail)-CGRectGetMidX(middle),CGRectGetMidY(rail)-CGRectGetMidY(middle)) > .25 ||
            !CGSizeEqualToSize(view.handle.frame.size,middle.size) || !CGSizeEqualToSize(view.bookmarkButton.frame.size,middle.size))
            return controlCheckFailed(__LINE__);
        if (CGRectGetHeight(rail)>CGRectGetWidth(rail)) {
            if (fabs(CGRectGetMidY(rail)-CGRectGetMidY(view.bounds)) > .25 || CGRectGetMinX(rail)-CGRectGetMaxX(visible) < 7.75 ||
                fabs((CGRectGetMinX(rail)-CGRectGetMaxX(visible))-(view.rightGutterEdge-CGRectGetMaxX(rail))) > .25)
                return controlCheckFailed(__LINE__);
        } else {
            BOOL above = CGRectGetMaxY(rail)<=CGRectGetMinY(visible);
            CGFloat start = above ? CGRectGetMinY(safe) : CGRectGetMaxY(visible);
            CGFloat end = above ? CGRectGetMinY(visible) : CGRectGetMaxY(safe);
            if (fabs(CGRectGetMidY(rail)-(start+end)/2) > .25 ||
                fabs(CGRectGetMaxX(safe)-CGRectGetMaxX(rail)-12) > .25)
                return controlCheckFailed(__LINE__);
        }
        CGRect dockSafe = safe;
        dockSafe.size.width = view.rightGutterEdge-CGRectGetMinX(safe);
        for (UIButton *item in @[view.handle,view.mobsButton,view.bookmarkButton]) {
            CGRect f=item.frame;
            if (item.superview != view || item.hidden || CGRectGetWidth(f)<44 || CGRectGetHeight(f)<44 ||
                !CGRectContainsRect(dockSafe,f) || [view hitTest:CGPointMake(CGRectGetMidX(f),CGRectGetMidY(f)) withEvent:nil]!=item) return controlCheckFailed(__LINE__);
        }
        [view.mobsButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        if (view.expanded || ![last[@"action"] isEqual:@"mobs"]) return controlCheckFailed(__LINE__);
        NSArray *mobs=@[@{@"id":@"31",@"name":@"Wolf",@"cell":@"Enter"},@{@"id":@"42",@"name":@"Wolf",@"cell":@"r7"}];
        [view showDestinations:@{@"mode":@"mobs",@"session":@3,@"location":mark,@"rows":mobs}];
        AQWChoiceList *list=view.captured;
        if (![list.title isEqual:@"Mobs"] || [list tableView:list.tableView numberOfRowsInSection:0]!=2) return controlCheckFailed(__LINE__);
        if (size.CGSizeValue.width==1024) captureMapList(list,@"aqw-mobs.png");
        UISearchBar *search=(UISearchBar *)list.tableView.tableHeaderView;
        [search.delegate searchBar:search textDidChange:@"r7"];
        if ([list tableView:list.tableView numberOfRowsInSection:0]!=1) return controlCheckFailed(__LINE__);
        [list tableView:list.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        if (![last[@"action"] isEqual:@"travel"] || ![last[@"mob"] isEqual:@"42"] ||
            ![last[@"dest"] isEqual:@{@"area":mark[@"area"],@"cell":@"r7"}] || ![last[@"session"] isEqual:@3]) return controlCheckFailed(__LINE__);
        [view showTravel:@"" active:YES];
        if (view.pendingJumpList != list || !list.cancelJump || list.feedback.length) return controlCheckFailed(__LINE__);
        [view showTravel:@"No direct jump from here." active:NO];
        if (![[list tableView:list.tableView titleForHeaderInSection:0] containsString:@"No direct jump"]) return controlCheckFailed(__LINE__);
        if (view.pendingJumpList || ![list.feedback isEqual:@"No direct jump from here."]) return controlCheckFailed(__LINE__);
        view.mapFeedback=nil;
        [view showDestinations:@{@"mode":@"mobs",@"session":@3,@"location":mark,@"rows":@[]}];
        list=view.captured;
        if (![[list tableView:list.tableView titleForFooterInSection:0] containsString:@"No monsters"]) return controlCheckFailed(__LINE__);
        [view.bookmarkButton sendActionsForControlEvents:UIControlEventTouchUpInside];
        if (view.expanded || ![last[@"action"] isEqual:@"marks"]) return controlCheckFailed(__LINE__);
        [view showDestinations:@{@"mode":@"marks",@"session":@3,@"location":mark}];
        list=view.captured;
        if (![list.title isEqual:@"Bookmark"]) return controlCheckFailed(__LINE__);
        [list tableView:list.tableView didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        if (![last[@"action"] isEqual:@"saveMark"]) return controlCheckFailed(__LINE__);
        [view showDestinations:@{@"mode":@"saveMark",@"session":@3,@"location":secondMark}];
        [view showDestinations:@{@"mode":@"marks",@"session":@3,@"location":mark}];
        list = view.captured;
        if (size.CGSizeValue.width==1024) captureMapList(list,@"aqw-bookmarks.png");
        NSIndexPath *savedLocation = [NSIndexPath indexPathForRow:1 inSection:0];
        UISwipeActionsConfiguration *removeMark = [list tableView:list.tableView trailingSwipeActionsConfigurationForRowAtIndexPath:savedLocation];
        if (!removeMark.actions.count || removeMark.performsFirstActionWithFullSwipe ||
            [list tableView:list.tableView canEditRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]]) return controlCheckFailed(__LINE__);
        [list tableView:list.tableView didSelectRowAtIndexPath:savedLocation];
        if (![last[@"action"] isEqual:@"travel"] || ![last[@"dest"] isEqual:secondMark]) return controlCheckFailed(__LINE__);
        UIContextualAction *deleteMark = removeMark.actions.firstObject;
        deleteMark.handler(deleteMark,list.tableView,^(BOOL done){});
        if ([defaults arrayForKey:@"aqw.map.bookmarks"].count) return controlCheckFailed(__LINE__);
        view.travelTool=@"marks";
        [view showTravel:@"" active:YES];
        [view showDestinations:@{@"mode":@"marks",@"session":@3,@"location":mark}];
        list=view.captured;
        if (!list.cancelJump || list.feedback.length) return controlCheckFailed(__LINE__);
        list.cancelJump();
        if (![last[@"action"] isEqual:@"cancelTravel"]) return controlCheckFailed(__LINE__);
        [view showTravel:@"Try another entry." active:NO];
        if (list.cancelJump || ![list.feedback isEqual:@"Try another entry."]) return controlCheckFailed(__LINE__);
        view.captured=nil;
        [view setExpanded:NO]; [view layoutIfNeeded];
        if (CGRectGetMidX(view.handle.frame) <= CGRectGetMidX(view.bounds)) return controlCheckFailed(__LINE__);
        if (size.CGSizeValue.width==852 || size.CGSizeValue.width==1024)
            captureView(view,size.CGSizeValue.width==852 ? @"aqw-rail-phone.png" : @"aqw-rail-tablet.png");
        if ([view hitTest:CGPointMake(CGRectGetMidX(view.bounds),CGRectGetMidY(view.bounds)) withEvent:nil]) return controlCheckFailed(__LINE__);
        [view.handle sendActionsForControlEvents:UIControlEventTouchUpInside]; [view layoutIfNeeded];
        if (!view.expanded || ![last[@"action"] isEqual:@"bag"] || !CGRectContainsRect(safe,view.card.frame) ||
            CGRectIntersectsRect(view.card.frame,view.handle.frame) || CGRectGetHeight(view.run.frame)<44) return controlCheckFailed(__LINE__);
        if (!CGRectEqualToRect(visible,[surface convertRect:canvas toView:view]) ||
            !CGRectIntersectsRect(visible,view.card.frame)) return controlCheckFailed(__LINE__);
        [view.run sendActionsForControlEvents:UIControlEventTouchUpInside];
        if (![last[@"action"] isEqual:@"start"] || ![last[@"classId"] isEqual:@"10"] ||
            ![last[@"steps"] isEqual:steps] || ![last[@"session"] isEqual:@3]) return controlCheckFailed(__LINE__);
        [view showState:@"Running" running:YES];
        for (UIButton *control in @[view.run])
            if (![control.backgroundColor isEqual:AQWPanel()] || ![[control titleColorForState:UIControlStateNormal] isEqual:AQWSilver()] ||
                ![control.accessibilityLabel isEqual:@"Stop"]) return controlCheckFailed(__LINE__);
        if (![view.dot.text isEqual:@"●"] || ![view.run isDescendantOfView:view.card]) return controlCheckFailed(__LINE__);
        if (size.CGSizeValue.width==1024) { [view layoutIfNeeded]; captureView(view.card,@"aqw-running-controls.png"); }
        [view setExpanded:NO];
        [view layoutIfNeeded];
        if (!view.card.hidden || !CGRectEqualToRect(visible,[surface convertRect:canvas toView:view])) return controlCheckFailed(__LINE__);
        [view setExpanded:YES];
        [view.run sendActionsForControlEvents:UIControlEventTouchUpInside];
        if (![last[@"action"] isEqual:@"stop"]) return controlCheckFailed(__LINE__);
        [view showState:@"Stopped" running:NO];
        [view showBag:@{@"session":@4,@"classes":@[],@"equipped":@""}];
        if (view.run.enabled || !view.chooseClass.enabled || !view.editSet.enabled) return controlCheckFailed(__LINE__);
        [view removeFromSuperview];
        if (!CGAffineTransformIsIdentity(surface.transform)) return controlCheckFailed(__LINE__);
    }
    [sets remove:@"legacy" forClass:@"10"]; [sets migrateLegacyForEquipped:@"10"];
    return [sets setsFor:@"10"].count==0;
}
@end
