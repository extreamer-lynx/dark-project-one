#import <Foundation/Foundation.h>

@class DPEffect;

typedef NS_OPTIONS(uint8_t, DPLightingFields) {
    DPLightingForegroundBrightness = 1 << 0,
    DPLightingBackgroundBrightness = 1 << 1,
    DPLightingSpeed = 1 << 2,
    DPLightingDirection = 1 << 3,
    DPLightingColor = 1 << 4,
};

enum { DPMaxBrightness = 0x7f, DPMaxSpeed = 4 };

typedef struct {
    uint8_t foregroundBrightness;
    uint8_t backgroundBrightness;
    uint8_t speed;
    uint8_t direction;
    uint8_t red;
    uint8_t green;
    uint8_t blue;
} DPLightingValues;

typedef NS_ENUM(uint8_t, DPKeyReportingStatus) {
    DPKeyReportingUnavailable,
    DPKeyReportingUnsupported,
    DPKeyReportingOff,
    DPKeyReportingOn,
};

typedef struct {
    uint8_t mode;
    DPLightingValues values;
    DPKeyReportingStatus keyReporting;
} DPLightingSnapshot;

// A registry ID identifies one USB connection. Zero means no unique keyboard was found.
uint64_t DPKeyboardIdentity(NSString **message);
BOOL DPSyncLighting(uint64_t keyboard, NSArray<DPEffect *> **catalog, DPLightingSnapshot *snapshot,
                    NSString **message);
BOOL DPApplyLighting(uint64_t keyboard, DPEffect *effect, DPLightingFields fields,
                     DPLightingValues values, DPLightingSnapshot *snapshot, NSString **message);

enum { DPCustomProfileSlots = 5, DPCustomLEDCount = 110, DPCustomLEDSize = 4,
       DPCustomProfileSize = DPCustomLEDCount * DPCustomLEDSize };

NSData *DPReadCustomProfile(uint64_t keyboard, uint8_t slot, NSString **message);
BOOL DPWriteCustomProfile(uint64_t keyboard, uint8_t slot, NSData *original, NSData *edited,
                          NSString **message);
BOOL DPActivateCustomProfile(uint64_t keyboard, uint8_t slot, NSString **message);
