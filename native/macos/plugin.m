#import <AppKit/AppKit.h>
#define PLUGIN_ID "firebase"
#include "abi.h"
#include "requests.h"
typedef void (^SurfaceCompletion)(id,NSString *);
static void invoke(NSString *,NSDictionary *,SurfaceCompletion);
static NSDictionary *dispatch(NSString *op, NSDictionary *args) {
    return submit(op, args, ^(NSString *token) {
        invoke(op,args,^(id value,NSString *reason) {
            finish_request(token, reason ? failure(reason) : success(value));
        });
    });
}
#import <objc/runtime.h>
@protocol Bridge <NSObject>
+ (void)call:(NSString *)op args:(NSDictionary *)args done:(SurfaceCompletion)done;
+ (void)event:(NSInteger)kind value:(id)value;
@end
static Class<Bridge> bridge(void) {
    NSURL *path = [NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:@"SurfaceFirebase.framework"];
    NSBundle *bundle = [NSBundle bundleWithURL:path];
    return [bundle load] ? (Class<Bridge>)[bundle classNamed:@"SurfaceFirebaseBridge"] : Nil;
}


static void registered(id receiver, SEL sel, NSApplication *app, NSData *token) {
    [bridge() event:1 value:token];
}
static void failed(id receiver, SEL sel, NSApplication *app, NSError *error) {
    [bridge() event:2 value:nil];
}
static void received(id receiver, SEL sel, NSApplication *app, NSDictionary *payload) {
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"dev.surfacephp.fcm"])
        [bridge() event:3 value:payload];
}

// Only supply optional selectors that the NSH host does not implement.
static BOOL installCallbacks(void) {
    Class cls = NSApp.delegate.class;
    if (!cls || cls != NSClassFromString(@"NshAppDelegate")) return NO;
    SEL selectors[] = {@selector(application:didRegisterForRemoteNotificationsWithDeviceToken:),
        @selector(application:didFailToRegisterForRemoteNotificationsWithError:),
        @selector(application:didReceiveRemoteNotification:)};
    IMP callbacks[] = {(IMP)registered,(IMP)failed,(IMP)received};
    for (int i=0; i<3; ++i) {
        Method old = class_getInstanceMethod(cls,selectors[i]);
        if (old && method_getImplementation(old) != callbacks[i]) return NO;
    }
    for (int i=0; i<3; ++i) {
        if (!class_getInstanceMethod(cls,selectors[i]) &&
            !class_addMethod(cls,selectors[i],callbacks[i],"v@:@@")) return NO;
    }
    return YES;
}
static void invoke(NSString *op, NSDictionary *args, SurfaceCompletion done) {
    Class<Bridge> handler = bridge();
    if (![handler respondsToSelector:@selector(call:args:done:)] ||
        ![handler respondsToSelector:@selector(event:value:)]) { done(nil, @"missing_framework"); return; }
    if ([op isEqual:@"register"] && !installCallbacks()) { done(nil, @"delegate_unavailable"); return; }
    [handler call:op args:args done:done];
}
