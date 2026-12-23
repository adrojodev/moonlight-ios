//
//  UIComputerView.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "UIComputerView.h"

#if TARGET_OS_TV

// tvOS uses a card-style host tile instead of the classic monitor glyph.
static const CGFloat CARD_WIDTH = 400;
static const CGFloat CARD_HEIGHT = 300;
static const CGFloat CARD_PADDING = 40;
static const float REFRESH_CYCLE = 2.0f;

@implementation UIComputerView {
    TemporaryHost* _host;
    id<HostCallback> _callback;
    UIView* _card;
    UIImageView* _icon;
    UILabel* _nameLabel;
    UILabel* _statusLabel;
    UIView* _statusDot;
    UIActivityIndicatorView* _spinner;
    BOOL _dimmed;
}

- (id) init {
    self = [super init];
    self.frame = CGRectMake(0, 0, CARD_WIDTH, CARD_HEIGHT);

    _card = [[UIView alloc] initWithFrame:self.bounds];
    _card.userInteractionEnabled = NO;
    _card.layer.cornerRadius = 40;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.layer.borderWidth = 2;
    [self addSubview:_card];

    self.layer.shadowColor = [UIColor blackColor].CGColor;
    self.layer.shadowOffset = CGSizeMake(0, 24);
    self.layer.shadowRadius = 36;
    self.layer.shadowOpacity = 0;

    _icon = [[UIImageView alloc] initWithFrame:CGRectMake(CARD_PADDING, CARD_PADDING, 110, 84)];
    _icon.contentMode = UIViewContentModeLeft;
    [_card addSubview:_icon];

    _nameLabel = [[UILabel alloc] initWithFrame:CGRectMake(CARD_PADDING, 166, CARD_WIDTH - 2 * CARD_PADDING, 46)];
    _nameLabel.font = [UIFont systemFontOfSize:36 weight:UIFontWeightSemibold];
    _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _nameLabel.adjustsFontSizeToFitWidth = YES;
    _nameLabel.minimumScaleFactor = 0.7;
    [_card addSubview:_nameLabel];

    _statusDot = [[UIView alloc] initWithFrame:CGRectMake(CARD_PADDING, 233, 16, 16)];
    _statusDot.layer.cornerRadius = 8;
    [_card addSubview:_statusDot];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _spinner.center = _statusDot.center;
    _spinner.hidesWhenStopped = YES;
    [_card addSubview:_spinner];

    _statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(CARD_PADDING + 30, 222, CARD_WIDTH - 2 * CARD_PADDING - 30, 38)];
    _statusLabel.font = [UIFont systemFontOfSize:26 weight:UIFontWeightMedium];
    [_card addSubview:_statusLabel];

    [self setIconNamed:@"desktopcomputer"];
    [self applyFocusAppearance:NO];
    return self;
}

- (void) setIconNamed:(NSString*)name {
    UIImageSymbolConfiguration* config = [UIImageSymbolConfiguration configurationWithPointSize:64 weight:UIImageSymbolWeightMedium];
    _icon.image = [[UIImage systemImageNamed:name withConfiguration:config] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

- (id) initForAddWithCallback:(id<HostCallback>)callback {
    self = [self init];
    _callback = callback;

    [self addTarget:self action:@selector(addClicked) forControlEvents:UIControlEventPrimaryActionTriggered];

    [self setIconNamed:@"plus"];
    _nameLabel.text = @"Add Computer";
    _statusLabel.text = @"Enter an address";
    _statusDot.hidden = YES;
    _statusLabel.frame = CGRectMake(CARD_PADDING, 222, CARD_WIDTH - 2 * CARD_PADDING, 38);
    _card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.16].CGColor;
    return self;
}

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback {
    self = [self init];
    _host = host;
    _callback = callback;

    UILongPressGestureRecognizer* longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hostLongClicked:)];
    [self addGestureRecognizer:longPressRecognizer];

    [self addTarget:self action:@selector(hostClicked) forControlEvents:UIControlEventPrimaryActionTriggered];

    [self updateContentsForHost:host];
    return self;
}

- (BOOL) canBecomeFocused {
    return YES;
}

- (void) applyFocusAppearance:(BOOL)focused {
    UIColor* foreground = focused ? [UIColor colorWithWhite:0.07 alpha:1.0] : [UIColor whiteColor];
    _card.backgroundColor = focused ? [UIColor whiteColor] : [UIColor colorWithWhite:1.0 alpha:0.08];
    _card.layer.borderColor = (focused ? [UIColor clearColor] : [UIColor colorWithWhite:1.0 alpha:0.10]).CGColor;
    _icon.tintColor = foreground;
    _nameLabel.textColor = foreground;
    _statusLabel.textColor = [foreground colorWithAlphaComponent:0.62];
    _spinner.color = foreground;
    _card.alpha = (_dimmed && !focused) ? 0.45 : 1.0;
    self.transform = focused ? CGAffineTransformMakeScale(1.08, 1.08) : CGAffineTransformIdentity;
    self.layer.shadowOpacity = focused ? 0.55 : 0.0;
}

- (void) didUpdateFocusInContext:(UIFocusUpdateContext *)context withAnimationCoordinator:(UIFocusAnimationCoordinator *)coordinator {
    [super didUpdateFocusInContext:context withAnimationCoordinator:coordinator];
    BOOL focused = (context.nextFocusedView == self);
    [coordinator addCoordinatedAnimations:^{
        [self applyFocusAppearance:focused];
    } completion:nil];
}

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil && _host != nil) {
        [self updateLoop];
    }
}

- (void) updateContentsForHost:(TemporaryHost*)host {
    NSString* name = _host.name ?: @"";
    if ([name.lowercaseString hasSuffix:@".local"]) {
        name = [name substringToIndex:name.length - 6];
    }
    _nameLabel.text = name;
    _dimmed = NO;

    if (host.state == StateOnline) {
        [_spinner stopAnimating];
        _statusDot.hidden = NO;
        if (host.pairState == PairStateUnpaired) {
            [self setIconNamed:@"lock.desktopcomputer"];
            _statusDot.backgroundColor = [UIColor systemOrangeColor];
            _statusLabel.text = @"Select to pair";
        }
        else {
            [self setIconNamed:@"desktopcomputer"];
            _statusDot.backgroundColor = [UIColor systemGreenColor];
            _statusLabel.text = @"Ready";
        }
    }
    else if (host.state == StateOffline) {
        [_spinner stopAnimating];
        [self setIconNamed:@"desktopcomputer.trianglebadge.exclamationmark"];
        _statusDot.hidden = NO;
        _statusDot.backgroundColor = [UIColor systemGrayColor];
        _statusLabel.text = @"Offline";
        _dimmed = YES;
    }
    else {
        [self setIconNamed:@"desktopcomputer"];
        _statusDot.hidden = YES;
        [_spinner startAnimating];
        _statusLabel.text = @"Connecting\u2026";
    }

    if (_icon.image == nil) {
        [self setIconNamed:@"desktopcomputer"];
    }
    [self applyFocusAppearance:self.focused];
}

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }

    [self updateContentsForHost:_host];

    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

- (void) hostLongClicked:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [_callback hostLongClicked:_host view:self];
    }
}

- (void) hostClicked {
    [_callback hostClicked:_host view:self];
}

- (void) addClicked {
    [_callback addHostClicked];
}

@end

#else

@implementation UIComputerView {
    TemporaryHost* _host;
    UIImageView* _hostIcon;
    UILabel* _hostLabel;
    UIImageView* _hostOverlay;
    UIActivityIndicatorView* _hostSpinner;
    id<HostCallback> _callback;
    CGSize _labelSize;
}
static const float REFRESH_CYCLE = 2.0f;

#if TARGET_OS_TV
static const int ITEM_PADDING = 50;
static const int LABEL_DY = 40;
#else
static const int ITEM_PADDING = 0;
static const int LABEL_DY = 20;
#endif

- (id) init {
    self = [super init];
        
#if TARGET_OS_TV
    self.frame = CGRectMake(0, 0, 400, 400);
#else
    if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) {
        self.frame = CGRectMake(0, 0, 200, 200);
    } else {
        self.frame = CGRectMake(0, 0, 100, 100);
    }
#endif
    
    _hostIcon = [[UIImageView alloc] initWithFrame:self.frame];
    [_hostIcon setImage:[UIImage imageNamed:@"Computer"]];
    
    self.layer.shadowColor = [[UIColor blackColor] CGColor];
    self.layer.shadowOffset = CGSizeMake(5,8);
    self.layer.shadowOpacity = 0.3;

    [self addTarget:self action:@selector(hostButtonSelected:) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(hostButtonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    
    _hostLabel = [[UILabel alloc] init];
    _hostLabel.textColor = [UIColor whiteColor];
    
    _hostOverlay = [[UIImageView alloc] initWithFrame:CGRectMake(self.frame.size.width / 3, _hostIcon.frame.size.height / 4, _hostIcon.frame.size.width / 3, self.frame.size.height / 3)];
    _hostSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge];
    _hostSpinner.color = [UIColor whiteColor];
    [_hostSpinner setFrame:_hostOverlay.frame];
    _hostSpinner.userInteractionEnabled = NO;
    _hostSpinner.hidesWhenStopped = YES;

    [self addSubview:_hostLabel];
    [self addSubview:_hostIcon];
    
#if TARGET_OS_TV
    _hostIcon.clipsToBounds = NO;
    _hostIcon.adjustsImageWhenAncestorFocused = YES;
    _hostIcon.masksFocusEffectToContents = YES;
    
    _hostOverlay.masksFocusEffectToContents = YES;
    _hostOverlay.adjustsImageWhenAncestorFocused = NO;
    
    [_hostIcon.overlayContentView addSubview:_hostOverlay];
    [_hostIcon.overlayContentView addSubview:_hostSpinner];
#else
    [self addSubview:_hostOverlay];
    [self addSubview:_hostSpinner];
    
    // Allow the button style to change when moused over
    self.pointerInteractionEnabled = YES;
#endif
    
    return self;
}

- (void) hostButtonSelected:(id)sender {
    _hostIcon.layer.opacity = 0.5f;
    _hostSpinner.layer.opacity = 0.5f;
    _hostOverlay.layer.opacity = 0.5f;
}
- (void) hostButtonDeselected:(id)sender {
    _hostIcon.layer.opacity = 1.0f;
    _hostSpinner.layer.opacity = 1.0f;
    _hostOverlay.layer.opacity = 1.0f;
}

- (id) initForAddWithCallback:(id<HostCallback>)callback {
    self = [self init];
    _callback = callback;
    
    [self addTarget:self action:@selector(addClicked) forControlEvents:UIControlEventPrimaryActionTriggered];
    
    [_hostLabel setText:@"Add Host Manually"];
    [_hostLabel sizeToFit];
    
    [_hostOverlay setImage:[UIImage imageNamed:@"AddOverlayIcon"]];
    
    [self updateBounds];
        
    return self;
}

- (id) initWithComputer:(TemporaryHost*)host andCallback:(id<HostCallback>)callback {
    self = [self init];
    _host = host;
    _callback = callback;
    
    // Use UIContextMenuInteraction on iOS and a standard UILongPressGestureRecognizer
    // on tvOS.
#if !TARGET_OS_TV
    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];
#else
    UILongPressGestureRecognizer* longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hostLongClicked:)];
    [self addGestureRecognizer:longPressRecognizer];
#endif
    
    [self addTarget:self action:@selector(hostClicked) forControlEvents:UIControlEventPrimaryActionTriggered];
    
    [self updateContentsForHost:host];

    return self;
}

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil && _host != nil) {
        [self updateLoop];
    }
}

- (void) updateBounds {
    float x = FLT_MAX;
    float y = FLT_MAX;
    float width = 0;
    float height;
    
    float iconX = _hostIcon.frame.origin.x + _hostIcon.frame.size.width / 2;
    _hostLabel.center = CGPointMake(iconX, _hostIcon.frame.origin.y + _hostIcon.frame.size.height + LABEL_DY);
    
    x = MIN(x, _hostIcon.frame.origin.x);
    x = MIN(x, _hostLabel.frame.origin.x);
    
    y = MIN(y, _hostIcon.frame.origin.y);
    y = MIN(y, _hostLabel.frame.origin.y);

    width = MAX(width, _hostIcon.frame.size.width);
    width = MAX(width, _hostLabel.frame.size.width);
    
    height = _hostIcon.frame.size.height +
        _hostLabel.frame.size.height +
        LABEL_DY / 2;
    
    self.bounds = CGRectMake(x - ITEM_PADDING, y - ITEM_PADDING, width + 2 * ITEM_PADDING, height + 2 * ITEM_PADDING);
#if !TARGET_OS_TV
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:CGRectInset(self.bounds, -8.0, -8.0)
                                                  cornerRadius:16.0
                                                         curve:kCACornerCurveContinuous];
#endif
}

- (void) updateContentsForHost:(TemporaryHost*)host {
    _hostLabel.text = _host.name;
    [_hostLabel sizeToFit];
    
    if (host.state == StateOnline) {
        [_hostSpinner stopAnimating];

        if (host.pairState == PairStateUnpaired) {
            [_hostOverlay setImage:[UIImage imageNamed:@"LockedOverlayIcon"]];
        }
        else {
            [_hostOverlay setImage:nil];
        }
    }
    else if (host.state == StateOffline) {
        [_hostSpinner stopAnimating];
        [_hostOverlay setImage:[UIImage imageNamed:@"ErrorOverlayIcon"]];
    }
    else {
        [_hostSpinner startAnimating];
    }
    
    [self updateBounds];
}

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }
    
    [self updateContentsForHost:_host];
    
    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

- (void) hostLongClicked:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [_callback hostLongClicked:_host view:self];
    }
}

#if !TARGET_OS_TV
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    // We don't want to trigger the primary action at this point, so cancel
    // tracking touch on this view now. This will also have the (intended)
    // effect of removing the touch highlight on this view.
    [self cancelTrackingWithEvent:nil];
    
    [_callback hostLongClicked:_host view:self];
    return nil;
}
#endif

- (void) hostClicked {
    [_callback hostClicked:_host view:self];
}

- (void) addClicked {
    [_callback addHostClicked];
}

@end

#endif
