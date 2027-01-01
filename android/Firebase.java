package dev.surfacephp.plugins.firebase;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import com.google.firebase.messaging.FirebaseMessaging;
import dev.surfacephp.app.SurfacePlugin;
import java.util.function.Consumer;
import org.json.JSONException;
import org.json.JSONObject;

public final class Firebase implements SurfacePlugin {
    private static int serial;
    private int permissionCode;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Runnable permissionTimeout = () -> permissionResult(null, "permission_timeout");
    private Consumer<JSONObject> permission;
    private Change changing;
    private boolean destroyed;

    private static JSONObject result(Object value, String error) {
        try {
            return error == null ? new JSONObject().put("ok", true).put("value", value)
                    : new JSONObject().put("ok", false).put("error", error);
        } catch (JSONException impossible) {
            throw new AssertionError(impossible);
        }
    }

    private final class Change {
        Consumer<JSONObject> callback;
        final Runnable timeout;

        Change(boolean register, Consumer<JSONObject> callback) {
            this.callback = callback;
            timeout = () -> finish(null, register ? "registration_timeout" : "unregistration_timeout");
            main.postDelayed(timeout, 60000);
        }

        void finish(Object value, String error) {
            if (changing != this) return;
            main.removeCallbacks(timeout);
            changing = null;
            Consumer<JSONObject> done = callback;
            callback = null;
            done.accept(result(value, error));
        }
    }

    private void permissionResult(Boolean granted, String error) {
        if (permission == null) return;
        main.removeCallbacks(permissionTimeout);
        Consumer<JSONObject> done = permission;
        permission = null;
        done.accept(result(granted, error));
    }

    @Override public void onHostDestroyed() {
        destroyed = true;
        permissionResult(null, "cancelled");
        if (changing != null) changing.finish(null, "cancelled");
    }

    @Override public void call(Activity host, String op, JSONObject args, Consumer<JSONObject> done) {
        if (destroyed) { done.accept(result(null, "cancelled")); return; }
        Context context = host.getApplicationContext();
        switch (op) {
            case "requestPermission":
                if (permission != null) {
                    done.accept(result(null, "busy"));
                } else if (Build.VERSION.SDK_INT < 33 ||
                        host.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                    done.accept(result(true, null));
                } else {
                    permission = done;
                    permissionCode = 0x4f00 | (++serial & 0xff);
                    main.postDelayed(permissionTimeout, 120000);
                    try {
                        host.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, permissionCode);
                    } catch (RuntimeException error) {
                        permissionResult(null, "permission_request_failed");
                    }
                }
                return;
            case "nextEvent":
                done.accept(result(Messages.next(context), null));
                return;
            case "register":
            case "unregister":
                break;
            default:
                done.accept(result(null, "unknown_operation"));
                return;
        }
        if (changing != null) { done.accept(result(null, "busy")); return; }
        boolean register = "register".equals(op);
        Change request = new Change(register, done);
        changing = request;
        try {
            // Stop local delivery on logout even if the service is unreachable.
            if (!register) Messages.enable(context, false);
            FirebaseMessaging messaging = FirebaseMessaging.getInstance();
            if (register) {
                messaging.getToken().addOnCompleteListener(task -> {
                    // A timed-out result must never re-enable delivery after logout.
                    if (changing != request) return;
                    String token = task.isSuccessful() ? task.getResult() : null;
                    if (token == null || !token.matches("[!-~]{1,8192}")) {
                        request.finish(null, "registration_failed"); return;
                    }
                    try {
                        messaging.setAutoInitEnabled(true);
                        Messages.enable(context, true);
                    } catch (RuntimeException | LinkageError failure) {
                        try { messaging.setAutoInitEnabled(false); } catch (RuntimeException | LinkageError ignored) {}
                        request.finish(null, "registration_failed"); return;
                    }
                    request.finish(token, null);
                });
            } else {
                messaging.setAutoInitEnabled(false);
                messaging.deleteToken().addOnCompleteListener(task ->
                        request.finish(true, task.isSuccessful() ? null : "unregistration_failed"));
            }
        } catch (RuntimeException | LinkageError error) {
            request.finish(null, "firebase_unavailable");
        }
    }

    @Override public void onRequestPermissionsResult(int code, String[] names, int[] grants) {
        if (code != permissionCode || permission == null) return;
        permissionResult(names.length == 1 && Manifest.permission.POST_NOTIFICATIONS.equals(names[0])
                && grants.length == 1 && grants[0] == PackageManager.PERMISSION_GRANTED, null);
    }
}
