# baserCMS 5.2 + FrankenPHP 開発環境

FrankenPHP (Caddy + PHP) を使用した baserCMS 5.2 の Docker 開発環境です。

## 🚀 特徴

- **FrankenPHP 1.9 + PHP 8.4**: 最新の高速 PHP アプリケーションサーバー
- **Worker モード**: PHP プロセスをメモリ常駐させ、パフォーマンス大幅向上
- **開発ツール統合**: Xdebug, Mailpit, Adminer を標準搭載
- **マルチステージビルド**: 開発環境と本番環境を切り替え可能
- **データ永続化**: アップロードファイルとログを Named Volume で保護

## 📦 構成サービス

| サービス | 説明 | ポート |
|---------|------|--------|
| **franken-app** | FrankenPHP + baserCMS | http://localhost:8080 |
| **franken-db** | MySQL 8.4 | localhost:3307 |
| **franken-mail** | Mailpit (メールキャッチ) | http://localhost:8025 |
| **franken-adminer** | Adminer (DB管理) | http://localhost:8081 |

## 🎯 クイックスタート

### 1. コンテナ起動

```bash
# プロジェクトルート(作業するフォルダ)で実行
cd {プロジェクトルート}

# 公式サイトからbaserCMSを取得
wget https://basercms.net/packages/download_exec/basercms-5.2.0.zip

# 解凍
unzip basercms-5.2.0.zip

# FrankenPHPで動作させるための設定ファイルを取得
git clone git@github.com:kaburk/frankenphp-basercms-docker.git frankenphp

# 開発環境（Xdebug + Mailpit 有効）
docker compose -f frankenphp/docker-compose.franken.yml up -d --build

# 起動確認
docker compose -f frankenphp/docker-compose.franken.yml ps
```

### 2. baserCMS インストール

ブラウザで http://localhost:8080 にアクセスし、インストールウィザードを実行します。

**データベース接続情報:**
- **データベース種類**: MySQL
- **ホスト**: `franken-db`
- **ポート**: `3306`
- **データベース名**: `baser`
- **ユーザー名**: `baser`
- **パスワード**: `baser`

### 3. ファイル権限設定（必要に応じて）

```bash
docker exec franken-app chown -R www-data:www-data tmp logs webroot/files
docker exec franken-app chmod -R 775 tmp logs webroot/files
```

### 4. baserCMS のリセット（再インストール）

baserCMS を初期化して再インストールしたい場合は、リセットスクリプトを使用します。

**自動リセット（推奨）:**
```bash
./frankenphp/reset-basercms.sh
```

このスクリプトは以下の処理を実行します:
- データベースの削除と再作成
- 設定ファイルの削除（`app_local.php`, `install.php`, JWT キー等）
- キャッシュとログのクリア
- 必要なディレクトリの作成（`tmp/sessions`, `tmp/cache`, `logs`）
- 最低限の `app_local.php` の自動生成（一時的なセキュリティソルト付き）
- アップロードファイルの削除（オプション）
- コンテナの再起動（オプション）

**手動リセット:**

```bash
# 1. データベースのリセット
docker exec franken-db mysql -u root -proot -e "DROP DATABASE IF EXISTS baser;"
docker exec franken-db mysql -u root -proot -e "CREATE DATABASE baser CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
docker exec franken-db mysql -u root -proot -e "GRANT ALL PRIVILEGES ON baser.* TO 'baser'@'%';"

# 2. 設定ファイルの削除
rm -f config/app_local.php config/install.php config/jwt.key config/jwt.pem config/.env

# 3. キャッシュとログのクリア
find tmp/cache -mindepth 1 -type f -delete
find tmp/cache -mindepth 1 -type d -empty -delete
find tmp -mindepth 1 -maxdepth 1 -type f -delete
find logs -type f -name "*.log" -delete
rm -f tmp/debug_kit.sqlite
find webroot/files/cache -type f -delete 2>/dev/null

# 4. 必要なディレクトリの作成
mkdir -p tmp/sessions tmp/cache logs
chmod 777 tmp/sessions tmp/cache logs

# 5. 最低限の設定ファイルを作成
cat > config/app_local.php << 'EOF'
<?php
return [
    'debug' => filter_var(env('DEBUG', true), FILTER_VALIDATE_BOOLEAN),
    'Security' => [
        'salt' => env('SECURITY_SALT', 'TEMP_SALT'),
    ],
];
EOF
# ソルトをランダム生成して置換
sed -i '' "s/TEMP_SALT/$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-64)/g" config/app_local.php

# 6. アップロードファイルの削除（オプション）
find webroot/files -mindepth 1 ! -name '.gitkeep' ! -path '*/theme_configs*' -delete

# 7. コンテナの再起動
docker compose -f frankenphp/docker-compose.franken.yml restart franken-app
```

リセット後、http://localhost:8080 にアクセスしてインストールウィザードを実行してください。

## 🔧 開発ツール

### Adminer (データベース管理)

- **URL**: http://localhost:8081
- **サーバー**: `franken-db`
- **ユーザー名**: `baser`
- **パスワード**: `baser`
- **データベース**: `baser`

### Mailpit (メールテスト)

開発環境では全てのメールが Mailpit にキャッチされます。

- **URL**: http://localhost:8025
- **SMTP**: `localhost:1026`

**メール送信テスト:**
```bash
docker exec franken-app sh -c 'echo -e "Subject: Test\n\nHello" | /usr/bin/msmtp test@example.com'
```

### Xdebug (デバッグ)

開発環境では Xdebug が自動的に有効化されます。

#### VS Code 設定

**必須:** PHP Debug 拡張機能 (`xdebug.php-debug`) をインストールしてください。

`.vscode/launch.json` を作成（pathMappings が必須）:
```json
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Listen for Xdebug",
      "type": "php",
      "request": "launch",
      "port": 9003,
      "pathMappings": {
        "/var/www/html": "${workspaceFolder}"
      },
      "log": true,
      "xdebugSettings": {
        "max_data": 65535,
        "show_hidden": 1,
        "max_children": 100,
        "max_depth": 5
      }
    }
  ]
}
```

#### デバッグ手順

1. VS Code で「実行とデバッグ」パネルを開く（⌘+Shift+D）
2. 「Listen for Xdebug」を選択して F5 キーを押す
3. ブレークポイントを設定（行番号の左をクリック）
4. ブラウザでページにアクセス

#### ⚠️ Worker モード使用時の重要な注意点

**Worker モードではブレークポイントが止まらない場合があります:**

- ❌ **止まらない箇所**: `frankenphp-worker.php` の初期化部分（ループ外）
- ✅ **止まる箇所**: コントローラー、モデル、ビュー、リクエスト処理中のコード

**解決方法: デバッグ中は Worker モードを無効化**

```bash
# Worker モード無効化でデバッグ実行
FRANKENPHP_WORKER=0 docker compose -f frankenphp/docker-compose.franken.yml up -d

# デバッグ完了後、Worker モード再有効化
FRANKENPHP_WORKER=1 docker compose -f frankenphp/docker-compose.franken.yml up -d
```

Worker モードを無効化すると、全ての箇所でブレークポイントが正常に機能します。

#### トラブルシューティング

**ブレークポイントが止まらない場合:**

1. pathMappings が正しく設定されているか確認
2. VS Code のステータスバーに "Xdebug: Listening" が表示されているか確認
3. Xdebug ログを確認:
   ```bash
   docker exec franken-app tail -f /var/log/xdebug.log
   ```
4. Worker モードを無効化してテスト

**Xdebug を無効化:**
```bash
XDEBUG_MODE=off docker compose -f frankenphp/docker-compose.franken.yml up -d
```

## ⚙️ 環境設定

### 開発環境 vs 本番環境

**開発環境（デフォルト）:**
```bash
# Xdebug 有効 + Mailpit + OPcache 最適化（リアルタイム反映優先）
docker compose -f frankenphp/docker-compose.franken.yml up -d --build
```

**本番環境:**
```bash
# Xdebug 無効 + 本番用 OPcache 設定
BUILD_TARGET=base APP_ENV=production docker compose -f frankenphp/docker-compose.franken.yml up -d --build
```

### Worker モード

Worker モードは PHP アプリケーションをメモリに常駐させ、リクエストごとの PHP 起動オーバーヘッドを削減します。

#### Worker モードの確認方法

**1. コマンドラインで確認:**
```bash
# 環境変数を確認（最も簡単）
docker exec franken-app php -r 'echo getenv("FRANKENPHP_WORKER") ? "Worker Mode: ENABLED\n" : "Worker Mode: DISABLED\n";'
```

**2. ログで確認:**
```bash
docker compose -f frankenphp/docker-compose.franken.yml logs franken-app | grep -i worker
```

#### Worker モードを有効にする

**前提条件: baserCMS のセットアップが完了していること**

**重要:** Worker モードで専用ファイル (`frankenphp-worker.php`) を使用する場合は、事前に `frankenphp/` フォルダから `webroot/` にコピーしてください:
```bash
cp frankenphp/frankenphp-worker.php webroot/
```

**方法 1: 環境変数で有効化（最も簡単）**

```bash
# 環境変数を設定してコンテナを再起動
FRANKENPHP_WORKER=1 docker compose -f frankenphp/docker-compose.franken.yml up -d
```

または、`.env` ファイルに追記:
```bash
FRANKENPHP_WORKER=1
```

**方法 2: 専用 Worker ファイルを使用**

1. `frankenphp-worker.php` を `webroot/` にコピー:
```bash
cp frankenphp/frankenphp-worker.php webroot/
```

2. `frankenphp/Caddyfile` を編集:
```ini
{
    frankenphp {
        worker {
            file /var/www/html/webroot/frankenphp-worker.php
            num 2
        }
    }
    order php_server before file_server
}
```

3. 環境変数を設定してコンテナを再起動:
```bash
FRANKENPHP_WORKER=1 docker compose -f frankenphp/docker-compose.franken.yml restart franken-app
```

**方法 2: index.php を使用**

1. 環境変数を設定:
```bash
FRANKENPHP_WORKER=1
```

2. `frankenphp/Caddyfile` を編集:
```ini
{
    frankenphp {
        worker {
            file /var/www/html/webroot/index.php
            num 2
        }
    }
    order php_server before file_server
}
```

3. コンテナを再起動:
```bash
docker compose -f frankenphp/docker-compose.franken.yml restart franken-app
```

**Worker プロセス数の調整:**
- `num 2` の値を CPU コア数に応じて変更
- 推奨: CPU コア数と同じか、コア数 - 1

#### Worker モードを無効にする

**方法 1: 環境変数で無効化（最も簡単）**

```bash
# 環境変数を 0 に設定してコンテナを再起動
FRANKENPHP_WORKER=0 docker compose -f frankenphp/docker-compose.franken.yml up -d
```

または、`.env` ファイルから `FRANKENPHP_WORKER=1` を削除/コメントアウト。

**方法 2: Caddyfile でコメントアウト**

`frankenphp/Caddyfile` を編集:
```ini
{
    frankenphp {
        # Worker モードを無効化
        # worker {
        #     file /var/www/html/webroot/frankenphp-worker.php
        #     num 2
        # }
    }
    order php_server before file_server
}
```

コンテナを再起動:
```bash
FRANKENPHP_WORKER=0 docker compose -f frankenphp/docker-compose.franken.yml restart franken-app
```

**方法 3: 完全削除**

`frankenphp/Caddyfile` から `worker` ブロックを削除:
```ini
{
    frankenphp {
    }
    order php_server before file_server
}
```

#### Worker モード使用時の注意点

**⚠️ 重要:**
- グローバル変数や静的変数はリクエスト間で共有されます
- セッションや認証情報が漏洩する可能性があるため注意
- データベース接続は適切にクリーンアップすること
- メモリリークに注意（長時間稼働時）

**⚠️ Xdebug デバッグの制限:**
- **Worker モードでは Xdebug のブレークポイントが正常に動作しない場合があります**
- 初期化部分（Application/Server のコンストラクタ等）では止まりません
- **デバッグ時は Worker モードを無効化することを強く推奨:**
  ```bash
  FRANKENPHP_WORKER=0 docker compose -f frankenphp/docker-compose.franken.yml up -d
  ```
- 詳細は「Xdebug (デバッグ)」セクションを参照

**推奨:**
- 開発環境では無効化してデバッグしやすくする
- 本番環境でパフォーマンスが必要な場合のみ有効化
- 有効化後は十分にテストを実施

**トラブルシューティング:**
```bash
# Worker モードで起動に失敗する場合
# 1. ログを確認
docker compose -f frankenphp/docker-compose.franken.yml logs franken-app --tail 50

# 2. Worker モードを無効化して通常モードで起動
# Caddyfile の worker ブロックをコメントアウト

# 3. baserCMS のセットアップが完了しているか確認
# http://localhost:8080 にアクセス
```

### データ永続化

以下のデータは Named Volume で永続化されます（コンテナ削除後も保持）:

- **アップロードファイル**: `files-data` → `webroot/files/`
- **ログファイル**: `logs-data` → `logs/`
- **データベース**: `franken-db-data` → MySQL データ

**永続化を有効化:**
```yaml
# docker-compose.franken.yml で以下のコメントを解除
volumes:
  - files-data:/var/www/html/webroot/files
  - logs-data:/var/www/html/logs
```

## 🛠️ よく使うコマンド

### コンテナ操作

```bash
# 全サービス起動
docker compose -f frankenphp/docker-compose.franken.yml up -d

# 特定サービスのみ再起動
docker compose -f frankenphp/docker-compose.franken.yml restart franken-app

# ログ確認
docker compose -f frankenphp/docker-compose.franken.yml logs -f franken-app

# コンテナに入る
docker exec -it franken-app sh

# 全サービス停止
docker compose -f frankenphp/docker-compose.franken.yml down

# データも含めて完全削除
docker compose -f frankenphp/docker-compose.franken.yml down -v
```

### PHP コマンド実行

```bash
# PHP バージョン確認
docker exec franken-app php -v

# Composer インストール
docker exec franken-app composer install

# CakePHP コマンド
docker exec franken-app bin/cake --help

# PHPUnit テスト
docker exec franken-app vendor/bin/phpunit
```

### データベース操作

```bash
# MySQL クライアント接続
docker exec -it franken-db mysql -u baser -p baser

# データベースバックアップ
docker exec franken-db mysqldump -u baser -pbaser baser > backup.sql

# データベースリストア
docker exec -i franken-db mysql -u baser -pbaser baser < backup.sql

# データベースのリセット（再インストール用）
docker exec franken-db mysql -u root -proot -e "DROP DATABASE IF EXISTS baser;"
docker exec franken-db mysql -u root -proot -e "CREATE DATABASE baser CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
docker exec franken-db mysql -u root -proot -e "GRANT ALL PRIVILEGES ON baser.* TO 'baser'@'%';"
```

### baserCMS 管理

```bash
# baserCMS を完全リセット（再インストール可能な状態に）
./frankenphp/reset-basercms.sh

# キャッシュクリア
find tmp/cache -type f -delete
find tmp/sessions -type f -delete

# ログクリア
find logs -type f -name "*.log" -delete
```

## 📁 ディレクトリ構成

```
プロジェクトルート/
├── config/
│   ├── app_local.php      # ローカル設定（インストール時に自動生成）
│   └── install.php        # インストール情報（インストール時に自動生成）
├── frankenphp/
│   ├── Dockerfile         # FrankenPHP コンテナ定義
│   ├── Caddyfile         # Caddy Web サーバー設定
│   ├── docker-compose.franken.yml  # Docker Compose 定義
│   ├── reset-basercms.sh # baserCMS リセットスクリプト
│   ├── frankenphp-worker.php  # Worker モード用エントリーポイント（テンプレート）
│   └── README.md         # このファイル
└── webroot/
    ├── index.php         # 通常モード用エントリーポイント
    └── frankenphp-worker.php  # Worker モード用（frankenphp/からコピー）
```

**注意:** `frankenphp-worker.php` を Worker モードで使用する場合は、`frankenphp/` フォルダから `webroot/` にコピーしてください。

## 🔍 トラブルシューティング

### コンテナが起動しない

```bash
# ログを確認
docker compose -f frankenphp/docker-compose.franken.yml logs franken-app

# コンテナを再ビルド
docker compose -f frankenphp/docker-compose.franken.yml build --no-cache franken-app
docker compose -f frankenphp/docker-compose.franken.yml up -d franken-app
```

### vendor ディレクトリが空

起動スクリプトが自動的に `composer install` を実行しますが、手動実行も可能です:

```bash
docker exec franken-app composer install
```

### ファイルアップロードが失敗する

```bash
# 書き込み権限を確認・修正
docker exec franken-app ls -la webroot/files
docker exec franken-app chown -R www-data:www-data webroot/files
docker exec franken-app chmod -R 775 webroot/files
```

### データベース接続エラー

1. コンテナ間通信を確認:
```bash
docker exec franken-app ping -c 3 franken-db
```

2. MySQL が起動しているか確認:
```bash
docker compose -f frankenphp/docker-compose.franken.yml ps franken-db
```

3. 接続情報を確認:
```bash
docker exec -it franken-db mysql -u baser -pbaser -e "SHOW DATABASES;"
```

## 📚 技術スタック

| 項目 | バージョン |
|------|-----------|
| FrankenPHP | 1.9.1 |
| PHP | 8.4.14 |
| Caddy | 2.10.2 |
| MySQL | 8.4 |
| baserCMS | 5.2.x |
| CakePHP | 5.x |

## 🔗 関連リンク

- [FrankenPHP 公式ドキュメント](https://frankenphp.dev/)
- [baserCMS 公式サイト](https://basercms.net/)
- [CakePHP ドキュメント](https://book.cakephp.org/5/ja/)
- [Caddy ドキュメント](https://caddyserver.com/docs/)

## 📝 補足

### 環境変数

以下の環境変数で動作をカスタマイズできます:

| 変数名 | デフォルト | 説明 |
|--------|-----------|------|
| `BUILD_TARGET` | `development` | ビルドステージ (`development` or `base`) |
| `APP_ENV` | `development` | アプリケーション環境 |
| `XDEBUG_MODE` | `debug` | Xdebug モード (`debug`, `off`, `coverage` など) |
| `FRANKENPHP_WORKER` | `0` | Worker モード有効化 (`0`: 無効, `1`: 有効) |

**使用例:**
```bash
# 本番環境で Worker モード有効化
BUILD_TARGET=base APP_ENV=production FRANKENPHP_WORKER=1 docker compose -f frankenphp/docker-compose.franken.yml up -d
```

### セキュリティヘッダー

本番環境では以下のセキュリティヘッダーが自動的に設定されます（`Caddyfile` で定義）:

- `X-Frame-Options: SAMEORIGIN`
- `X-Content-Type-Options: nosniff`
- `X-XSS-Protection: 1; mode=block`
- `Referrer-Policy: strict-origin-when-cross-origin`
- `Permissions-Policy: geolocation=(), microphone=(), camera=()`

### パフォーマンス最適化

**OPcache 設定:**
- 開発環境: リアルタイム反映優先（`revalidate_freq=0`）
- 本番環境: キャッシュ優先（`revalidate_freq=2`）

**Worker モード:**
- リクエストごとの PHP 起動オーバーヘッドを削減
- メモリ使用量は増加するが、スループットが向上
- CPU コア数に応じて `num` を調整推奨
