#import <AppKit/AppKit.h>
#define PLUGIN_ID "firebase"
#include "abi.h"
#include "requests.h"
typedef void (^SurfaceCompletion)(id,NSString *);
static BOOL installCallbacks(void);
#define SurfacePendingOperation SurfaceFirebaseOperation
#include "../apple-operation.h"
#include "../apple-firebase.h"
__attribute__((visibility("default"))) void surface_plugin_shutdown(void) {
    if (NSThread.isMainThread) [SurfaceFirebaseOperation stopAll:nil];
    else dispatch_async(dispatch_get_main_queue(), ^{ [SurfaceFirebaseOperation stopAll:nil]; });
}
static NSDictionary *dispatch(NSString *op, NSDictionary *args) {
    return submit(op, args, ^(NSString *token) {
        invoke(op,args,^(id value,NSString *reason) {
            finish_request(token, reason ? failure(reason) : success(value));
        });
    });
}
#import <objc/runtime.h>
static void registered(id receiver, SEL sel, NSApplication *app, NSData *token) {
    remoteEvent(1, token);
}
static void failed(id receiver, SEL sel, NSApplication *app, NSError *error) {
    remoteEvent(2, nil);
}
static void received(id receiver, SEL sel, NSApplication *app, NSDictionary *payload) {
    remoteEvent(3, payload);
}

// Only supply optional selectors that the NSH host does not implement.
static BOOL installCallbacks(void) {
    Class cls = [NSApp.delegate class];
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
