#import "SurfaceApplePlugin.h"
#define SurfacePendingOperation SurfaceFirebaseOperation
#include "../apple-operation.h"
#include "../apple-firebase.h"

void surface_firebase_event(int kind, const void *data, size_t length) {
    if (kind == 1 && data && length) remoteEvent(1, [NSData dataWithBytes:data length:length]);
    else if (kind == 2) remoteEvent(2, nil);
    else if (kind == 3 && data) remoteEvent(3, (__bridge id)data);
}

SURFACE_APPLE_PLUGIN(firebase, ^(NSString *op, NSDictionary *args, SurfaceCompletion done) {
    invoke(op, args, done);
})
