#import "DarkProjectProfileEditor.h"
#import "DarkProjectUSB.h"
#import <QuartzCore/QuartzCore.h>

typedef struct {
    uint8_t led;
    uint8_t row;
    uint16_t x;
    uint8_t width;
    NSString * __unsafe_unretained label;
    NSString * __unsafe_unretained name;
} DPPhysicalKey;

// Physical ANSI TKL coordinates matched to the v45 scan and LED tables.
static const DPPhysicalKey DPKeys[] = {
    {0x00, 0,   8, 26, @"Esc", @"Esc"},
    {0x01, 0,  62, 26, @"F1", @"F1"},
    {0x02, 0,  90, 26, @"F2", @"F2"},
    {0x03, 0, 117, 26, @"F3", @"F3"},
    {0x04, 0, 144, 26, @"F4", @"F4"},
    {0x05, 0, 184, 26, @"F5", @"F5"},
    {0x06, 0, 211, 26, @"F6", @"F6"},
    {0x07, 0, 239, 26, @"F7", @"F7"},
    {0x08, 0, 266, 26, @"F8", @"F8"},
    {0x09, 0, 306, 26, @"F9", @"F9"},
    {0x0a, 0, 333, 26, @"F10", @"F10"},
    {0x0b, 0, 361, 26, @"F11", @"F11"},
    {0x0c, 0, 388, 26, @"F12", @"F12"},
    {0x0d, 0, 417, 26, @"PrtSc", @"Print Screen"},
    {0x0e, 0, 444, 26, @"ScrLk", @"Scroll Lock"},
    {0x0f, 0, 472, 26, @"Pause", @"Pause"},

    {0x10, 1,   9, 26, @"`", @"Grave Accent"},
    {0x11, 1,  36, 26, @"1", @"1"},
    {0x12, 1,  63, 26, @"2", @"2"},
    {0x13, 1,  90, 26, @"3", @"3"},
    {0x14, 1, 117, 26, @"4", @"4"},
    {0x15, 1, 144, 26, @"5", @"5"},
    {0x16, 1, 171, 26, @"6", @"6"},
    {0x17, 1, 198, 26, @"7", @"7"},
    {0x18, 1, 225, 26, @"8", @"8"},
    {0x19, 1, 252, 26, @"9", @"9"},
    {0x1a, 1, 279, 26, @"0", @"0"},
    {0x1b, 1, 306, 26, @"-", @"-"},
    {0x1c, 1, 334, 26, @"=", @"="},
    {0x1d, 1, 360, 52, @"Backspace", @"Backspace"},
    {0x1e, 1, 417, 26, @"Ins", @"Insert"},
    {0x1f, 1, 445, 26, @"Home", @"Home"},
    {0x20, 1, 472, 26, @"PgUp", @"Page Up"},

    {0x25, 2,   8, 39, @"Tab", @"Tab"},
    {0x26, 2,  49, 26, @"Q", @"Q"},
    {0x27, 2,  77, 26, @"W", @"W"},
    {0x28, 2, 104, 26, @"E", @"E"},
    {0x29, 2, 131, 26, @"R", @"R"},
    {0x2a, 2, 158, 26, @"T", @"T"},
    {0x2b, 2, 185, 26, @"Y", @"Y"},
    {0x2c, 2, 212, 26, @"U", @"U"},
    {0x2d, 2, 239, 26, @"I", @"I"},
    {0x2e, 2, 266, 26, @"O", @"O"},
    {0x2f, 2, 293, 26, @"P", @"P"},
    {0x30, 2, 320, 26, @"[", @"["},
    {0x31, 2, 347, 26, @"]", @"]"},
    {0x32, 2, 374, 38, @"\\", @"Backslash"},
    {0x33, 2, 417, 26, @"Del", @"Delete"},
    {0x34, 2, 444, 26, @"End", @"End"},
    {0x35, 2, 471, 26, @"PgDn", @"Page Down"},

    {0x3a, 3,   8, 46, @"Caps", @"Caps Lock"},
    {0x3b, 3,  56, 26, @"A", @"A"},
    {0x3c, 3,  83, 26, @"S", @"S"},
    {0x3d, 3, 110, 26, @"D", @"D"},
    {0x3e, 3, 137, 26, @"F", @"F"},
    {0x3f, 3, 164, 26, @"G", @"G"},
    {0x40, 3, 191, 26, @"H", @"H"},
    {0x41, 3, 218, 26, @"J", @"J"},
    {0x42, 3, 245, 26, @"K", @"K"},
    {0x43, 3, 272, 26, @"L", @"L"},
    {0x44, 3, 299, 26, @";", @";"},
    {0x45, 3, 326, 26, @"'", @"'"},
    {0x46, 3, 353, 59, @"Enter", @"Enter"},

    {0x4b, 4,   8, 59, @"Shift", @"Left Shift"},
    {0x4d, 4,  70, 26, @"Z", @"Z"},
    {0x4e, 4,  97, 26, @"X", @"X"},
    {0x4f, 4, 124, 26, @"C", @"C"},
    {0x50, 4, 151, 26, @"V", @"V"},
    {0x51, 4, 178, 26, @"B", @"B"},
    {0x52, 4, 205, 26, @"N", @"N"},
    {0x53, 4, 232, 26, @"M", @"M"},
    {0x54, 4, 259, 26, @",", @","},
    {0x55, 4, 287, 26, @".", @"."},
    {0x56, 4, 314, 26, @"/", @"/"},
    {0x58, 4, 341, 71, @"Shift", @"Right Shift"},
    {0x59, 4, 444, 26, @"↑", @"Up Arrow"},

    {0x5e, 5,   9, 31, @"Ctrl", @"Left Control"},
    {0x5f, 5,  40, 31, @"Win", @"Left Windows"},
    {0x60, 5,  77, 31, @"Alt", @"Left Alt"},
    {0x62, 5, 110, 166, @"Space", @"Space"},
    {0x64, 5, 279, 31, @"Alt", @"Right Alt"},
    {0x65, 5, 313, 31, @"Fn", @"Fn"},
    {0x66, 5, 347, 31, @"Menu", @"Application Menu"},
    {0x67, 5, 384, 31, @"Ctrl", @"Right Control"},
    {0x68, 5, 418, 26, @"←", @"Left Arrow"},
    {0x69, 5, 445, 26, @"↓", @"Down Arrow"},
    {0x6a, 5, 472, 26, @"→", @"Right Arrow"},
};

@interface DPProfileDraft : NSObject
@property NSData *original;
@property NSMutableData *edited;
@property uint64_t keyboard;
@end

@implementation DPProfileDraft
@end

@interface DPProfileEditor ()
@property NSWindow *window;
@property NSPopUpButton *slots;
@property NSButton *readButton;
@property NSButton *saveButton;
@property NSButton *activateButton;
@property NSArray<NSButton *> *keys;
@property NSColorWell *color;
@property NSSlider *intensity;
@property NSTextField *selectionLabel;
@property NSTextField *intensityLabel;
@property NSTextField *feedback;
@property NSMutableDictionary<NSNumber *, DPProfileDraft *> *drafts;
@property dispatch_queue_t usbQueue;
@property (copy) void (^activityChanged)(BOOL refreshLighting);
@property (nonatomic, readwrite, getter=isBusy) BOOL busy;
@property NSInteger selectedKey;
@end

@implementation DPProfileEditor

- (instancetype)initWithUSBQueue:(dispatch_queue_t)queue
                  activityChanged:(void (^)(BOOL))activityChanged
{
    self = [super init];
    if (self) {
        _usbQueue = queue;
        _activityChanged = [activityChanged copy];
        _drafts = [NSMutableDictionary dictionary];
        _selectedKey = -1;
    }
    return self;
}

- (void)setAvailable:(BOOL)available
{
    if (_available != available) {
        _available = available;
        [self updateControls];
    }
}

- (void)setKeyboard:(uint64_t)keyboard
{
    if (_keyboard != keyboard) {
        _keyboard = keyboard;
        self.feedback.stringValue = keyboard ? @"Read a slot to load its colors." : @"Connect your KD87A via USB.";
        [self updateControls];
    }
}

- (NSStackView *)rowWithViews:(NSArray<NSView *> *)views
{
    NSStackView *row = [NSStackView stackViewWithViews:views];
    row.alignment = NSLayoutAttributeCenterY;
    row.spacing = 10;
    return row;
}

- (void)createWindow
{
    self.window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 720, 382)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Per-Key RGB";
    self.window.releasedWhenClosed = NO;
    [self.window center];

    self.slots = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    self.slots.accessibilityLabel = @"Profile slot";
    self.slots.target = self;
    self.slots.action = @selector(slotChanged:);
    for (NSUInteger i = 0; i < DPCustomProfileSlots; i++) {
        [self.slots addItemWithTitle:[NSString stringWithFormat:@"Slot %lu", (unsigned long)i + 1]];
    }
    self.readButton = [NSButton buttonWithTitle:@"Read Slot" target:self action:@selector(readSlot:)];
    self.saveButton = [NSButton buttonWithTitle:@"Save to Keyboard" target:self action:@selector(saveSlot:)];
    self.activateButton = [NSButton buttonWithTitle:@"Activate Slot" target:self action:@selector(activateSlot:)];
    NSStackView *actions = [self rowWithViews:@[self.slots, self.readButton, self.saveButton, self.activateButton]];

    NSView *keyboardView = [[NSView alloc] initWithFrame:NSZeroRect];
    keyboardView.translatesAutoresizingMaskIntoConstraints = NO;
    [keyboardView.widthAnchor constraintEqualToConstant:673].active = YES;
    [keyboardView.heightAnchor constraintEqualToConstant:219].active = YES;
    NSMutableArray<NSButton *> *keys = [NSMutableArray array];
    for (NSUInteger index = 0; index < sizeof(DPKeys) / sizeof(*DPKeys); index++) {
        const DPPhysicalKey *key = &DPKeys[index];
        double y = (5 - key->row) * 35 + (key->row == 0 ? 8 : 0);
        NSButton *button = [NSButton buttonWithTitle:key->label target:self action:@selector(selectKey:)];
        button.frame = NSMakeRect((key->x - 8) * 1.36, y, key->width * 1.36 - 2, 31);
        button.tag = (NSInteger)index;
        button.bordered = NO;
        button.wantsLayer = YES;
        button.layer.cornerRadius = 5;
        button.accessibilityLabel = key->name;
        button.toolTip = key->name;
        [keyboardView addSubview:button];
        [keys addObject:button];
    }
    self.keys = keys;

    self.selectionLabel = [NSTextField labelWithString:@"Select a key"];
    self.selectionLabel.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    [self.selectionLabel.widthAnchor constraintEqualToConstant:125].active = YES;
    self.color = [[NSColorWell alloc] initWithFrame:NSZeroRect];
    self.color.accessibilityLabel = @"Key color";
    self.color.target = self;
    self.color.action = @selector(editColor:);
    [self.color.widthAnchor constraintEqualToConstant:48].active = YES;
    [self.color.heightAnchor constraintEqualToConstant:27].active = YES;
    self.intensity = [NSSlider sliderWithValue:255 minValue:0 maxValue:255
                                       target:self action:@selector(changeIntensity:)];
    self.intensity.accessibilityLabel = @"Key intensity";
    self.intensity.continuous = YES;
    [self.intensity.widthAnchor constraintEqualToConstant:125].active = YES;
    self.intensityLabel = [NSTextField labelWithString:@""];
    self.intensityLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
    NSStackView *editor = [self rowWithViews:@[self.selectionLabel, self.color,
        [NSTextField labelWithString:@"Intensity"], self.intensity, self.intensityLabel]];

    self.feedback = [NSTextField wrappingLabelWithString:@""];
    self.feedback.textColor = NSColor.secondaryLabelColor;
    NSStackView *layout = [NSStackView stackViewWithViews:@[actions, keyboardView, editor, self.feedback]];
    layout.translatesAutoresizingMaskIntoConstraints = NO;
    layout.orientation = NSUserInterfaceLayoutOrientationVertical;
    layout.alignment = NSLayoutAttributeLeading;
    layout.spacing = 14;
    NSView *content = self.window.contentView;
    [content addSubview:layout];
    [NSLayoutConstraint activateConstraints:@[
        [layout.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:24],
        [layout.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-23],
        [layout.topAnchor constraintEqualToAnchor:content.topAnchor constant:20],
        [self.feedback.widthAnchor constraintEqualToAnchor:layout.widthAnchor],
    ]];
}

- (DPProfileDraft *)draft
{
    NSInteger index = self.slots.indexOfSelectedItem;
    return index >= 0 ? self.drafts[@(index)] : nil;
}

- (BOOL)draftIsDirty:(DPProfileDraft *)draft
{
    return draft && ![draft.original isEqualToData:draft.edited];
}

- (BOOL)hasUnsavedChanges
{
    for (DPProfileDraft *draft in self.drafts.objectEnumerator) {
        if ([self draftIsDirty:draft]) {
            return YES;
        }
    }
    return NO;
}

- (void)show
{
    if (!self.window) {
        [self createWindow];
        [self slotChanged:nil];
    }
    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [self updateControls];
}

- (void)slotChanged:(id)sender
{
    [self.color deactivate];
    self.selectedKey = -1;
    DPProfileDraft *draft = self.draft;
    if (!draft && self.available && self.keyboard && !self.busy) {
        [self readSlot:nil];
        return;
    }
    if (draft && draft.keyboard != self.keyboard) {
        self.feedback.stringValue = @"Read this slot on the current connection before saving.";
    } else if (draft) {
        self.feedback.stringValue = [self draftIsDirty:draft] ? @"Unsaved changes." : @"Profile loaded.";
    } else {
        self.feedback.stringValue = self.keyboard ? @"Read this slot to load its colors." : @"Connect your KD87A via USB.";
    }
    [self updateControls];
}

- (void)updateControls
{
    if (!self.window) {
        return;
    }
    DPProfileDraft *draft = self.draft;
    BOOL writable = self.available && self.keyboard && !self.busy;
    BOOL bound = draft && draft.keyboard == self.keyboard;
    BOOL dirty = [self draftIsDirty:draft];
    self.slots.enabled = !self.busy;
    self.readButton.enabled = writable;
    self.saveButton.enabled = writable && bound && dirty;
    self.activateButton.enabled = writable && bound && !dirty;
    BOOL selected = draft && self.selectedKey >= 0;
    self.color.enabled = selected && !self.busy;
    self.intensity.enabled = selected && !self.busy;
    if (!selected) {
        self.selectionLabel.stringValue = @"Select a key";
        self.intensityLabel.stringValue = @"";
    }

    const uint8_t *bytes = draft.edited.bytes;
    for (NSUInteger i = 0; i < self.keys.count; i++) {
        NSButton *button = self.keys[i];
        const uint8_t *led = bytes ? bytes + DPKeys[i].led * DPCustomLEDSize : NULL;
        BOOL focused = (NSInteger)i == self.selectedKey;
        button.enabled = draft != nil && !self.busy;
        NSColor *fill = NSColor.quaternaryLabelColor;
        NSColor *ink = NSColor.labelColor;
        if (led) {
            double intensity = led[3] / 255.0;
            double red = led[0] * intensity / 255.0;
            double green = led[1] * intensity / 255.0;
            double blue = led[2] * intensity / 255.0;
            fill = [NSColor colorWithSRGBRed:red green:green blue:blue alpha:1];
            ink = 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.57 ?
                NSColor.blackColor : NSColor.whiteColor;
        }
        button.layer.backgroundColor = fill.CGColor;
        button.layer.borderWidth = focused ? 2 : 0;
        button.layer.borderColor = NSColor.controlAccentColor.CGColor;
        button.attributedTitle = [[NSAttributedString alloc] initWithString:DPKeys[i].label attributes:@{
            NSForegroundColorAttributeName: ink,
            NSFontAttributeName: [NSFont systemFontOfSize:11 weight:NSFontWeightMedium],
        }];
    }
}

- (void)selectKey:(NSButton *)sender
{
    self.selectedKey = sender.tag;
    const DPPhysicalKey *key = &DPKeys[self.selectedKey];
    const uint8_t *bytes = self.draft.edited.bytes;
    if (!bytes) {
        return;
    }
    const uint8_t *led = bytes + key->led * DPCustomLEDSize;
    self.selectionLabel.stringValue = key->name;
    self.color.color = [NSColor colorWithSRGBRed:led[0] / 255.0 green:led[1] / 255.0
                                           blue:led[2] / 255.0 alpha:1];
    self.intensity.integerValue = led[3];
    self.intensityLabel.stringValue = [NSString stringWithFormat:@"%u%%", (unsigned)lround(led[3] * 100.0 / 255)];
    [self updateControls];
}

- (uint8_t *)selectedLED
{
    uint8_t *bytes = self.draft.edited.mutableBytes;
    return !self.busy && bytes && self.selectedKey >= 0 ?
        bytes + DPKeys[self.selectedKey].led * DPCustomLEDSize : NULL;
}

- (void)editColor:(id)sender
{
    uint8_t *led = [self selectedLED];
    NSColor *rgb = [self.color.color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    if (!led || !rgb) {
        return;
    }
    led[0] = (uint8_t)lround(rgb.redComponent * 255);
    led[1] = (uint8_t)lround(rgb.greenComponent * 255);
    led[2] = (uint8_t)lround(rgb.blueComponent * 255);
    self.feedback.stringValue = [self draftIsDirty:self.draft] ? @"Unsaved changes." : @"Profile loaded.";
    [self updateControls];
}

- (void)changeIntensity:(id)sender
{
    uint8_t *led = [self selectedLED];
    if (!led) {
        return;
    }
    led[3] = (uint8_t)lround(self.intensity.doubleValue);
    self.intensityLabel.stringValue = [NSString stringWithFormat:@"%u%%", (unsigned)lround(led[3] * 100.0 / 255)];
    self.feedback.stringValue = [self draftIsDirty:self.draft] ? @"Unsaved changes." : @"Profile loaded.";
    [self updateControls];
}

- (void)beginOperation:(NSString *)status
{
    [self.color deactivate];
    self.busy = YES;
    self.feedback.stringValue = status;
    [self updateControls];
    self.activityChanged(NO);
}

- (void)finishOperation:(NSString *)message refreshLighting:(BOOL)refreshLighting
{
    self.busy = NO;
    self.feedback.stringValue = message;
    [self updateControls];
    self.activityChanged(refreshLighting);
}

- (void)readSlot:(id)sender
{
    if (!self.available || !self.keyboard || self.busy) {
        return;
    }
    if ([self draftIsDirty:self.draft]) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Replace this slot’s unsaved changes?";
        [alert addButtonWithTitle:@"Cancel"];
        [alert addButtonWithTitle:@"Read Slot"];
        if ([alert runModal] != NSAlertSecondButtonReturn || !self.available || !self.keyboard || self.busy) {
            return;
        }
    }
    NSInteger slot = self.slots.indexOfSelectedItem;
    uint64_t keyboard = self.keyboard;
    [self beginOperation:@"Reading the slot…"];
    dispatch_async(self.usbQueue, ^{
        NSString *message;
        NSData *data = DPReadCustomProfile(keyboard, (uint8_t)slot, &message);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (data && self.keyboard == keyboard) {
                DPProfileDraft *draft = [[DPProfileDraft alloc] init];
                draft.original = data;
                draft.edited = [data mutableCopy];
                draft.keyboard = keyboard;
                self.drafts[@(slot)] = draft;
                NSInteger index = self.selectedKey;
                if (index >= 0) {
                    [self selectKey:self.keys[index]];
                }
                [self finishOperation:@"Profile loaded." refreshLighting:NO];
            } else {
                [self finishOperation:data ? @"The keyboard connection changed." : message refreshLighting:NO];
            }
        });
    });
}

- (void)saveSlot:(id)sender
{
    if (!self.saveButton.enabled) {
        return;
    }
    DPProfileDraft *draft = self.draft;
    NSData *edited = [draft.edited copy];
    NSInteger slot = self.slots.indexOfSelectedItem;
    [self beginOperation:@"Saving and checking the slot…"];
    dispatch_async(self.usbQueue, ^{
        NSString *message;
        BOOL saved = DPWriteCustomProfile(draft.keyboard, (uint8_t)slot, draft.original, edited, &message);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (saved) {
                draft.original = edited;
            }
            [self finishOperation:saved ? @"Profile saved and verified." : message refreshLighting:NO];
        });
    });
}

- (void)activateSlot:(id)sender
{
    if (!self.activateButton.enabled) {
        return;
    }
    uint64_t keyboard = self.keyboard;
    NSInteger slot = self.slots.indexOfSelectedItem;
    [self beginOperation:@"Activating the saved profile…"];
    dispatch_async(self.usbQueue, ^{
        NSString *message;
        BOOL activated = DPActivateCustomProfile(keyboard, (uint8_t)slot, &message);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self finishOperation:activated ? @"Saved profile is active." : message refreshLighting:activated];
        });
    });
}

@end
