//
//  UIAppView.m
//  Moonlight
//
//  Created by Diego Waxemberg on 10/22/14.
//  Copyright (c) 2014 Moonlight Stream. All rights reserved.
//

#import "UIAppView.h"
#import "AppAssetManager.h"

static const float REFRESH_CYCLE = 1.0f;

@implementation UIAppView {
    TemporaryApp* _app;
    UILabel* _appLabel;
    UIView* _appOverlay;
    UIImageView* _appImage;
    NSCache* _artCache;
#if TARGET_OS_TV
    UILabel* _tvNameLabel;
    UIImage* _tvAccentSource;
    UIColor* _tvAccent;
#endif
    id<AppCallback> _callback;
}

static UIImage* noImage;

#if TARGET_OS_TV
// Draws a poster for apps without box art, so they still look like part of a library.
+ (UIImage*) posterForAppName:(NSString*)name {
    static NSCache* posterCache;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        posterCache = [[NSCache alloc] init];
    });
    NSString* key = name ?: @"";
    UIImage* cached = [posterCache objectForKey:key];
    if (cached != nil) {
        return cached;
    }

    // Stable hue per app name
    NSUInteger hash = 5381;
    for (NSUInteger i = 0; i < key.length; i++) {
        hash = hash * 33 + [key characterAtIndex:i];
    }
    CGFloat hue = (hash % 360) / 360.0;
    UIColor* top = [UIColor colorWithHue:hue saturation:0.62 brightness:0.62 alpha:1.0];
    UIColor* bottom = [UIColor colorWithHue:fmod(hue + 0.09, 1.0) saturation:0.78 brightness:0.20 alpha:1.0];

    // Monogram from the first letters of up to two words
    NSMutableString* monogram = [NSMutableString string];
    for (NSString* word in [key componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
        if (word.length > 0 && monogram.length < 2) {
            [monogram appendString:[[word substringToIndex:1] uppercaseString]];
        }
    }

    CGSize size = CGSizeMake(600, 600);
    UIGraphicsImageRendererFormat* format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = 1;
    format.opaque = NO;
    UIGraphicsImageRenderer* renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size format:format];
    UIImage* poster = [renderer imageWithActions:^(UIGraphicsImageRendererContext* context) {
        CGContextRef ctx = context.CGContext;
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:135] addClip];

        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)@[(id)top.CGColor, (id)bottom.CGColor], NULL);
        CGContextDrawLinearGradient(ctx, gradient, CGPointMake(0, 0), CGPointMake(size.width, size.height), 0);
        CGGradientRelease(gradient);
        CGColorSpaceRelease(space);

        NSDictionary* monogramAttrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:(monogram.length > 1 ? 250 : 320) weight:UIFontWeightBold],
            NSForegroundColorAttributeName: [UIColor colorWithWhite:1.0 alpha:0.92],
        };
        CGSize textSize = [monogram sizeWithAttributes:monogramAttrs];
        [monogram drawAtPoint:CGPointMake((size.width - textSize.width) / 2, (size.height - textSize.height) / 2) withAttributes:monogramAttrs];
    }];
    [posterCache setObject:poster forKey:key];
    return poster;
}
#endif

- (id) initWithApp:(TemporaryApp*)app cache:(NSCache*)cache andCallback:(id<AppCallback>)callback {
    self = [super init];
    _app = app;
    _callback = callback;
    _artCache = cache;
    
    // Cache the NoAppImage ourselves to avoid
    // having to load it each time
    if (noImage == nil) {
        noImage = [UIImage imageNamed:@"NoAppImage"];
    }
        
#if TARGET_OS_TV
    // A square icon with the name underneath, like the tvOS Home Screen
    self.frame = CGRectMake(0, 0, 200, 250);
#else
    self.frame = CGRectMake(0, 0, 150, 200);
#endif
    
    [self setAlpha:app.hidden ? 0.4 : 1.0];
    
#if TARGET_OS_TV
    _appImage = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, 200, 200)];
    _appImage.contentMode = UIViewContentModeScaleAspectFit;
    _appImage.masksFocusEffectToContents = YES;
    [self addSubview:_appImage];

    _tvNameLabel = [[UILabel alloc] initWithFrame:CGRectMake(-25, 212, 250, 28)];
    _tvNameLabel.text = app.name;
    _tvNameLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
    _tvNameLabel.textAlignment = NSTextAlignmentCenter;
    _tvNameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    _tvNameLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.6];
    [self addSubview:_tvNameLabel];
#else
    _appImage = [[UIImageView alloc] initWithFrame:self.frame];
    [_appImage setImage:noImage];
    [self addSubview:_appImage];
#endif
    
    // Use UIContextMenuInteraction on iOS and a standard UILongPressGestureRecognizer
    // on tvOS.
#if !TARGET_OS_TV
    UIContextMenuInteraction* rightClickInteraction = [[UIContextMenuInteraction alloc] initWithDelegate:self];
    [self addInteraction:rightClickInteraction];
#else
    UILongPressGestureRecognizer* longPressRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(appLongClicked:)];
    [self addGestureRecognizer:longPressRecognizer];
#endif
    
    [self addTarget:self action:@selector(appClicked:) forControlEvents:UIControlEventPrimaryActionTriggered];
    
    [self addTarget:self action:@selector(buttonSelected:) forControlEvents:UIControlEventTouchDown];
    [self addTarget:self action:@selector(buttonDeselected:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    
#if TARGET_OS_TV
    _appImage.adjustsImageWhenAncestorFocused = YES;
#else
    // Rasterizing the cell layer increases rendering performance by quite a bit
    // but we want it unrasterized for tvOS where it must be scaled.
    self.layer.shouldRasterize = YES;
    self.layer.rasterizationScale = [UIScreen mainScreen].scale;
    self.layer.cornerRadius = 12.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    self.layer.borderWidth = 1.0;
    self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    self.focusEffect = [UIFocusHaloEffect effectWithRoundedRect:self.bounds
                                                  cornerRadius:self.layer.cornerRadius
                                                         curve:kCACornerCurveContinuous];
    [self registerForTraitChanges:@[[UITraitDisplayScale class]] withAction:@selector(updateRasterizationScale)];

    // Allow the button style to change when moused over
    self.pointerInteractionEnabled = YES;
#endif
    
    [self updateAppImage];
    
    return self;
}

#if TARGET_OS_TV
- (UIColor*) tvAccentColor {
    UIImage* image = _appImage.image;
    if (image == nil || image.CGImage == NULL) {
        return nil;
    }
    if (image == _tvAccentSource) {
        return _tvAccent;
    }
    _tvAccentSource = image;
    _tvAccent = nil;

    // Sample the icon small, and average its pixels weighted by how colourful
    // they are, so a white or black background doesn't wash the result out.
    enum { side = 24 };
    uint8_t pixels[side * side * 4];
    memset(pixels, 0, sizeof(pixels));
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(pixels, side, side, 8, side * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (ctx == NULL) {
        return nil;
    }
    CGContextDrawImage(ctx, CGRectMake(0, 0, side, side), image.CGImage);
    CGContextRelease(ctx);

    double sumR = 0, sumG = 0, sumB = 0, total = 0;
    for (int i = 0; i < side * side; i++) {
        double a = pixels[i * 4 + 3] / 255.0;
        if (a < 0.5) {
            continue;
        }
        double r = pixels[i * 4] / 255.0 / a, g = pixels[i * 4 + 1] / 255.0 / a, b = pixels[i * 4 + 2] / 255.0 / a;
        double maxC = MAX(r, MAX(g, b)), minC = MIN(r, MIN(g, b));
        double saturation = maxC > 0 ? (maxC - minC) / maxC : 0;
        double weight = saturation * saturation * maxC;
        sumR += r * weight; sumG += g * weight; sumB += b * weight; total += weight;
    }
    if (total < 4.0) {
        // Essentially a grey icon
        return nil;
    }
    UIColor* average = [UIColor colorWithRed:sumR / total green:sumG / total blue:sumB / total alpha:1.0];
    CGFloat hue, saturation, brightness, alpha;
    if (![average getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha]) {
        return nil;
    }
    _tvAccent = [UIColor colorWithHue:hue saturation:MIN(MAX(saturation, 0.55), 0.85) brightness:0.62 alpha:1.0];
    return _tvAccent;
}

- (void) setTvFocused:(BOOL)focused {
    _tvNameLabel.textColor = [UIColor colorWithWhite:1.0 alpha:focused ? 1.0 : 0.6];
    _tvNameLabel.transform = focused ? CGAffineTransformMakeTranslation(0, 16) : CGAffineTransformIdentity;
}
#endif

- (void)didMoveToSuperview {
    // Start our update loop when we are added to our cell
    if (self.superview != nil) {
        [self updateLoop];
    }
}

#if !TARGET_OS_TV
- (void)updateRasterizationScale {
    CGFloat scale = (self.window.windowScene.screen ?: self.window.screen).scale;
    if (scale <= 0) {
        scale = self.traitCollection.displayScale;
    }
    if (scale > 0) {
        self.layer.rasterizationScale = scale;
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window != nil) {
        [self updateRasterizationScale];
    }
}
#endif

- (void) appClicked:(UIView *)view {
    [_callback appClicked:_app view:view];
}

- (void) appLongClicked:(UILongPressGestureRecognizer*)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        [_callback appLongClicked:_app view:self];
    }
}

#if !TARGET_OS_TV
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    // We don't want to trigger the primary action at this point, so cancel
    // tracking touch on this view now. This will also have the (intended)
    // effect of removing the touch highlight on this view.
    [self cancelTrackingWithEvent:nil];
    
    [_callback appLongClicked:_app view:self];
    return nil;
}
#endif

- (void) updateAppImage {
    if (_appOverlay != nil) {
        [_appOverlay removeFromSuperview];
        _appOverlay = nil;
    }
    if (_appLabel != nil) {
        [_appLabel removeFromSuperview];
        _appLabel = nil;
    }
    
    BOOL noAppImage = false;
    
    // First check the memory cache
    UIImage* appImage = [_artCache objectForKey:_app];
    if (appImage == nil) {
        // Next try to load from the on disk cache
        appImage = [UIImage imageWithContentsOfFile:[AppAssetManager boxArtPathForApp:_app]];
        if (appImage != nil) {
            [_artCache setObject:appImage forKey:_app];
        }
    }
    
    if (appImage != nil) {
        // This size of image might be blank image received from GameStream.
        // TODO: Improve no-app image detection
        if (!(appImage.size.width == 130.f && appImage.size.height == 180.f) && // GFE 2.0
            !(appImage.size.width == 628.f && appImage.size.height == 888.f)) { // GFE 3.0
            [_appImage setImage:appImage];
        } else {
            noAppImage = true;
        }
    } else {
        noAppImage = true;
    }
    
#if TARGET_OS_TV
    if ([_app.id isEqualToString:_app.host.currentGame]) {
        // A compact "running" badge instead of a play glyph covering the art
        UILabel* badge = [[UILabel alloc] init];
        badge.text = @"\u25B6\uFE0E  RUNNING";
        badge.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
        badge.textColor = [UIColor blackColor];
        badge.textAlignment = NSTextAlignmentCenter;
        badge.backgroundColor = [UIColor colorWithRed:0.30 green:0.90 blue:0.52 alpha:1.0];
        badge.layer.cornerRadius = 11;
        badge.layer.cornerCurve = kCACornerCurveContinuous;
        badge.clipsToBounds = YES;
        _appOverlay = badge;
    }

    if (noAppImage) {
        [_appImage setImage:[UIAppView posterForAppName:_app.name]];
    }
#else
    if ([_app.id isEqualToString:_app.host.currentGame]) {
        // Only create the app overlay if needed
        _appOverlay = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"Play"]];
        _appOverlay.layer.shadowColor = [UIColor blackColor].CGColor;
        _appOverlay.layer.shadowOffset = CGSizeMake(0, 0);
        _appOverlay.layer.shadowOpacity = 1;
        _appOverlay.layer.shadowRadius = 4.0;
        _appOverlay.contentMode = UIViewContentModeScaleAspectFit;
    }
    
    if (noAppImage) {
        _appLabel = [[UILabel alloc] init];
        [_appLabel setTextColor:[UIColor whiteColor]];
        [_appLabel setText:_app.name];
        [_appLabel setFont:[UIFont systemFontOfSize:24]];
        [_appLabel setBaselineAdjustment:UIBaselineAdjustmentAlignCenters];
        [_appLabel setTextAlignment:NSTextAlignmentCenter];
        [_appLabel setLineBreakMode:NSLineBreakByWordWrapping];
        [_appLabel setNumberOfLines:0];
    }
#endif
    
    [self positionSubviews];
    
#if TARGET_OS_TV
    [_appImage.overlayContentView addSubview:_appLabel];
    [_appImage.overlayContentView addSubview:_appOverlay];
#else
    [self addSubview:_appLabel];
    [self addSubview:_appOverlay];
#endif
}

- (void) buttonSelected:(id)sender {
    _appImage.layer.opacity = 0.5f;
}
- (void) buttonDeselected:(id)sender {
    _appImage.layer.opacity = 1.0f;
}

- (void) positionSubviews {
#if TARGET_OS_TV
    if (_appOverlay != nil) {
        _appOverlay.frame = CGRectMake(12, 12, 96, 22);
    }
#else
    CGFloat padding = 5.f;
    CGSize frameSize = _appImage.frame.size;
    CGPoint center = _appImage.center;
    
    if (_appLabel != nil) {
        if (_appOverlay != nil) {
            _appOverlay.frame = CGRectMake(0, 0, frameSize.width / 3, frameSize.width / 3);
            _appOverlay.center = CGPointMake(frameSize.width / 2, padding + _appOverlay.frame.size.height / 2);
            
            [_appLabel setFrame:CGRectMake(padding, _appOverlay.frame.size.height + padding, frameSize.width - 2 * padding, frameSize.height - _appOverlay.frame.size.height - 2 * padding)];
        }
        else {
            [_appLabel setFrame:CGRectMake(padding, padding, frameSize.width - 2 * padding, frameSize.height - 2 * padding)];
        }
    }
    else if (_appOverlay != nil) {
        _appOverlay.frame = CGRectMake(0, 0, frameSize.width / 2, frameSize.width / 2);
        _appOverlay.center = center;
    }
#endif
}

- (void) updateLoop {
    // Stop immediately if the view has been detached
    if (self.superview == nil) {
        return;
    }
    
    // Update the app image if neccessary
    if ((_appOverlay != nil && ![_app.id isEqualToString:_app.host.currentGame]) ||
        (_appOverlay == nil && [_app.id isEqualToString:_app.host.currentGame])) {
        [self updateAppImage];
    }
    
#if !TARGET_OS_TV
    // Show no shadow for hidden apps. Because we adjust the opacity of the
    // cells for hidden apps, it makes them look bad when the shadow draws
    // through the app tile.
    self.superview.layer.shadowOpacity = _app.hidden ? 0.0f : 0.45f;
#endif
    
    // Update opacity if neccessary
    [self setAlpha:_app.hidden ? 0.4 : 1.0];
    
    // Queue the next refresh cycle
    [self performSelector:@selector(updateLoop) withObject:self afterDelay:REFRESH_CYCLE];
}

@end
