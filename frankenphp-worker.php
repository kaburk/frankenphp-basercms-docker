<?php
/**
 * FrankenPHP Worker Mode Entry Point for baserCMS
 *
 * This file is specifically designed for FrankenPHP's worker mode.
 * It keeps the application loaded in memory and handles multiple requests.
 */

declare(strict_types=1);

use Cake\Http\Server;
use App\Application;

require dirname(__DIR__) . '/vendor/autoload.php';

// アプリケーションとサーバーを初期化（一度だけ）
$application = new Application(dirname(__DIR__) . '/config');
$server = new Server($application);

// Worker ループ: リクエストごとに実行される
while (frankenphp_handle_request(function () use ($server) {
    // 各リクエストを処理
    $server->emit($server->run());
})) {
    // クリーンアップ処理（必要に応じて）
    gc_collect_cycles();
}
