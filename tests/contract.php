<?php

declare(strict_types=1);

use Surface\Firebase\Firebase;
use Surface\NativeRequest;

require ($argv[1] ?? dirname(__DIR__) . '/vendor/autoload.php');
require_once dirname(__DIR__) . '/src/Firebase.php';

function surface_native_call(string $plugin, string $operation, string $payload): string
{
    global $calls;
    if ($plugin !== 'firebase' || $payload !== '[]') {
        throw new LogicException('Unexpected plugin or payload');
    }
    $calls[] = $operation;
    return json_encode(['ok' => true, 'value' => match ($operation) {
        'requestPermission' => false,
        'register' => 'test-token',
        'nextEvent' => null,
        'unregister' => true,
    }]);
}

$calls = $values = [];
foreach ([Firebase::requestPermission(), Firebase::register(), Firebase::nextEvent(), Firebase::unregister()] as $request) {
    $request->then(function ($value) use (&$values) {
        $values[] = $value;
    });
}
NativeRequest::tick();
if ($calls !== ['requestPermission', 'register', 'nextEvent', 'unregister']
    || $values !== [false, 'test-token', null, true]) {
    throw new LogicException('Unexpected Firebase dispatch or response');
}
echo "Firebase PHP contract passed\n";
