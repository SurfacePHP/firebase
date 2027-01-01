@protocol SurfaceFirebaseHandler <NSObject>
+ (void)call:(NSString *)op args:(NSDictionary *)args done:(SurfaceCompletion)done;
+ (void)event:(NSInteger)kind value:(id)value;
@optional
+ (void)stopPending;
@end

static Class<SurfaceFirebaseHandler> bridge(void) {
    NSURL *path = [NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:@"SurfaceFirebase.framework"];
    NSBundle *bundle = path ? [NSBundle bundleWithURL:path] : nil;
    Class<SurfaceFirebaseHandler> handler = [bundle load]
        ? (Class<SurfaceFirebaseHandler>)[bundle classNamed:@"SurfaceFirebaseBridge"] : Nil;
    return [handler respondsToSelector:@selector(call:args:done:)] &&
           [handler respondsToSelector:@selector(event:value:)] ? handler : Nil;
}

static void remoteEvent(NSInteger kind, id value) {
    if (kind == 1 && (![value isKindOfClass:NSData.class] || ![value length])) return;
    if (kind == 3 && (![value isKindOfClass:NSDictionary.class] ||
        ![NSUserDefaults.standardUserDefaults boolForKey:@"dev.surfacephp.fcm"])) return;
    @try { [bridge() event:kind value:value]; }
    @catch (NSException *exception) {
        // An unavailable framework must not break application delegate delivery.
    }
}

static NSString *checkResult(NSString *op, id value) {
    if ([op isEqual:@"requestPermission"]) return surfaceBoolean(value) ? nil : @"permission_request_failed";
    if ([op isEqual:@"register"]) return surfaceMatches(value, @"\\A[!-~]{1,8192}\\z") ? nil : @"registration_failed";
    if ([op isEqual:@"unregister"]) return surfaceBoolean(value) && [value boolValue] ? nil : @"unregistration_failed";
    if (value == NSNull.null) return nil;
    if (![value isKindOfClass:NSDictionary.class]) return @"invalid_event";
    if ([value[@"type"] isEqual:@"tokenChanged"]) return nil;
    if (![value[@"type"] isEqual:@"message"] || ![value[@"id"] isKindOfClass:NSString.class] ||
        ![value[@"data"] isKindOfClass:NSDictionary.class] || ![value[@"sentAt"] isKindOfClass:NSNumber.class] ||
        surfaceBoolean(value[@"sentAt"])) return @"invalid_event";
    for (id key in value[@"data"]) if (![key isKindOfClass:NSString.class] ||
        ![value[@"data"][key] isKindOfClass:NSString.class]) return @"invalid_event";
    for (NSString *field in @[@"title", @"body"])
        if (value[field] && ![value[field] isKindOfClass:NSString.class]) return @"invalid_event";
    return nil;
}

static __weak SurfaceFirebaseOperation *changing, *permission;
static void invoke(NSString *op, NSDictionary *args, SurfaceCompletion done) {
    BOOL prompt = [op isEqual:@"requestPermission"];
    BOOL registerToken = [op isEqual:@"register"];
    BOOL change = registerToken || [op isEqual:@"unregister"];
    if (!change && !prompt && ![op isEqual:@"nextEvent"]) { done(nil, @"unknown_operation"); return; }
    if ((change && changing && !changing.closed) || (prompt && permission && !permission.closed)) {
        done(nil, @"busy"); return;
    }
    NSString *timeout = prompt ? @"permission_timeout" : registerToken ? @"registration_timeout" :
                        change ? @"unregistration_timeout" : @"event_timeout";
    SurfaceFirebaseOperation *request = [SurfaceFirebaseOperation begin:^(id value, NSString *error) {
        NSString *reason = error ?: checkResult(op, value);
        done(reason ? nil : value, reason);
    } seconds:prompt ? 120 : change ? 60 : 30 timeout:timeout];
    if (change) changing = request;
    if (prompt) permission = request;
    @try {
        Class<SurfaceFirebaseHandler> handler = bridge();
        if (!handler) { [request resolve:nil error:@"missing_framework"]; return; }
#if TARGET_OS_OSX
        if (registerToken && !installCallbacks()) { [request resolve:nil error:@"delegate_unavailable"]; return; }
#endif
        if (change) request.onStop = ^{
            if ([handler respondsToSelector:@selector(stopPending)]) [handler stopPending];
        };
        [handler call:op args:args done:request.callback];
    } @catch (NSException *exception) {
        [request abort:@"firebase_unavailable"];
    }
}
