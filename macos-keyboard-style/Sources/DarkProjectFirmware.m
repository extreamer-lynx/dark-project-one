#import "DarkProjectFirmware.h"
#import "DarkProjectUSB.h"
#import <CommonCrypto/CommonDigest.h>
#import <IOKit/hid/IOHIDLib.h>

enum {
    DPBootPID = 0x1011,
    DPUpgraderSize = 3352952,
    DPImageOffset = 0x1c7340,
    DPImageSize = 0x7f56,
    DPBootReportSize = 64,
    DPCommandOffset = 0,
    DPSequenceOffset = 4,
    DPBodyOffset = 8,
    DPImageSizeOffset = 12,
    DPFirstImageOffset = 16,
};

static const NSTimeInterval DPBootTimeout = 60;
static const NSTimeInterval DPReportTimeout = 3;
static const CFStringRef DPFirmwareRunLoopMode = CFSTR("DarkProjectFirmwareTransfer");
static NSString * const DPImageSHA256 =
    @"b038c741462f737e9e12ea5c65e1b324d855b93c776c88f7206403582cb09252";

static BOOL IsStockImage(NSData *image)
{
    if (image.length != DPImageSize) {
        return NO;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(image.bytes, (CC_LONG)image.length, digest);
    char hex[CC_SHA256_DIGEST_LENGTH * 2 + 1];
    for (NSUInteger i = 0; i < sizeof(digest); i++) {
        snprintf(hex + i * 2, 3, "%02x", (unsigned)digest[i]);
    }
    return strcmp(hex, DPImageSHA256.UTF8String) == 0;
}

NSData *DPLoadFirmwareImage(NSURL *updater, NSString **message)
{
    NSNumber *size = nil;
    NSError *error = nil;
    if (![updater getResourceValue:&size forKey:NSURLFileSizeKey error:&error]) {
        *message = [NSString stringWithFormat:@"Could not open the updater: %@", error.localizedDescription];
        return nil;
    }
    if (size.unsignedLongLongValue != DPUpgraderSize) {
        *message = @"Choose the original KD87A Windows update.exe containing firmware v45.";
        return nil;
    }
    NSData *executable = [NSData dataWithContentsOfURL:updater options:0 error:&error];
    if (!executable) {
        *message = [NSString stringWithFormat:@"Could not read the updater: %@", error.localizedDescription];
        return nil;
    }
    if (executable.length != DPUpgraderSize) {
        *message = @"The updater file size changed while reading it.";
        return nil;
    }

    NSData *image = [executable subdataWithRange:NSMakeRange(DPImageOffset, DPImageSize)];
    if (!IsStockImage(image)) {
        *message = @"The embedded image does not match the known KD87A v45 firmware.";
        return nil;
    }
    return image;
}

static NSNumber *HIDNumber(IOHIDDeviceRef device, CFStringRef key)
{
    CFTypeRef value = IOHIDDeviceGetProperty(device, key);
    if (!value || CFGetTypeID(value) != CFNumberGetTypeID()) {
        return nil;
    }
    return (__bridge NSNumber *)value;
}

static BOOL IsFirmwareInterface(IOHIDDeviceRef device, uint16_t pid)
{
    CFTypeRef transport = IOHIDDeviceGetProperty(device, CFSTR(kIOHIDTransportKey));
    return transport && CFEqual(transport, CFSTR("USB")) &&
        HIDNumber(device, CFSTR(kIOHIDVendorIDKey)).unsignedIntValue == DPFirmwareVID &&
        HIDNumber(device, CFSTR(kIOHIDProductIDKey)).unsignedIntValue == pid &&
        HIDNumber(device, CFSTR(kIOHIDMaxInputReportSizeKey)).unsignedIntValue == DPBootReportSize &&
        HIDNumber(device, CFSTR(kIOHIDMaxOutputReportSizeKey)).unsignedIntValue == DPBootReportSize;
}

static BOOL ReadTarget(io_service_t service, IOHIDDeviceRef device, uint64_t identity,
                       DPFirmwareTarget *target, NSString **message)
{
    NSNumber *product = HIDNumber(device, CFSTR(kIOHIDProductIDKey));
    if (product.unsignedIntValue != DPFirmwarePID) {
        *message = product ?
            [NSString stringWithFormat:@"Firmware v45 requires PID %04x. Connected PID is %04x.",
                DPFirmwarePID, product.unsignedIntValue] : @"Could not read the keyboard’s product ID.";
        return NO;
    }
    id interface = CFBridgingRelease(IORegistryEntrySearchCFProperty(service, kIOServicePlane,
        CFSTR("bInterfaceNumber"), kCFAllocatorDefault, kIORegistryIterateRecursively | kIORegistryIterateParents));
    if (!IsFirmwareInterface(device, DPFirmwarePID) ||
        ![interface isKindOfClass:NSNumber.class] || [interface intValue] != 3) {
        *message = @"Could not verify the KD87A’s 64-byte USB HID interface 3.";
        return NO;
    }
    unsigned long long location = HIDNumber(device, CFSTR(kIOHIDLocationIDKey)).unsignedLongLongValue;
    unsigned long long version = HIDNumber(device, CFSTR(kIOHIDVersionNumberKey)).unsignedLongLongValue;
    if (!location || location > UINT32_MAX || !version || version > UINT16_MAX) {
        *message = @"Could not verify the keyboard’s USB location and firmware version.";
        return NO;
    }
    if (version >= DPFirmwareVersion) {
        *message = [NSString stringWithFormat:
            version == DPFirmwareVersion ? @"This keyboard already has firmware v%02x." :
                @"This keyboard has firmware v%02x. Downgrades are disabled.", (unsigned)version];
        return NO;
    }

    *target = (DPFirmwareTarget){.identity = identity, .location = (uint32_t)location, .version = (uint16_t)version};
    return YES;
}

// The caller owns the returned HID device. No connection is opened here.
static IOHIDDeviceRef CopyTarget(uint64_t identity, DPFirmwareTarget *target, NSString **message)
{
    if (!identity) {
        *message = @"Connect one KD87A keyboard over USB.";
        return NULL;
    }
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(identity));
    if (!service) {
        *message = @"The keyboard connection changed.";
        return NULL;
    }
    IOHIDDeviceRef device = IOHIDDeviceCreate(kCFAllocatorDefault, service);
    if (!device) {
        *message = @"Could not inspect the keyboard’s HID interface.";
    }
    BOOL valid = device && ReadTarget(service, device, identity, target, message);
    IOObjectRelease(service);
    if (!valid && device) {
        CFRelease(device);
    }
    return valid ? device : NULL;
}

BOOL DPCheckFirmwareTarget(uint64_t keyboard, DPFirmwareTarget *target, NSString **message)
{
    IOHIDDeviceRef device = CopyTarget(keyboard, target, message);
    if (device) {
        CFRelease(device);
    }
    return device != NULL;
}

static IOHIDDeviceRef CopyDeviceAtPort(uint16_t pid, uint32_t location, uint64_t excludedIdentity,
                                       BOOL *ambiguous)
{
    NSMutableDictionary *matching = CFBridgingRelease(IOServiceMatching("IOHIDDevice"));
    if (!matching) {
        return NULL;
    }
    matching[@"IOPropertyMatch"] = @{
        @kIOHIDVendorIDKey: @(DPFirmwareVID),
        @kIOHIDProductIDKey: @(pid),
        @kIOHIDLocationIDKey: @(location),
        @kIOHIDTransportKey: @"USB",
        @kIOHIDMaxInputReportSizeKey: @(DPBootReportSize),
        @kIOHIDMaxOutputReportSizeKey: @(DPBootReportSize),
    };
    if (pid == DPFirmwarePID) {
        NSMutableDictionary *properties = [matching[@"IOPropertyMatch"] mutableCopy];
        properties[@kIOHIDPrimaryUsagePageKey] = @0xff00;
        properties[@kIOHIDMaxFeatureReportSizeKey] = @520;
        matching[@"IOPropertyMatch"] = properties;
    }
    io_iterator_t iterator = IO_OBJECT_NULL;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, CFBridgingRetain(matching), &iterator) != KERN_SUCCESS) {
        return NULL;
    }

    IOHIDDeviceRef found = NULL;
    io_service_t service;
    while ((service = IOIteratorNext(iterator))) {
        uint64_t identity = 0;
        if (IORegistryEntryGetRegistryEntryID(service, &identity) != KERN_SUCCESS || identity == excludedIdentity) {
            IOObjectRelease(service);
            continue;
        }
        IOHIDDeviceRef device = IOHIDDeviceCreate(kCFAllocatorDefault, service);
        IOObjectRelease(service);
        if (!device) {
            continue;
        }
        if (!IsFirmwareInterface(device, pid) ||
            HIDNumber(device, CFSTR(kIOHIDLocationIDKey)).unsignedIntValue != location) {
            CFRelease(device);
            continue;
        }
        if (found) {
            CFRelease(device);
            CFRelease(found);
            found = NULL;
            *ambiguous = YES;
            break;
        }
        found = device;
    }
    IOObjectRelease(iterator);
    return found;
}

static IOHIDDeviceRef WaitForDevice(uint16_t pid, DPFirmwareTarget target, NSString **message)
{
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + DPBootTimeout;
    while (NSProcessInfo.processInfo.systemUptime < deadline) {
        BOOL ambiguous = NO;
        IOHIDDeviceRef device = CopyDeviceAtPort(pid, target.location, target.identity, &ambiguous);
        if (device) {
            return device;
        }
        if (ambiguous) {
            *message = [NSString stringWithFormat:@"More than one matching HID interface for PID %04x.", pid];
            return NULL;
        }
        [NSThread sleepForTimeInterval:0.1];
    }
    *message = [NSString stringWithFormat:@"Timed out waiting for PID %04x on the original USB port.", pid];
    return NULL;
}

static void PutUInt32(uint8_t *dst, uint32_t value)
{
    for (unsigned i = 0; i < 4; i++) {
        dst[i] = (uint8_t)(value >> (i * 8));
    }
}

static uint32_t GetUInt32(const uint8_t *src)
{
    return (uint32_t)src[0] | ((uint32_t)src[1] << 8) | ((uint32_t)src[2] << 16) | ((uint32_t)src[3] << 24);
}

// The reply's sequence field is part of the original updater's pacing contract.
typedef BOOL (^DPBootExchange)(const uint8_t *request, uint32_t *replySequence, NSString **message);

static BOOL TransferImage(NSData *image, DPBootExchange exchange, DPFirmwareProgress progress,
                          NSString **message)
{
    uint8_t report[DPBootReportSize] = {0};
    uint32_t reply = 0;
    PutUInt32(report + DPCommandOffset, 0xae);
    if (!exchange(report, &reply, message)) {
        return NO;
    }
    PutUInt32(report + DPCommandOffset, 0xa4);
    PutUInt32(report + DPSequenceOffset, 1);
    if (!exchange(report, &reply, message)) {
        return NO;
    }
    progress(@"Erasing application flash…", 0);
    PutUInt32(report + DPCommandOffset, 0xa3);
    if (!exchange(report, &reply, message)) {
        return NO;
    }

    uint32_t sequence = reply + 1;
    const uint8_t *bytes = image.bytes;
    for (NSUInteger offset = 0; offset < image.length;) {
        BOOL first = offset == 0;
        NSUInteger start = first ? DPFirstImageOffset : DPBodyOffset;
        NSUInteger length = MIN(image.length - offset, sizeof(report) - start);
        memset(report, 0, sizeof(report));
        PutUInt32(report + DPSequenceOffset, sequence);
        if (first) {
            PutUInt32(report + DPCommandOffset, 0xa0);
            PutUInt32(report + DPImageSizeOffset, (uint32_t)image.length);
        }
        memcpy(report + start, bytes + offset, length);
        if (!exchange(report, &reply, message)) {
            return NO;
        }
        sequence = reply + 2;
        offset += length;
        progress(@"Writing firmware…", (double)offset / image.length);
    }

    progress(@"Finishing the update…", 1);
    memset(report, 0, sizeof(report));
    PutUInt32(report + DPCommandOffset, 0xab);
    PutUInt32(report + DPSequenceOffset, sequence);
    return exchange(report, NULL, message);
}

typedef struct {
    BOOL waiting;
    IOReturn result;
    uint32_t sequence;
} DPBootInput;

static void ReceiveBootReport(void *context, IOReturn result, void *sender, IOHIDReportType type,
                              uint32_t reportID, uint8_t *report, CFIndex length)
{
    DPBootInput *input = context;
    if (!input->waiting) {
        return;
    }
    input->waiting = NO;
    input->result = result;
    if (result == kIOReturnSuccess) {
        if (type != kIOHIDReportTypeInput || reportID != 0 || length != DPBootReportSize) {
            input->result = kIOReturnBadArgument;
        } else {
            input->sequence = GetUInt32(report + DPSequenceOffset);
        }
    }
}

static IOReturn SendOutput(IOHIDDeviceRef device, const uint8_t *report)
{
    return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, report, DPBootReportSize);
}

static BOOL MayHaveReenumerated(IOReturn status)
{
    return status == kIOReturnNoDevice || status == kIOReturnNotAttached ||
        status == kIOReturnAborted || status == kIOReturnTimeout;
}

static BOOL RunBootTransfer(IOHIDDeviceRef device, NSData *image, DPFirmwareProgress progress,
                            NSString **message)
{
    IOReturn result = IOHIDDeviceOpen(device, kIOHIDOptionsTypeSeizeDevice);
    if (result != kIOReturnSuccess) {
        *message = [NSString stringWithFormat:@"Could not open the bootloader (0x%08x).", (unsigned)result];
        return NO;
    }
    CFRunLoopRef runLoop = CFRunLoopGetCurrent();
    uint8_t receiveBuffer[DPBootReportSize];
    DPBootInput storage = {0};
    DPBootInput *input = &storage;
    IOHIDDeviceScheduleWithRunLoop(device, runLoop, DPFirmwareRunLoopMode);
    IOHIDDeviceRegisterInputReportCallback(device, receiveBuffer, sizeof(receiveBuffer),
                                          ReceiveBootReport, input);
    BOOL success = TransferImage(image, ^BOOL(const uint8_t *report, uint32_t *reply, NSString **error) {
        input->waiting = reply != NULL;
        input->result = kIOReturnTimeout;
        IOReturn status = SendOutput(device, report);
        if (status != kIOReturnSuccess && (reply || !MayHaveReenumerated(status))) {
            *error = [NSString stringWithFormat:@"Bootloader write failed (0x%08x).", (unsigned)status];
            return NO;
        }
        if (!reply) {
            return YES;
        }
        NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + DPReportTimeout;
        while (input->waiting) {
            NSTimeInterval remaining = deadline - NSProcessInfo.processInfo.systemUptime;
            if (remaining <= 0) {
                break;
            }
            if (CFRunLoopRunInMode(DPFirmwareRunLoopMode, remaining, true) == kCFRunLoopRunFinished) {
                break;
            }
        }
        if (input->result != kIOReturnSuccess) {
            *error = [NSString stringWithFormat:@"Missing or invalid bootloader reply (0x%08x).",
                      (unsigned)input->result];
            return NO;
        }
        *reply = input->sequence;
        return YES;
    }, progress, message);
    IOHIDDeviceUnscheduleFromRunLoop(device, runLoop, DPFirmwareRunLoopMode);
    IOHIDDeviceClose(device, kIOHIDOptionsTypeSeizeDevice);
    return success;
}

BOOL DPInstallFirmware(DPFirmwareTarget target, NSData *image, DPFirmwareProgress progress,
                       NSString **message)
{
    if (!IsStockImage(image)) {
        *message = @"The firmware image failed verification.";
        return NO;
    }
    if (DPKeyboardIdentity(message) != target.identity) {
        *message = @"Connect only the keyboard you selected for the update.";
        return NO;
    }
    DPFirmwareTarget current;
    IOHIDDeviceRef normal = CopyTarget(target.identity, &current, message);
    if (!normal) {
        return NO;
    }
    if (current.version != target.version || current.location != target.location) {
        CFRelease(normal);
        *message = @"The keyboard’s USB location or firmware version changed. Start the check again.";
        return NO;
    }

    BOOL ambiguous = NO;
    IOHIDDeviceRef existingBoot = CopyDeviceAtPort(DPBootPID, target.location, 0, &ambiguous);
    if (existingBoot || ambiguous) {
        if (existingBoot) {
            CFRelease(existingBoot);
        }
        CFRelease(normal);
        *message = @"A bootloader is already present on the selected USB port.";
        return NO;
    }

    IOReturn status = IOHIDDeviceOpen(normal, kIOHIDOptionsTypeSeizeDevice);
    if (status != kIOReturnSuccess) {
        CFRelease(normal);
        *message = [NSString stringWithFormat:@"Could not open the keyboard (0x%08x).", (unsigned)status];
        return NO;
    }
    progress(@"Waiting for the keyboard’s bootloader…", 0);
    const uint8_t enterBootloader[DPBootReportSize] = {0xff, 0xff, 0x00};
    status = SendOutput(normal, enterBootloader);
    IOHIDDeviceClose(normal, kIOHIDOptionsTypeSeizeDevice);
    CFRelease(normal);
    if (status != kIOReturnSuccess && !MayHaveReenumerated(status)) {
        *message = [NSString stringWithFormat:@"Could not request bootloader mode (0x%08x).", (unsigned)status];
        return NO;
    }

    IOHIDDeviceRef bootloader = WaitForDevice(DPBootPID, target, message);
    if (!bootloader) {
        return NO;
    }
    BOOL sent = RunBootTransfer(bootloader, image, progress, message);
    CFRelease(bootloader);
    if (!sent) {
        return NO;
    }

    progress(@"Waiting for the keyboard and checking its firmware version…", 1);
    IOHIDDeviceRef updated = WaitForDevice(DPFirmwarePID, target, message);
    if (!updated) {
        return NO;
    }
    NSNumber *version = HIDNumber(updated, CFSTR(kIOHIDVersionNumberKey));
    CFRelease(updated);
    if (version.unsignedIntValue != DPFirmwareVersion) {
        *message = version ? [NSString stringWithFormat:@"The keyboard returned with firmware v%02x.",
                   version.unsignedIntValue] : @"The keyboard returned, but its firmware version is unavailable.";
        return NO;
    }
    *message = @"The keyboard is running firmware v45.";
    return YES;
}
