#import <Foundation/Foundation.h>

enum { DPFirmwareVID = 0x1a2c, DPFirmwarePID = 0x1514, DPFirmwareVersion = 0x0045 };

typedef struct {
    uint64_t identity;
    uint32_t location;
    uint16_t version;
} DPFirmwareTarget;

typedef void (^DPFirmwareProgress)(NSString *stage, double fraction);

BOOL DPCheckFirmwareTarget(uint64_t keyboard, DPFirmwareTarget *target, NSString **message);
NSData *DPLoadFirmwareImage(NSURL *updater, NSString **message);
BOOL DPInstallFirmware(DPFirmwareTarget target, NSData *image, DPFirmwareProgress progress,
                       NSString **message);
