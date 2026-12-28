#import <Cocoa/Cocoa.h>

@interface DPProfileEditor : NSObject
@property (nonatomic, readonly, getter=isBusy) BOOL busy;
@property (nonatomic, readonly) BOOL hasUnsavedChanges;
@property (nonatomic) BOOL available;
@property (nonatomic) uint64_t keyboard;

- (instancetype)initWithUSBQueue:(dispatch_queue_t)queue
                  activityChanged:(void (^)(BOOL refreshLighting))activityChanged;
- (void)show;
@end
