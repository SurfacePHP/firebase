#import "SurfaceApplePlugin.h"
@protocol Bridge <NSObject>
+ (void)call:(NSString *)op args:(NSDictionary *)args done:(SurfaceCompletion)done;
+ (void)event:(NSInteger)kind value:(id)value;
@end
static Class<Bridge> bridge(void) {
    NSURL *path = [NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:@"SurfaceFirebase.framework"];
    NSBundle *bundle = [NSBundle bundleWithURL:path];
    return [bundle load] ? (Class<Bridge>)[bundle classNamed:@"SurfaceFirebaseBridge"] : Nil;
}

void surface_firebase_event(int kind, const void *data, size_t length) {
    if (![NSUserDefaults.standardUserDefaults boolForKey:@"dev.surfacephp.fcm"] && kind == 3) return;
    id value = kind == 1 ? [NSData dataWithBytes:data length:length] : (__bridge id)data;
    Class<Bridge> handler = bridge();
    if ([handler respondsToSelector:@selector(event:value:)]) [handler event:kind value:value];
}

SURFACE_APPLE_PLUGIN(firebase, ^(NSString *op, NSDictionary *args, SurfaceCompletion done) {
    Class<Bridge> handler = bridge();
    if (![handler respondsToSelector:@selector(call:args:done:)]) { done(nil, @"missing_framework"); return; }
    [handler call:op args:args done:done];
})
