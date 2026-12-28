#import <Cocoa/Cocoa.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "DarkProjectEffects.h"
#import "DarkProjectFirmware.h"
#import "DarkProjectProfileEditor.h"

typedef NS_ENUM(NSUInteger, DPLightingState) {
    DPDisconnected,
    DPReading,
    DPReady,
    DPQueued,
    DPWriting,
    DPFailed,
};

static const NSTimeInterval DPWriteInterval = 0.09;

static NSString *KeyReportingTitle(DPKeyReportingStatus status)
{
    switch (status) {
        case DPKeyReportingOff: return @"Additional HID key reporting is off";
        case DPKeyReportingOn: return @"Additional HID key reporting is on";
        case DPKeyReportingUnsupported: return @"Additional HID key reporting status requires KD87A v45";
        case DPKeyReportingUnavailable: return @"Additional HID key reporting status unavailable";
    }
}

@interface KeyboardApp : NSObject <NSApplicationDelegate>
@property NSWindow *window;
@property NSStatusItem *statusItem;
@property NSMenuItem *trayStatus;
@property NSMenuItem *keyReportingMenu;
@property NSMenuItem *trayEffects;
@property NSMenuItem *profileMenu;
@property NSMenuItem *firmwareMenu;
@property NSMenuItem *quitMenu;
@property NSPopUpButton *modes;
@property NSPopUpButton *directions;
@property NSColorWell *color;
@property NSSlider *speed;
@property NSSlider *foreground;
@property NSSlider *background;
@property NSTextField *speedValue;
@property NSTextField *foregroundValue;
@property NSTextField *backgroundValue;
@property NSTextField *feedback;
@property NSButton *reload;
@property NSProgressIndicator *firmwareProgress;
@property DPProfileEditor *profileEditor;
@property NSGridView *form;
@property NSTimer *timer;
@property NSTimer *writeTimer;
@property dispatch_queue_t usbQueue;
@property NSArray<DPEffect *> *effects;
@property DPEffect *selected;
@property DPLightingValues values;
@property DPLightingFields dirtyFields;
@property DPLightingState state;
@property DPKeyReportingStatus keyReporting;
@property uint64_t keyboard;
@property NSUInteger generation;
@property BOOL busy;
@property BOOL pending;
@property BOOL settingsReady;
@property NSString *detail;
@property BOOL firmwareFlow;
@property BOOL flashing;
@property NSString *firmwareStage;
@end

@implementation KeyboardApp

- (void)applicationDidFinishLaunching:(NSNotification *)notification
{
    self.usbQueue = dispatch_queue_create("local.darkproject.keyboardrgb.usb", DISPATCH_QUEUE_SERIAL);
    [self createMenuBarItem];
    [self createWindow];
    [self pollConnection:nil];
    self.timer = [NSTimer timerWithTimeInterval:1 target:self
                                      selector:@selector(pollConnection:) userInfo:nil repeats:YES];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [self showWindow:nil];
}

- (void)createMenuBarItem
{
    self.statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.statusItem.button.image = [NSImage imageWithSystemSymbolName:@"keyboard"
                                               accessibilityDescription:@"Dark Project RGB"];
    self.statusItem.button.toolTip = @"Dark Project RGB";

    NSMenu *tray = [[NSMenu alloc] initWithTitle:@"Dark Project RGB"];
    tray.autoenablesItems = NO;
    self.trayStatus = [[NSMenuItem alloc] initWithTitle:@"Looking for keyboard…"
                                                action:NULL keyEquivalent:@""];
    self.trayStatus.enabled = NO;
    [tray addItem:self.trayStatus];
    self.keyReportingMenu = [tray addItemWithTitle:KeyReportingTitle(DPKeyReportingUnavailable)
        action:@selector(reload:) keyEquivalent:@""];
    self.keyReportingMenu.target = self;
    self.keyReportingMenu.toolTip = @"Read the keyboard status again.";
    self.keyReportingMenu.enabled = NO;
    [tray addItem:NSMenuItem.separatorItem];
    [tray addItemWithTitle:@"Open Settings…" action:@selector(showWindow:) keyEquivalent:@""].target = self;
    self.trayEffects = [tray addItemWithTitle:@"Effects" action:NULL keyEquivalent:@""];
    self.trayEffects.submenu = [[NSMenu alloc] initWithTitle:@"Effects"];
    self.trayEffects.submenu.autoenablesItems = NO;
    [tray addItem:NSMenuItem.separatorItem];
    self.profileMenu = [tray addItemWithTitle:@"Per-Key RGB…" action:@selector(showProfiles:) keyEquivalent:@""];
    self.profileMenu.target = self;
    self.firmwareMenu = [tray addItemWithTitle:@"Firmware Update…" action:@selector(chooseFirmware:) keyEquivalent:@""];
    self.firmwareMenu.target = self;
    self.quitMenu = [tray addItemWithTitle:@"Quit Dark Project RGB" action:@selector(terminate:) keyEquivalent:@"q"];
    self.quitMenu.target = NSApp;
    self.statusItem.menu = tray;
}

- (void)createWindow
{
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 455, 395)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Dark Project RGB";
    self.window.releasedWhenClosed = NO;
    [self.window center];

    NSTextField *title = [NSTextField labelWithString:@"Keyboard Lighting"];
    title.font = [NSFont systemFontOfSize:23 weight:NSFontWeightSemibold];

    self.modes = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.modes.accessibilityLabel = @"Effect";
    self.modes.target = self;
    self.modes.action = @selector(selectEffect:);
    [self.modes.widthAnchor constraintEqualToConstant:225].active = YES;

    self.color = [[NSColorWell alloc] initWithFrame:NSZeroRect];
    self.color.accessibilityLabel = @"Color";
    self.color.target = self;
    self.color.action = @selector(changeSetting:);
    self.color.tag = DPLightingColor;
    [self.color.widthAnchor constraintEqualToConstant:48].active = YES;
    [self.color.heightAnchor constraintEqualToConstant:28].active = YES;

    self.speed = [self sliderWithMaximum:DPMaxSpeed label:@"Speed" field:DPLightingSpeed];
    self.speed.numberOfTickMarks = DPMaxSpeed + 1;
    self.speed.allowsTickMarkValuesOnly = YES;
    self.foreground = [self sliderWithMaximum:DPMaxBrightness label:@"Brightness" field:DPLightingForegroundBrightness];
    self.background = [self sliderWithMaximum:DPMaxBrightness label:@"Background Brightness" field:DPLightingBackgroundBrightness];

    self.speedValue = [self valueLabel];
    self.foregroundValue = [self valueLabel];
    self.backgroundValue = [self valueLabel];

    self.directions = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.directions.accessibilityLabel = @"Direction";
    self.directions.target = self;
    self.directions.action = @selector(changeSetting:);
    self.directions.tag = DPLightingDirection;

    self.form = [NSGridView gridViewWithViews:@[
        @[[NSTextField labelWithString:@"Effect"], self.modes],
        @[[NSTextField labelWithString:@"Color"], self.color],
        @[[NSTextField labelWithString:@"Speed"], [self pair:self.speed value:self.speedValue]],
        @[[NSTextField labelWithString:@"Brightness"], [self pair:self.foreground value:self.foregroundValue]],
        @[[NSTextField labelWithString:@"Background Brightness"], [self pair:self.background value:self.backgroundValue]],
        @[[NSTextField labelWithString:@"Direction"], self.directions],
    ]];
    [self.form columnAtIndex:0].xPlacement = NSGridCellPlacementLeading;
    [self.form columnAtIndex:1].xPlacement = NSGridCellPlacementLeading;
    self.form.rowAlignment = NSGridRowAlignmentNone;
    self.form.columnSpacing = 16;
    self.form.rowSpacing = 12;

    self.feedback = [NSTextField wrappingLabelWithString:@""];
    self.feedback.textColor = NSColor.secondaryLabelColor;
    self.reload = [NSButton buttonWithTitle:@"Read Again" target:self action:@selector(reload:)];
    NSStackView *footer = [NSStackView stackViewWithViews:@[self.feedback, self.reload]];
    footer.alignment = NSLayoutAttributeCenterY;
    footer.spacing = 10;
    [self.feedback setContentHuggingPriority:NSLayoutPriorityDefaultLow
                             forOrientation:NSLayoutConstraintOrientationHorizontal];

    self.firmwareProgress = [[NSProgressIndicator alloc] initWithFrame:NSZeroRect];
    self.firmwareProgress.style = NSProgressIndicatorStyleBar;
    self.firmwareProgress.indeterminate = NO;
    self.firmwareProgress.minValue = 0;
    self.firmwareProgress.maxValue = 1;
    self.firmwareProgress.accessibilityLabel = @"Firmware update progress";
    NSStackView *layout = [NSStackView stackViewWithViews:@[title, self.form, footer, self.firmwareProgress]];
    layout.orientation = NSUserInterfaceLayoutOrientationVertical;
    layout.alignment = NSLayoutAttributeLeading;
    layout.spacing = 22;
    layout.translatesAutoresizingMaskIntoConstraints = NO;
    NSView *content = self.window.contentView;
    [content addSubview:layout];
    [NSLayoutConstraint activateConstraints:@[
        [layout.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:24],
        [layout.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-24],
        [layout.topAnchor constraintEqualToAnchor:content.topAnchor constant:24],
        [footer.widthAnchor constraintEqualToAnchor:layout.widthAnchor],
        [self.firmwareProgress.widthAnchor constraintEqualToAnchor:layout.widthAnchor],
    ]];
}

- (NSSlider *)sliderWithMaximum:(uint8_t)maximum label:(NSString *)label field:(DPLightingFields)field
{
    NSSlider *slider = [NSSlider sliderWithValue:0 minValue:0 maxValue:maximum
                                        target:self action:@selector(changeSetting:)];
    slider.continuous = YES;
    slider.accessibilityLabel = label;
    slider.tag = field;
    [slider.widthAnchor constraintEqualToConstant:155].active = YES;
    return slider;
}

- (NSTextField *)valueLabel
{
    NSTextField *label = [NSTextField labelWithString:@""];
    label.alignment = NSTextAlignmentRight;
    label.font = [NSFont monospacedDigitSystemFontOfSize:13 weight:NSFontWeightRegular];
    [label.widthAnchor constraintEqualToConstant:41].active = YES;
    return label;
}

- (NSStackView *)pair:(NSView *)control value:(NSTextField *)value
{
    NSStackView *pair = [NSStackView stackViewWithViews:@[control, value]];
    pair.alignment = NSLayoutAttributeCenterY;
    pair.spacing = 8;
    return pair;
}

- (void)showWindow:(id)sender
{
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)rebuildEffectMenus
{
    [self.modes removeAllItems];
    [self.trayEffects.submenu removeAllItems];
    for (DPEffect *effect in self.effects) {
        NSMenuItem *choice = [[NSMenuItem alloc] initWithTitle:effect.name action:NULL keyEquivalent:@""];
        choice.tag = effect.mode;
        [self.modes.menu addItem:choice];
        NSMenuItem *item = [self.trayEffects.submenu addItemWithTitle:effect.name
            action:@selector(selectEffect:) keyEquivalent:@""];
        item.target = self;
        item.tag = effect.mode;
    }
}

- (void)populateControls
{
    [self.directions removeAllItems];
    DPEffect *effect = self.selected;
    const uint8_t orderedDirections[] = {1, 0, 2, 3};
    NSArray<NSString *> *directionNames = @[@"From Right", @"From Left", @"From Top", @"From Bottom"];
    for (NSUInteger i = 0; i < sizeof(orderedDirections); i++) {
        uint8_t direction = orderedDirections[i];
        if (effect.directions & (1u << direction)) {
            [self.directions addItemWithTitle:directionNames[direction]];
            self.directions.lastItem.tag = direction;
        }
    }
    if (![self.directions selectItemWithTag:self.values.direction]) {
        [self.directions selectItem:nil];
    }

    DPLightingValues values = self.values;
    self.speed.integerValue = values.speed;
    self.foreground.integerValue = values.foregroundBrightness;
    self.background.integerValue = values.backgroundBrightness;
    self.color.color = [NSColor colorWithSRGBRed:values.red / 255.0 green:values.green / 255.0
                                           blue:values.blue / 255.0 alpha:1];
    [self updateValueLabels];
}

- (void)updateValueLabels
{
    self.speedValue.stringValue = [NSString stringWithFormat:@"%ld", (long)self.speed.integerValue];
    self.foregroundValue.stringValue =
        [NSString stringWithFormat:@"%.0f%%", 100 * self.foreground.doubleValue / DPMaxBrightness];
    self.backgroundValue.stringValue =
        [NSString stringWithFormat:@"%.0f%%", 100 * self.background.doubleValue / DPMaxBrightness];
}

- (void)render
{
    NSString *status;
    switch (self.state) {
        case DPDisconnected: status = self.detail ?: @"Connect your keyboard via USB."; break;
        case DPReading: status = @"Reading keyboard effects…"; break;
        case DPReady: status = self.detail ?: @"Changes apply automatically."; break;
        case DPQueued: status = @"Waiting to apply changes…"; break;
        case DPWriting: status = @"Applying changes…"; break;
        case DPFailed: status = self.detail ?: @"Could not communicate with the keyboard."; break;
    }

    BOOL editingProfile = self.profileEditor.isBusy;
    BOOL canSelect = !self.firmwareFlow && !editingProfile && self.keyboard && self.effects.count &&
        self.state != DPReading && self.state != DPFailed;
    BOOL canEdit = canSelect && self.settingsReady;
    self.modes.enabled = canSelect;
    self.trayEffects.enabled = canSelect;
    if (self.selected) {
        [self.modes selectItemWithTag:self.selected.mode];
    } else {
        [self.modes selectItem:nil];
    }
    for (NSMenuItem *item in self.trayEffects.submenu.itemArray) {
        item.enabled = canSelect;
        item.state = self.selected && item.tag == self.selected.mode ? NSControlStateValueOn : NSControlStateValueOff;
    }
    self.reload.hidden = self.state != DPFailed || self.firmwareFlow;
    self.reload.enabled = self.keyboard && !self.busy && !self.firmwareFlow && !editingProfile;
    self.keyReportingMenu.enabled = self.reload.enabled && !self.pending && self.state != DPReading;
    self.keyReportingMenu.title = self.flashing ? KeyReportingTitle(DPKeyReportingUnavailable) :
        self.state == DPReading ? @"Reading additional HID key reporting status…" :
        KeyReportingTitle(self.keyReporting);
    self.profileMenu.enabled = !self.firmwareFlow;
    self.firmwareMenu.enabled = !self.firmwareFlow && !self.busy && !self.pending && !editingProfile;
    self.profileEditor.available = !self.firmwareFlow && !self.busy && !self.pending;
    self.quitMenu.enabled = !self.flashing && !editingProfile;
    self.firmwareProgress.hidden = !self.flashing;

    DPLightingFields supported = self.selected.fields;
    NSArray<NSControl *> *controls = @[self.color, self.speed, self.foreground, self.background, self.directions];
    for (NSUInteger index = 0; index < controls.count; index++) {
        NSControl *control = controls[index];
        BOOL shown = (supported & control.tag) != 0;
        [self.form rowAtIndex:(NSInteger)index + 1].hidden = !shown;
        control.enabled = canEdit && shown;
    }

    self.feedback.stringValue = self.flashing ? self.firmwareStage : status;
    self.feedback.textColor = self.state == DPFailed && !self.flashing ?
        NSColor.systemRedColor : NSColor.secondaryLabelColor;
    self.trayStatus.title = self.flashing ? self.firmwareStage :
        (self.state == DPReady && self.selected ? self.selected.name : status);
}

- (void)pollConnection:(NSTimer *)timer
{
    if (self.firmwareFlow) {
        return;
    }
    NSString *status;
    uint64_t keyboard = DPKeyboardIdentity(&status);
    if (keyboard == self.keyboard && keyboard) {
        return;
    }
    if (keyboard != self.keyboard) {
        self.keyboard = keyboard;
        self.profileEditor.keyboard = keyboard;
        self.generation++;
        [self.writeTimer invalidate];
        self.writeTimer = nil;
        self.pending = NO;
        self.dirtyFields = 0;
        self.selected = nil;
        self.settingsReady = NO;
        self.keyReporting = DPKeyReportingUnavailable;
        self.effects = @[];
        [self rebuildEffectMenus];
    }
    if (!keyboard) {
        self.state = DPDisconnected;
        self.detail = status;
        [self render];
        return;
    }
    self.state = DPReading;
    [self render];
    [self startReading];
}

- (void)reload:(id)sender
{
    if (sender == self.keyReportingMenu && !self.keyReportingMenu.enabled) {
        return;
    }
    if (self.firmwareFlow || self.profileEditor.isBusy) {
        return;
    }
    self.state = DPReading;
    self.settingsReady = NO;
    [self render];
    [self startReading];
}

- (void)startReading
{
    if (self.busy || self.state != DPReading) {
        return;
    }
    self.busy = YES;
    uint64_t keyboard = self.keyboard;
    NSUInteger generation = self.generation;
    dispatch_async(self.usbQueue, ^{
        NSString *message;
        NSArray<DPEffect *> *catalog;
        DPLightingSnapshot snapshot = {0};
        BOOL ok = DPSyncLighting(keyboard, &catalog, &snapshot, &message);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy = NO;
            if (generation != self.generation) {
                [self startReading];
                return;
            }
            self.keyReporting = snapshot.keyReporting;
            if (ok) {
                self.effects = catalog;
                if (snapshot.mode < catalog.count) {
                    self.selected = catalog[snapshot.mode];
                } else {
                    self.selected = nil;
                }
                self.values = snapshot.values;
                self.settingsReady = self.selected != nil;
                self.state = DPReady;
                self.detail = self.selected ? nil :
                    [NSString stringWithFormat:@"Active effect 0x%02x is missing from the catalog.", (unsigned)snapshot.mode];
                [self rebuildEffectMenus];
                [self populateControls];
            } else {
                self.state = DPFailed;
                self.detail = message;
            }
            [self render];
        });
    });
}

- (void)selectEffect:(id)sender
{
    NSInteger mode = [sender isKindOfClass:NSPopUpButton.class] ? [sender selectedTag] : [sender tag];
    if (!self.modes.enabled || mode < 0 || (NSUInteger)mode >= self.effects.count) {
        return;
    }
    DPEffect *effect = self.effects[(NSUInteger)mode];
    if (self.selected == effect) {
        return;
    }
    self.selected = effect;
    self.settingsReady = NO;
    self.dirtyFields = 0;
    [self scheduleWrite];
}

- (void)changeSetting:(NSControl *)sender
{
    DPLightingFields field = (DPLightingFields)sender.tag;
    if (!self.settingsReady || !sender.enabled || !(field & self.selected.fields)) {
        return;
    }

    DPLightingValues values = self.values;
    switch (field) {
        case DPLightingSpeed: values.speed = (uint8_t)sender.integerValue; break;
        case DPLightingForegroundBrightness: values.foregroundBrightness = (uint8_t)lround(sender.doubleValue); break;
        case DPLightingBackgroundBrightness: values.backgroundBrightness = (uint8_t)lround(sender.doubleValue); break;
        case DPLightingDirection: values.direction = (uint8_t)self.directions.selectedTag; break;
        case DPLightingColor: {
            NSColor *rgb = [self.color.color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
            if (!rgb) {
                return;
            }
            values.red = (uint8_t)lround(rgb.redComponent * 255);
            values.green = (uint8_t)lround(rgb.greenComponent * 255);
            values.blue = (uint8_t)lround(rgb.blueComponent * 255);
            break;
        }
        default: return;
    }
    self.values = values;
    self.dirtyFields |= field;
    [self updateValueLabels];
    [self scheduleWrite];
}

- (void)scheduleWrite
{
    self.pending = YES;
    self.state = self.busy ? DPWriting : DPQueued;
    [self render];
    if (self.busy || self.writeTimer) {
        return;
    }
    self.writeTimer = [NSTimer timerWithTimeInterval:DPWriteInterval target:self
        selector:@selector(writeTimerFired:) userInfo:nil repeats:NO];
    [NSRunLoop.mainRunLoop addTimer:self.writeTimer forMode:NSRunLoopCommonModes];
}

- (void)writeTimerFired:(NSTimer *)timer
{
    self.writeTimer = nil;
    [self startWriting];
}

- (void)startWriting
{
    if (self.firmwareFlow || self.profileEditor.isBusy || self.busy || !self.pending || !self.keyboard || !self.selected) {
        return;
    }
    self.busy = YES;
    self.pending = NO;
    self.state = DPWriting;
    uint64_t keyboard = self.keyboard;
    NSUInteger generation = self.generation;
    DPEffect *effect = self.selected;
    DPLightingFields changes = self.dirtyFields;
    DPLightingValues values = self.values;
    self.dirtyFields = 0;
    [self render];
    dispatch_async(self.usbQueue, ^{
        NSString *message;
        DPLightingSnapshot snapshot = {0};
        BOOL ok = DPApplyLighting(keyboard, effect, changes, values, &snapshot, &message);
        dispatch_async(dispatch_get_main_queue(), ^{
            self.busy = NO;
            if (generation != self.generation) {
                [self startReading];
                return;
            }
            if (self.pending) {
                if (self.selected == effect && !ok) {
                    self.dirtyFields |= changes;
                }
                [self scheduleWrite];
                return;
            }
            self.state = ok ? DPReady : DPFailed;
            self.detail = message;
            if (ok) {
                self.values = snapshot.values;
                if (!self.settingsReady) {
                    self.settingsReady = YES;
                    [self populateControls];
                }
            }
            [self render];
        });
    });
}

- (void)showFirmwareMessage:(NSString *)title detail:(NSString *)detail
{
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = detail;
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
}

- (void)chooseFirmware:(id)sender
{
    if (self.firmwareFlow || self.profileEditor.isBusy || self.busy || self.pending) {
        return;
    }
    [self showWindow:nil];
    NSString *message;
    uint64_t keyboard = DPKeyboardIdentity(&message);
    DPFirmwareTarget target;
    if (!keyboard || !DPCheckFirmwareTarget(keyboard, &target, &message)) {
        [self showFirmwareMessage:@"Firmware Update" detail:message];
        return;
    }

    self.firmwareFlow = YES;
    [self render];
    NSOpenPanel *panel = NSOpenPanel.openPanel;
    panel.title = @"Choose the KD87A Windows Updater";
    panel.message = @"Select the original update.exe containing firmware v45.";
    panel.prompt = @"Verify";
    panel.allowedContentTypes = @[[UTType typeWithFilenameExtension:@"exe"] ?: UTTypeData];
    panel.allowsMultipleSelection = NO;
    panel.canChooseDirectories = NO;
    panel.canChooseFiles = YES;
    if ([panel runModal] == NSModalResponseOK) {
        NSData *image = DPLoadFirmwareImage(panel.URL, &message);
        if (image) {
            NSAlert *confirm = [[NSAlert alloc] init];
            confirm.alertStyle = NSAlertStyleWarning;
            confirm.messageText = @"Install firmware v45?";
            confirm.informativeText = [NSString stringWithFormat:
                @"USB device %04x:%04x is running v%02x. The selected image was verified. "
                 "Keep the keyboard connected until the update finishes.",
                DPFirmwareVID, DPFirmwarePID, (unsigned)target.version];
            [confirm addButtonWithTitle:@"Cancel"];
            [confirm addButtonWithTitle:@"Install v45"].keyEquivalent = @"";
            if ([confirm runModal] == NSAlertSecondButtonReturn) {
                [self flashFirmware:image target:target];
                return;
            }
        } else {
            [self showFirmwareMessage:@"Could Not Verify the Firmware" detail:message];
        }
    }
    self.firmwareFlow = NO;
    [self pollConnection:nil];
    [self render];
}

- (void)flashFirmware:(NSData *)image target:(DPFirmwareTarget)target
{
    self.flashing = YES;
    self.firmwareStage = @"Checking the keyboard…";
    self.firmwareProgress.doubleValue = 0;
    [self render];
    dispatch_async(self.usbQueue, ^{
        NSProcessInfo *process = NSProcessInfo.processInfo;
        id activity = [process beginActivityWithOptions:NSActivityUserInitiated | NSActivityIdleSystemSleepDisabled
                                                reason:@"Updating KD87A keyboard firmware"];
        __block NSString *previousStage = nil;
        __block NSInteger previousPercent = -1;
        NSString *message;
        BOOL success = DPInstallFirmware(target, image, ^(NSString *stage, double fraction) {
            NSInteger percent = (NSInteger)floor(100 * fraction);
            if (percent != previousPercent || ![stage isEqualToString:previousStage]) {
                previousStage = stage;
                previousPercent = percent;
                dispatch_async(dispatch_get_main_queue(), ^{
                    self.firmwareStage = stage;
                    self.firmwareProgress.doubleValue = fraction;
                    [self render];
                });
            }
        }, &message);
        [process endActivity:activity];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.flashing = NO;
            self.firmwareFlow = NO;
            [self pollConnection:nil];
            [self render];
            [self showFirmwareMessage:success ? @"Firmware Update Complete" : @"Firmware Update Stopped"
                                detail:message];
        });
    });
}

- (void)showProfiles:(id)sender
{
    if (self.firmwareFlow) {
        return;
    }
    if (!self.profileEditor) {
        __weak KeyboardApp *app = self;
        self.profileEditor = [[DPProfileEditor alloc] initWithUSBQueue:self.usbQueue
            activityChanged:^(BOOL refreshLighting) {
                if (refreshLighting) {
                    [app reload:nil];
                } else {
                    [app render];
                }
            }];
        self.profileEditor.keyboard = self.keyboard;
    }
    [self render];
    [self.profileEditor show];
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender
{
    if (self.flashing || self.profileEditor.isBusy) {
        return NSTerminateCancel;
    }
    if (!self.profileEditor.hasUnsavedChanges) {
        return NSTerminateNow;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Quit with unsaved RGB edits?";
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Discard and Quit"];
    return [alert runModal] == NSAlertSecondButtonReturn ? NSTerminateNow : NSTerminateCancel;
}

@end

int main(int argc, const char *argv[])
{
    @autoreleasepool {
        if (argc == 2 && strcmp(argv[1], "--check-usb") == 0) {
            NSString *message;
            NSArray<DPEffect *> *catalog;
            DPLightingSnapshot snapshot;
            uint64_t keyboard = DPKeyboardIdentity(&message);
            if (!keyboard || !DPSyncLighting(keyboard, &catalog, &snapshot, &message)) {
                fprintf(stderr, "%s\n", message.UTF8String);
                return 1;
            }
            printf("Keyboard responded. Active effect: 0x%02x\n", (unsigned)snapshot.mode);
            printf("%s\n", KeyReportingTitle(snapshot.keyReporting).UTF8String);
            for (DPEffect *effect in catalog) {
                printf("%02x  %s\n", (unsigned)effect.mode, effect.firmwareName.UTF8String);
            }
            return 0;
        }

        NSApplication *app = NSApplication.sharedApplication;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) KeyboardApp *delegate = [[KeyboardApp alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
