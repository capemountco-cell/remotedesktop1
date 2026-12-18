#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A virtual monitor macOS treats like a real one, so a Mac mini without a screen (or a closed MacBook)
/// still has a desktop to stream. Uses CoreGraphics' CGVirtualDisplay at runtime; returns nil if unavailable.
@interface DeskVirtualDisplay : NSObject
+ (nullable instancetype)displayWithName:(NSString *)name width:(unsigned int)width height:(unsigned int)height hiDPI:(BOOL)hiDPI NS_SWIFT_NAME(make(name:width:height:hiDPI:));
@property (nonatomic, readonly) uint32_t displayID;
@end

NS_ASSUME_NONNULL_END
