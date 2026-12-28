#import "DarkProjectEffects.h"

enum {
    DPFirmwareForegroundColor = 0x0004,
    DPFirmwareCustomProfiles = 0x0010,
    DPFirmwareSpeed = 0x0020,
    DPFirmwareForegroundBrightness = 0x0040,
    DPFirmwareBackgroundBrightness = 0x0080,
    DPFirmwareHorizontalDirections = 0x0100,
    DPFirmwareVerticalDirections = 0x0200,
    DPFirmwareRotationDirections = 0x0400,
};

@implementation DPEffect

- (instancetype)initWithMode:(uint8_t)mode name:(NSString *)firmwareName flags:(uint16_t)flags
{
    self = [super init];
    if (!self) {
        return nil;
    }

    _mode = mode;
    _firmwareName = [firmwareName copy];
    NSString *key = [firmwareName.lowercaseString stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSDictionary<NSString *, NSString *> *names = @{
        @"wave": @"Wave",
        @"const": @"Static Color",
        @"breathe": @"Breathing",
        @"heartrate": @"Heartbeat",
        @"point": @"Single Key",
        @"winnower": @"Fan",
        @"stars": @"Stars",
        @"spectrum": @"Spectrum",
        @"plumflower": @"Plum Blossom",
        @"shoot": @"Shoot",
        @"ambilight roate": @"Rotation",
        @"ambilight rotate": @"Rotation",
        @"ripple": @"Ripple",
        @"custom": @"Saved Profile",
        @"close": @"Off",
    };
    _name = names[key] ?: _firmwareName;

    if ((flags & DPFirmwareForegroundColor) && !(flags & DPFirmwareCustomProfiles)) {
        _fields |= DPLightingColor;
    }
    if (flags & DPFirmwareSpeed) _fields |= DPLightingSpeed;
    if (flags & DPFirmwareForegroundBrightness) _fields |= DPLightingForegroundBrightness;
    if (flags & DPFirmwareBackgroundBrightness) _fields |= DPLightingBackgroundBrightness;
    if (!(flags & DPFirmwareRotationDirections)) {
        if (flags & DPFirmwareHorizontalDirections) _directions |= DPDirectionLeft | DPDirectionRight;
        if (flags & DPFirmwareVerticalDirections) _directions |= DPDirectionUp | DPDirectionDown;
    }
    if (_directions) _fields |= DPLightingDirection;
    return self;
}

@end
