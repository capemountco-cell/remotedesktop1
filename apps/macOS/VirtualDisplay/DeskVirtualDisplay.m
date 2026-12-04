#import "DeskVirtualDisplay.h"
#import <CoreGraphics/CoreGraphics.h>

// Selectors of CoreGraphics' CGVirtualDisplay classes. Classes are looked up at runtime with NSClassFromString,
// so nothing links against private symbols and the app still runs if they ever go away.
@protocol DeskCGVirtualDisplayMode <NSObject>
- (instancetype)initWithWidth:(unsigned int)width height:(unsigned int)height refreshRate:(double)refreshRate;
@end
@protocol DeskCGVirtualDisplay <NSObject>
- (instancetype)initWithDescriptor:(id)descriptor;
- (BOOL)applySettings:(id)settings;
- (unsigned int)displayID;
@end

@interface DeskVirtualDisplay ()
@property (nonatomic, strong) id display;
@property (nonatomic, readwrite) uint32_t displayID;
@end

@implementation DeskVirtualDisplay

+ (instancetype)displayWithName:(NSString *)name width:(unsigned int)width height:(unsigned int)height hiDPI:(BOOL)hiDPI {
    Class descriptorClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class settingsClass = NSClassFromString(@"CGVirtualDisplaySettings");
    Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
    Class displayClass = NSClassFromString(@"CGVirtualDisplay");
    if (!descriptorClass || !settingsClass || !modeClass || !displayClass) { return nil; }

    @try {
        id descriptor = [[descriptorClass alloc] init];
        [descriptor setValue:dispatch_get_main_queue() forKey:@"queue"];
        [descriptor setValue:name forKey:@"name"];
        [descriptor setValue:@(width) forKey:@"maxPixelsWide"];
        [descriptor setValue:@(height) forKey:@"maxPixelsHigh"];
        // ~110 ppi physical size so macOS picks sensible scaling.
        CGSize mm = CGSizeMake(width / 4.33, height / 4.33);
        [descriptor setValue:[NSValue valueWithBytes:&mm objCType:@encode(CGSize)] forKey:@"sizeInMillimeters"];
        [descriptor setValue:@(0xDE5C) forKey:@"vendorID"];
        [descriptor setValue:@(0x0001) forKey:@"productID"];
        [descriptor setValue:@(arc4random_uniform(100000)) forKey:@"serialNum"];

        id<DeskCGVirtualDisplay> display = [(id<DeskCGVirtualDisplay>)[displayClass alloc] initWithDescriptor:descriptor];
        if (!display) { return nil; }

        id settings = [[settingsClass alloc] init];
        [settings setValue:@(hiDPI ? 1 : 0) forKey:@"hiDPI"];
        unsigned int modeW = hiDPI ? width / 2 : width;
        unsigned int modeH = hiDPI ? height / 2 : height;
        id mode = [(id<DeskCGVirtualDisplayMode>)[modeClass alloc] initWithWidth:modeW height:modeH refreshRate:60];
        [settings setValue:@[mode] forKey:@"modes"];
        if (![display applySettings:settings]) { return nil; }

        DeskVirtualDisplay *result = [[DeskVirtualDisplay alloc] init];
        result.display = display;
        result.displayID = [display displayID];
        return result.displayID != 0 ? result : nil;
    } @catch (NSException *e) {
        NSLog(@"Desk: virtual display unavailable: %@", e);
        return nil;
    }
}

@end
