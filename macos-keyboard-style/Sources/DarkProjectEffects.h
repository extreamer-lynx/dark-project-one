#import "DarkProjectUSB.h"

typedef NS_OPTIONS(uint8_t, DPCardinalDirections) {
    DPDirectionRight = 1 << 0,
    DPDirectionLeft = 1 << 1,
    DPDirectionUp = 1 << 2,
    DPDirectionDown = 1 << 3,
};

@interface DPEffect : NSObject
@property (nonatomic, readonly) uint8_t mode;
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSString *firmwareName;
@property (nonatomic, readonly) DPLightingFields fields;
@property (nonatomic, readonly) DPCardinalDirections directions;
- (instancetype)initWithMode:(uint8_t)mode name:(NSString *)firmwareName flags:(uint16_t)flags;
@end
