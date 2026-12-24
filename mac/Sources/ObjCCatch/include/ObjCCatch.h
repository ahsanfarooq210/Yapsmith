#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Runs `block` and returns the Objective-C exception it raised, if any, as an NSError. Swift can't catch these: one
/// from AVAudioEngine unwound through Swift, AppKit swallowed it, and Swift's executor state was left broken (a crash
/// seconds later in an unrelated timer).
NSError * _Nullable YapsmithCatch(NS_NOESCAPE void (^block)(void));

NS_ASSUME_NONNULL_END
