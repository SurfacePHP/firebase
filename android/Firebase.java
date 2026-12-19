package dev.surfacephp.plugins.firebase;

import android.Manifest;
import android.app.Activity;
import android.content.Context;
import android.content.pm.PackageManager;
import android.os.Build;
import com.google.firebase.messaging.FirebaseMessaging;
import dev.surfacephp.app.SurfacePlugin;
import java.util.function.Consumer;
import org.json.JSONException;
import org.json.JSONObject;

public final class Firebase implements SurfacePlugin {
    private static final int PERMISSION = 0x4F43;
    private Consumer<JSONObject> permission;
    private boolean changing;

    private static JSONObject result(Object value, String error) {
        try {
            return error == null ? new JSONObject().put("ok", true).put("value", value)
                    : new JSONObject().put("ok", false).put("error", error);
        } catch (JSONException impossible) {
            throw new AssertionError(impossible);
        }
    }

    @Override public void call(Activity host, String op, JSONObject args, Consumer<JSONObject> done) {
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
                    try {
                        host.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, PERMISSION);
                    } catch (RuntimeException error) {
                        permission = null;
                        done.accept(result(null, "permission_request_failed"));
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
        if (changing) { done.accept(result(null, "busy")); return; }
        changing = true;
        boolean register = "register".equals(op);
        if (!register) Messages.enable(context, false);
        try {
            FirebaseMessaging messaging = FirebaseMessaging.getInstance();
            if (register) {
                messaging.getToken().addOnCompleteListener(task -> {
                    changing = false;
                    if (!task.isSuccessful() || task.getResult() == null) {
                        done.accept(result(null, "registration_failed"));
                        return;
                    }
                    Messages.enable(context, true);
                    messaging.setAutoInitEnabled(true);
                    done.accept(result(task.getResult(), null));
                });
            } else {
                messaging.setAutoInitEnabled(false);
                messaging.deleteToken().addOnCompleteListener(task -> {
                    changing = false;
                    done.accept(result(true, task.isSuccessful() ? null : "unregistration_failed"));
                });
            }
        } catch (RuntimeException error) {
            changing = false;
            done.accept(result(null, "firebase_unavailable"));
        }
    }

    @Override public void onRequestPermissionsResult(int code, String[] names, int[] grants) {
        if (code != PERMISSION || permission == null) return;
        Consumer<JSONObject> done = permission;
        permission = null;
        done.accept(result(grants.length > 0 && grants[0] == PackageManager.PERMISSION_GRANTED, null));
    }
}
