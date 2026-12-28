#import "DarkProjectEffects.h"
#import "DarkProjectFirmware.h"
#import <IOKit/hid/IOHIDLib.h>

enum {
    DPVendor = 0x1a2c,
    DPProduct = 0x1514,
    DPAlternateProduct = 0x1512,
    DPReportLength = 520,
    DPReportHeaderLength = 8,
    DPSettingsLength = 9,
    DPDeviceInfoCommand = 0x01,
    DPDeviceStateCommand = 0x02,
    DPEffectInfoCommand = 0x03,
    DPModeCommand = 0x04,
    DPSettingsCommand = 0x05,
    DPCustomProfileCommand = 0x07,
    DPCustomSlotCommand = 0x08,
    DPCustomEffect = 0x0c,
    DPReadFlag = 0x80,
    DPDeviceInfoLength = 90,
    DPEffectInfoLength = 62,
    DPEffectCountOffset = 80,
    DPKeyReportingOffset = 8,
    DPKeyReportingMask = 1 << 5,
};

enum {
    DPForegroundOffset = 0,
    DPBackgroundOffset = 1,
    DPOptionsOffset = 2,
    DPRedOffset = 3,
    DPGreenOffset = 4,
    DPBlueOffset = 5,
    DPSpeedMask = 0x0f,
    DPDirectionMask = 0x30,
    DPDirectionShift = 4,
    DPAutoColorFlag = 0x80,
};

// The caller owns the returned service.
static io_service_t FindKeyboard(NSString **message)
{
    NSMutableDictionary *matching = CFBridgingRelease(IOServiceMatching("IOHIDDevice"));
    if (!matching) {
        *message = @"Could not initialize HID discovery.";
        return IO_OBJECT_NULL;
    }
    matching[@"IOPropertyMatch"] = @{
        @"Transport": @"USB",
        @"VendorID": @(DPVendor),
        @"PrimaryUsagePage": @0xff00,
        @"MaxFeatureReportSize": @(DPReportLength),
    };

    io_iterator_t iterator = IO_OBJECT_NULL;
    kern_return_t result = IOServiceGetMatchingServices(kIOMainPortDefault,
                                                        CFBridgingRetain(matching), &iterator);
    if (result != KERN_SUCCESS) {
        *message = [NSString stringWithFormat:@"HID discovery failed (0x%08x).", (unsigned)result];
        return IO_OBJECT_NULL;
    }

    io_service_t keyboard = IO_OBJECT_NULL;
    io_service_t service;
    while ((service = IOIteratorNext(iterator))) {
        NSNumber *product = CFBridgingRelease(IORegistryEntryCreateCFProperty(
            service, CFSTR("ProductID"), kCFAllocatorDefault, 0));
        if (product.intValue != DPProduct && product.intValue != DPAlternateProduct) {
            IOObjectRelease(service);
            continue;
        }
        if (keyboard) {
            IOObjectRelease(service);
            IOObjectRelease(keyboard);
            IOObjectRelease(iterator);
            *message = @"Multiple lighting interfaces found. Connect one keyboard.";
            return IO_OBJECT_NULL;
        }
        keyboard = service;
    }
    IOObjectRelease(iterator);
    *message = keyboard ? @"Keyboard connected" : @"Connect your keyboard via USB.";
    return keyboard;
}

uint64_t DPKeyboardIdentity(NSString **message)
{
    io_service_t service = FindKeyboard(message);
    uint64_t identity = 0;
    if (service) {
        if (IORegistryEntryGetRegistryEntryID(service, &identity) != KERN_SUCCESS) {
            identity = 0;
            *message = @"Could not identify the HID connection.";
        }
        IOObjectRelease(service);
    }
    return identity;
}

static IOHIDDeviceRef OpenKeyboard(uint64_t identity, NSString **message)
{
    io_service_t service = FindKeyboard(message);
    if (!service) {
        return NULL;
    }
    uint64_t current = 0;
    if (IORegistryEntryGetRegistryEntryID(service, &current) != KERN_SUCCESS || current != identity) {
        IOObjectRelease(service);
        *message = @"The keyboard connection changed.";
        return NULL;
    }
    IOHIDDeviceRef device = IOHIDDeviceCreate(kCFAllocatorDefault, service);
    IOObjectRelease(service);
    if (!device) {
        *message = @"Could not create the keyboard HID connection.";
        return NULL;
    }
    IOReturn result = IOHIDDeviceOpen(device, kIOHIDOptionsTypeNone);
    if (result != kIOReturnSuccess) {
        *message = [NSString stringWithFormat:@"Could not open the HID interface (0x%08x).",
                    (unsigned)result];
        CFRelease(device);
        return NULL;
    }
    return device;
}

static BOOL SendReport(IOHIDDeviceRef device, uint8_t command, uint8_t index, uint8_t offset,
                       const uint8_t *payload, uint16_t length, NSString **message)
{
    uint8_t report[DPReportLength] = {offset, 0, 0, 0, (uint8_t)length, (uint8_t)(length >> 8), command, index};
    if (payload) {
        memcpy(report + DPReportHeaderLength, payload, length);
    }
    IOReturn result = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0,
                                          report, sizeof(report));
    if (result != kIOReturnSuccess) {
        *message = [NSString stringWithFormat:@"Could not send command 0x%02x (0x%08x).",
                    (unsigned)command, (unsigned)result];
    }
    return result == kIOReturnSuccess;
}

static BOOL ReadReportAtOffset(IOHIDDeviceRef device, uint8_t command, uint8_t index,
                               uint8_t offset, uint8_t *payload, uint16_t length, NSString **message)
{
    command |= DPReadFlag;
    if (!SendReport(device, command, index, offset, NULL, length, message)) {
        return NO;
    }

    uint8_t report[DPReportLength] = {0};
    CFIndex received = sizeof(report);
    IOReturn result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, report, &received);
    if (result != kIOReturnSuccess) {
        *message = [NSString stringWithFormat:@"Could not read command 0x%02x (0x%08x).",
                    (unsigned)command, (unsigned)result];
        return NO;
    }
    const uint8_t expected[DPReportHeaderLength] = {offset, 0, 0, 0, (uint8_t)length, (uint8_t)(length >> 8), command, index};
    if (received < DPReportHeaderLength + length || memcmp(expected, report, sizeof(expected))) {
        *message = [NSString stringWithFormat:@"Unexpected reply to command 0x%02x.",
                    (unsigned)command];
        return NO;
    }
    memcpy(payload, report + DPReportHeaderLength, length);
    return YES;
}

static BOOL ReadReport(IOHIDDeviceRef device, uint8_t command, uint8_t index,
                       uint8_t *payload, uint16_t length, NSString **message)
{
    return ReadReportAtOffset(device, command, index, 0, payload, length, message);
}

static DPKeyReportingStatus ReadKeyReporting(IOHIDDeviceRef device)
{
    NSNumber *product = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDProductIDKey));
    NSNumber *version = (__bridge NSNumber *)IOHIDDeviceGetProperty(device, CFSTR(kIOHIDVersionNumberKey));
    if (!product || !version) {
        return DPKeyReportingUnavailable;
    }
    if (product.unsignedIntValue != DPFirmwarePID || version.unsignedIntValue != DPFirmwareVersion) {
        return DPKeyReportingUnsupported;
    }

    // Command 0x82 reads the state byte used by the v45 matrix-report handler.
    uint8_t flags;
    NSString *message;
    if (!ReadReportAtOffset(device, DPDeviceStateCommand, 0, DPKeyReportingOffset, &flags, 1, &message)) {
        return DPKeyReportingUnavailable;
    }
    return (flags & DPKeyReportingMask) ? DPKeyReportingOn : DPKeyReportingOff;
}

static DPLightingValues DecodeSettings(const uint8_t settings[DPSettingsLength])
{
    return (DPLightingValues){
        .foregroundBrightness = MIN(settings[DPForegroundOffset], DPMaxBrightness),
        .backgroundBrightness = MIN(settings[DPBackgroundOffset], DPMaxBrightness),
        .speed = MIN(settings[DPOptionsOffset] & DPSpeedMask, DPMaxSpeed),
        .direction = (settings[DPOptionsOffset] & DPDirectionMask) >> DPDirectionShift,
        .red = settings[DPRedOffset],
        .green = settings[DPGreenOffset],
        .blue = settings[DPBlueOffset],
    };
}

static void PatchSettings(uint8_t settings[DPSettingsLength], DPLightingFields fields,
                          DPLightingValues values)
{
    if (fields & DPLightingForegroundBrightness) {
        settings[DPForegroundOffset] = MIN(values.foregroundBrightness, DPMaxBrightness);
    }
    if (fields & DPLightingBackgroundBrightness) {
        settings[DPBackgroundOffset] = MIN(values.backgroundBrightness, DPMaxBrightness);
    }
    if (fields & DPLightingSpeed) {
        settings[DPOptionsOffset] = (settings[DPOptionsOffset] & ~DPSpeedMask) |
            MIN(values.speed, DPMaxSpeed);
    }
    if (fields & DPLightingDirection) {
        settings[DPOptionsOffset] = (settings[DPOptionsOffset] & ~DPDirectionMask) |
            ((values.direction << DPDirectionShift) & DPDirectionMask);
    }
    if (fields & DPLightingColor) {
        settings[DPOptionsOffset] &= ~DPAutoColorFlag;
        settings[DPRedOffset] = values.red;
        settings[DPGreenOffset] = values.green;
        settings[DPBlueOffset] = values.blue;
    }
}

static BOOL UpdateSettings(IOHIDDeviceRef device, DPEffect *effect, DPLightingFields fields,
                           DPLightingValues values, DPLightingSnapshot *snapshot, NSString **message)
{
    if (!effect || !effect.fields) {
        return YES;
    }
    uint8_t settings[DPSettingsLength];
    if (!ReadReport(device, DPSettingsCommand, effect.mode, settings, sizeof(settings), message)) {
        return NO;
    }
    uint8_t updated[DPSettingsLength];
    memcpy(updated, settings, sizeof(updated));
    PatchSettings(updated, fields & effect.fields, values);

    if (memcmp(settings, updated, sizeof(settings))) {
        if (!SendReport(device, DPSettingsCommand, effect.mode, 0, updated, sizeof(updated), message) ||
            !ReadReport(device, DPSettingsCommand, effect.mode, settings, sizeof(settings), message)) {
            return NO;
        }
        if (memcmp(settings, updated, sizeof(settings))) {
            *message = @"The keyboard reported different effect settings.";
            return NO;
        }
    }
    snapshot->values = DecodeSettings(settings);
    return YES;
}

static NSArray<DPEffect *> *ReadCatalog(IOHIDDeviceRef device, NSString **message)
{
    uint8_t info[DPDeviceInfoLength];
    if (!ReadReport(device, DPDeviceInfoCommand, 0, info, sizeof(info), message)) {
        return nil;
    }
    NSUInteger count = info[DPEffectCountOffset] | ((NSUInteger)info[DPEffectCountOffset + 1] << 8);
    if (count == 0 || count > UINT8_MAX + 1u) {
        *message = @"The keyboard reported an invalid effect count.";
        return nil;
    }

    NSMutableArray<DPEffect *> *effects = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger mode = 0; mode < count; mode++) {
        uint8_t descriptor[DPEffectInfoLength];
        if (!ReadReport(device, DPEffectInfoCommand, (uint8_t)mode, descriptor, sizeof(descriptor), message)) {
            return nil;
        }
        uint16_t flags = descriptor[0] | (descriptor[1] << 8);
        const char *bytes = (const char *)&descriptor[2];
        NSUInteger length = strnlen(bytes, sizeof(descriptor) - 2);
        NSString *firmwareName = [[NSString alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
        if (!firmwareName) {
            firmwareName = [[NSString alloc] initWithBytes:bytes length:length encoding:NSWindowsCP1252StringEncoding];
        }
        if (!firmwareName.length) {
            firmwareName = [NSString stringWithFormat:@"Effect %lu", (unsigned long)mode];
        }
        [effects addObject:[[DPEffect alloc] initWithMode:(uint8_t)mode name:firmwareName flags:flags]];
    }
    return [effects copy];
}

BOOL DPSyncLighting(uint64_t keyboard, NSArray<DPEffect *> **catalog, DPLightingSnapshot *snapshot,
                    NSString **message)
{
    *snapshot = (DPLightingSnapshot){0};
    IOHIDDeviceRef device = OpenKeyboard(keyboard, message);
    if (!device) {
        return NO;
    }

    snapshot->keyReporting = ReadKeyReporting(device);
    NSArray<DPEffect *> *effects = ReadCatalog(device, message);
    BOOL success = effects && ReadReport(device, DPModeCommand, 0, &snapshot->mode, 1, message);
    if (success && snapshot->mode < effects.count) {
        success = UpdateSettings(device, effects[snapshot->mode], 0, (DPLightingValues){0}, snapshot, message);
    }
    IOHIDDeviceClose(device, kIOHIDOptionsTypeNone);
    CFRelease(device);
    if (success) {
        *catalog = effects;
    }
    return success;
}

static BOOL SelectEffect(IOHIDDeviceRef device, uint8_t mode, uint8_t active, NSString **message)
{
    if (active == mode) {
        return YES;
    }
    if (!SendReport(device, DPModeCommand, 0, 0, &mode, 1, message) ||
        !ReadReport(device, DPModeCommand, 0, &active, 1, message)) {
        return NO;
    }
    if (active != mode) {
        *message = [NSString stringWithFormat:@"The keyboard reported a different effect (0x%02x).",
                    (unsigned)active];
        return NO;
    }
    return YES;
}

BOOL DPApplyLighting(uint64_t keyboard, DPEffect *effect, DPLightingFields fields,
                     DPLightingValues values, DPLightingSnapshot *snapshot, NSString **message)
{
    IOHIDDeviceRef device = OpenKeyboard(keyboard, message);
    if (!device) {
        return NO;
    }

    *snapshot = (DPLightingSnapshot){.mode = effect.mode};
    uint8_t active;
    BOOL success = ReadReport(device, DPModeCommand, 0, &active, 1, message) &&
        UpdateSettings(device, effect, fields, values, snapshot, message) &&
        SelectEffect(device, effect.mode, active, message);
    IOHIDDeviceClose(device, kIOHIDOptionsTypeNone);
    CFRelease(device);
    if (success) {
        *message = @"Settings confirmed by the keyboard.";
    }
    return success;
}

static IOHIDDeviceRef OpenProfileKeyboard(uint64_t keyboard, uint8_t slot, NSString **message)
{
    if (slot >= DPCustomProfileSlots) {
        *message = @"Choose a profile slot from 1 to 5.";
        return NULL;
    }
    IOHIDDeviceRef device = OpenKeyboard(keyboard, message);
    if (!device) {
        return NULL;
    }
    uint8_t info[DPDeviceInfoLength];
    static const char model[] = "GK8911M-DP-PID1514-104K_";
    BOOL read = ReadReport(device, DPDeviceInfoCommand, 0, info, sizeof(info), message);
    if (read && !memcmp(info, model, sizeof(model) - 1) &&
        info[76] == 0x45 && info[77] == 0 &&
        info[82] == DPCustomProfileSlots && info[83] == 0 &&
        info[86] == DPCustomLEDCount && info[87] == 0) {
        return device;
    }
    if (read) {
        *message = @"Per-key profiles require a KD87A-US (PID 1514) running firmware v45.";
    }
    IOHIDDeviceClose(device, kIOHIDOptionsTypeNone);
    CFRelease(device);
    return NULL;
}

static NSData *ReadProfile(IOHIDDeviceRef device, uint8_t slot, NSString **message)
{
    uint8_t data[DPCustomProfileSize];
    if (!ReadReport(device, DPCustomProfileCommand, slot, data, sizeof(data), message)) {
        return nil;
    }
    return [NSData dataWithBytes:data length:sizeof(data)];
}

static BOOL ReadActiveSlot(IOHIDDeviceRef device, uint8_t *active, NSString **message)
{
    if (!ReadReport(device, DPCustomSlotCommand, 0, active, 1, message)) {
        return NO;
    }
    if (*active >= DPCustomProfileSlots) {
        *message = @"The keyboard reported an invalid active profile slot.";
        return NO;
    }
    return YES;
}

static BOOL SelectProfileSlot(IOHIDDeviceRef device, uint8_t slot, NSString **message)
{
    uint8_t confirmed;
    if (!SendReport(device, DPCustomSlotCommand, 0, 0, &slot, 1, message) ||
        !ReadActiveSlot(device, &confirmed, message)) {
        return NO;
    }
    if (confirmed != slot) {
        *message = @"The keyboard selected a different profile slot.";
        return NO;
    }
    // The slot is reported immediately. Its renderer reload is queued in firmware.
    [NSThread sleepForTimeInterval:0.035];
    return YES;
}

static BOOL RestoreProfileDisplay(IOHIDDeviceRef device, uint8_t slot, uint8_t mode, NSString **message)
{
    if (!SelectProfileSlot(device, slot, message)) {
        return NO;
    }
    if (mode == DPCustomEffect) {
        return YES;
    }
    // Slot selection starts the Custom renderer without updating the mode reported by 0x84.
    uint8_t reportedMode;
    return ReadReport(device, DPModeCommand, 0, &reportedMode, 1, message) &&
        SelectEffect(device, DPCustomEffect, reportedMode, message) &&
        SelectEffect(device, mode, DPCustomEffect, message);
}

NSData *DPReadCustomProfile(uint64_t keyboard, uint8_t slot, NSString **message)
{
    IOHIDDeviceRef device = OpenProfileKeyboard(keyboard, slot, message);
    if (!device) {
        return nil;
    }
    NSData *data = ReadProfile(device, slot, message);
    IOHIDDeviceClose(device, kIOHIDOptionsTypeNone);
    CFRelease(device);
    return data;
}

static BOOL WriteProfile(IOHIDDeviceRef device, uint8_t slot, NSData *original, NSData *edited,
                         NSString **message)
{
    NSData *current = ReadProfile(device, slot, message);
    if (!current) {
        return NO;
    }
    if ([current isEqualToData:edited]) {
        return YES;
    }
    if (![current isEqualToData:original]) {
        *message = @"This slot changed since it was read. Read the slot again before saving.";
        return NO;
    }

    uint8_t previous;
    uint8_t previousMode;
    if (!ReadActiveSlot(device, &previous, message) ||
        !ReadReport(device, DPModeCommand, 0, &previousMode, 1, message)) {
        return NO;
    }
    BOOL success = previous == slot || SelectProfileSlot(device, slot, message);
    if (success) {
        success = SendReport(device, DPCustomProfileCommand, 0, 0, edited.bytes, DPCustomProfileSize, message);
    }
    if (success) {
        NSData *confirmed = ReadProfile(device, slot, message);
        success = [confirmed isEqualToData:edited];
        if (confirmed && !success) {
            *message = @"The keyboard returned different profile data after saving. Read the slot to check its contents.";
        }
    }
    if (previous != slot || (success && previousMode == DPCustomEffect)) {
        NSString *restoreError;
        if (!RestoreProfileDisplay(device, previous, previousMode, &restoreError)) {
            NSString *result = success ? @"The profile was saved." : *message;
            *message = [NSString stringWithFormat:@"%@ The previous lighting selection could not be restored. %@",
                        result, restoreError];
            success = NO;
        }
    }
    return success;
}

BOOL DPWriteCustomProfile(uint64_t keyboard, uint8_t slot, NSData *original, NSData *edited,
                          NSString **message)
{
    if (original.length != DPCustomProfileSize || edited.length != DPCustomProfileSize) {
        *message = @"Read the profile before saving changes.";
        return NO;
    }
    IOHIDDeviceRef device = OpenProfileKeyboard(keyboard, slot, message);
    if (!device) {
        return NO;
    }
    BOOL success = WriteProfile(device, slot, original, edited, message);
    IOHIDDeviceClose(device, kIOHIDOptionsTypeNone);
    CFRelease(device);
    return success;
}

BOOL DPActivateCustomProfile(uint64_t keyboard, uint8_t slot, NSString **message)
{
    IOHIDDeviceRef device = OpenProfileKeyboard(keyboard, slot, message);
    if (!device) {
        return NO;
    }
    uint8_t activeMode;
    uint8_t activeSlot;
    BOOL success = ReadReport(device, DPModeCommand, 0, &activeMode, 1, message) &&
        ReadActiveSlot(device, &activeSlot, message);
    if (success) {
        success = SelectProfileSlot(device, slot, message) &&
            SelectEffect(device, DPCustomEffect, activeMode, message);
        if (!success) {
            NSString *restoreError;
            if (!RestoreProfileDisplay(device, activeSlot, activeMode, &restoreError)) {
                *message = [NSString stringWithFormat:@"%@ The previous lighting selection could not be restored. %@",
                            *message, restoreError];
            }
        }
    }
    IOHIDDeviceClose(device, kIOHIDOptionsTypeNone);
    CFRelease(device);
    return success;
}
