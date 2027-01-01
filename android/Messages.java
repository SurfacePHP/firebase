package dev.surfacephp.plugins.firebase;

import android.content.Context;
import android.content.SharedPreferences;
import com.google.firebase.messaging.FirebaseMessagingService;
import com.google.firebase.messaging.RemoteMessage;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

public final class Messages extends FirebaseMessagingService {
    private static final int LIMIT = 32;

    private static SharedPreferences store(Context context) {
        return context.getSharedPreferences("surface_fcm", Context.MODE_PRIVATE);
    }

    private static JSONArray read(Context context) {
        try {
            return new JSONArray(store(context).getString("events", "[]"));
        } catch (JSONException invalid) {
            return new JSONArray();
        }
    }

    static synchronized void enable(Context context, boolean enabled) {
        SharedPreferences.Editor editor = store(context).edit().putBoolean("enabled", enabled);
        if (!enabled) editor.remove("events");
        editor.apply();
    }

    private synchronized static void enqueue(Context context, JSONObject event) {
        if (!store(context).getBoolean("enabled", false)) return;
        JSONArray events = read(context);
        while (events.length() >= LIMIT) events.remove(0);
        store(context).edit().putString("events", events.put(event).toString()).apply();
    }

    static synchronized Object next(Context context) {
        JSONArray events = read(context);
        if (events.length() == 0) return JSONObject.NULL;
        Object event = events.remove(0);
        store(context).edit().putString("events", events.toString()).apply();
        return event;
    }

    @Override public void onNewToken(String token) {
        // Only signal the change. The app obtains the current token through register().
        signal("tokenChanged");
    }

    @Override public void onDeletedMessages() {
        signal("messagesDeleted");
    }

    private void signal(String type) {
        try {
            enqueue(this, new JSONObject().put("type", type));
        } catch (JSONException impossible) {
            throw new AssertionError(impossible);
        }
    }

    @Override public void onMessageReceived(RemoteMessage message) {
        received(this, message);
    }

    static void received(Context context, RemoteMessage message) {
        try {
            JSONObject event = new JSONObject().put("type", "message")
                    .put("id", message.getMessageId())
                    .put("sentAt", message.getSentTime())
                    .put("data", new JSONObject(message.getData()));
            RemoteMessage.Notification notification = message.getNotification();
            if (notification != null) {
                event.put("title", notification.getTitle()).put("body", notification.getBody());
            }
            enqueue(context, event);
        } catch (JSONException invalid) {
            try { enqueue(context, new JSONObject().put("type", "messagesDeleted")); }
            catch (JSONException impossible) { throw new AssertionError(impossible); }
        }
    }
}
