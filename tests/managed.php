<?php

declare(strict_types=1);

function verify(bool $ok, string $message): void
{
    if (!$ok) {
        throw new RuntimeException($message);
    }
}

$cli = realpath($argv[1]);
$catalog = realpath($argv[2]);
verify($cli && $catalog && is_file("$catalog/catalog.json"), 'Expected SDK and catalog');
$dir = sys_get_temp_dir() . '/managed-' . bin2hex(random_bytes(12));
verify(mkdir($dir, 0700), 'Cannot create scratch directory');
try {
    mkdir("$dir/home", 0700);
    $project = "$dir/Managed Application";
    $app = 'dev.example.app';
    $env = ['HOME' => "$dir/home", 'PATH' => getenv('PATH'), 'LANG' => 'C.UTF-8', 'TMPDIR' => $dir,
        'COMPOSER_DISABLE_NETWORK' => '1', 'SURFACE_ANDROID_APP_ID' => $app, 'SURFACE_PLUGIN_CATALOG' => $catalog,
        'SURFACE_PLUGIN_CATALOG_SHA256' => hash_file('sha256', "$catalog/catalog.json")];
    $run = static function (array $cmd, ?string $expect = null, ?string $id = null) use ($dir, $project, $env): void {
        if ($id !== null) {
            $env['SURFACE_ANDROID_APP_ID'] = $id;
        }
        $proc = proc_open(['timeout', '-k', '2', '60', ...$cmd], [['pipe', 'r'], ['pipe', 'w'], ['redirect', 1]],
            $pipes, is_dir($project) ? $project : $dir, $env);
        fclose($pipes[0]);
        $out = stream_get_contents($pipes[1]);
        fclose($pipes[1]);
        $code = proc_close($proc);
        verify($expect === null ? $code === 0 : $code > 0 && $code < 124 && str_contains($out, $expect), "Unexpected result: $out");
    };
    $run([$cli, 'new', $project]);
    $run([$cli, 'plugin', 'add', 'firebase']);
    $check = [$cli, 'check', $project, '--platform', 'android'];
    $run($check, 'Missing or unsafe Android library');
    $run($check, 'Set SURFACE_ANDROID_APP_ID', '');
    $fixture = "$dir/google-services.json";
    file_put_contents($fixture, json_encode([
        'project_info' => ['project_number' => '123456789012', 'project_id' => 'fixture-project'],
        'client' => [['client_info' => ['android_client_info' => ['package_name' => $app],
            'mobilesdk_app_id' => '1:123456789012:android:0123456789abcdef'], 'api_key' => [['current_key' => 'fixture-key']]]],
    ], JSON_THROW_ON_ERROR));
    $generate = [PHP_BINARY, 'vendor/bin/firebase-config', $fixture];
    $run([...$generate, '../bad'], 'Provide an Android application ID');
    $run([...$generate, $app]);
    $file = "$project/.surface/android/$app/firebase/firebase-config.aar";
    verify(is_file($file) && !file_exists("$project/vendor/surfacephp/firebase/firebase-config.aar"), 'Modified vendor');
    $zip = new ZipArchive();
    verify($zip->open($file) === true && str_contains($zip->getFromName('res/values/firebase.xml'), '>fixture-key</string>'), 'Invalid resources');
    $zip->close();
    $before = file_get_contents($file);
    $run($check);
    $run($check, 'Missing or unsafe Android library', 'dev.example.other');
    $run([$cli, 'plugin', 'sync']);
    $run($check);
    verify(file_get_contents($file) === $before, 'Sync changed configuration');
    rename($file, "$dir/external");
    symlink("$dir/external", $file);
    $run($check, 'Missing or unsafe Android library');
    $run([...$generate, $app], 'Refusing to replace a symbolic link');
    verify(file_get_contents("$dir/external") === $before, 'Modified external file');
    unlink($file);
    rename("$dir/external", $file);
    $edit = "$project/vendor/surfacephp/firebase/README.md";
    file_put_contents($edit, 'Local edits');
    $run([$cli, 'plugin', 'sync'], 'Local vendor files changed');
    verify(file_get_contents($edit) === 'Local edits', 'Lost local changes');
    echo "Verified generated resources, sync and isolation\n";
} finally {
    foreach (new RecursiveIteratorIterator(new RecursiveDirectoryIterator($dir, FilesystemIterator::SKIP_DOTS),
        RecursiveIteratorIterator::CHILD_FIRST) as $entry) {
        $entry->isDir() && !$entry->isLink() ? rmdir($entry->getPathname()) : unlink($entry->getPathname());
    }
    rmdir($dir);
}
