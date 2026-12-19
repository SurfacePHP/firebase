<?php

declare(strict_types=1);

namespace Surface\Firebase;

use Surface\Native;
use Surface\NativeRequest;

final class Firebase
{
    public static function requestPermission(): NativeRequest
    {
        return Native::request('firebase', 'requestPermission');
    }

    /** Enable token refresh after consent and return the current FCM token. */
    public static function register(): NativeRequest
    {
        return Native::request('firebase', 'register');
    }

    public static function unregister(): NativeRequest
    {
        return Native::request('firebase', 'unregister');
    }

    /** Consume one queued event, or null if the queue is empty. */
    public static function nextEvent(): NativeRequest
    {
        return Native::request('firebase', 'nextEvent');
    }
}
