#!/bin/bash
# baserCMS リセットスクリプト
# このスクリプトは baserCMS を初期化し、再インストール可能な状態にします

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

echo "========================================="
echo "  baserCMS リセットスクリプト"
echo "========================================="
echo ""
echo "このスクリプトは以下の処理を実行します:"
echo "  1. データベースの削除と再作成"
echo "  2. 設定ファイルの削除"
echo "  3. キャッシュとログのクリア"
echo "  4. 必要なディレクトリの作成"
echo "  5. アップロードファイルの削除（オプション）"
echo ""
read -p "続行しますか? (y/N): " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "中止しました。"
    exit 1
fi

# 1. データベースのリセット
echo ""
echo "📦 データベースをリセット中..."
docker exec franken-db mysql -u root -proot -e "DROP DATABASE IF EXISTS baser;" 2>/dev/null || true
docker exec franken-db mysql -u root -proot -e "CREATE DATABASE baser CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;" 2>/dev/null
docker exec franken-db mysql -u root -proot -e "GRANT ALL PRIVILEGES ON baser.* TO 'baser'@'%';" 2>/dev/null
echo "✅ データベースをリセットしました"

# 2. 設定ファイルの削除
echo ""
echo "📝 設定ファイルを削除中..."

# app_local.php を削除
if [ -f "$PROJECT_ROOT/config/app_local.php" ]; then
    rm "$PROJECT_ROOT/config/app_local.php"
    echo "  - config/app_local.php を削除"
fi

# install.php を削除
if [ -f "$PROJECT_ROOT/config/install.php" ]; then
    rm "$PROJECT_ROOT/config/install.php"
    echo "  - config/install.php を削除"
fi

# .env を削除（存在する場合）
if [ -f "$PROJECT_ROOT/config/.env" ]; then
    rm "$PROJECT_ROOT/config/.env"
    echo "  - config/.env を削除"
fi

# JWT キーを削除
if [ -f "$PROJECT_ROOT/config/jwt.key" ]; then
    rm "$PROJECT_ROOT/config/jwt.key"
    echo "  - config/jwt.key を削除"
fi

if [ -f "$PROJECT_ROOT/config/jwt.pem" ]; then
    rm "$PROJECT_ROOT/config/jwt.pem"
    echo "  - config/jwt.pem を削除"
fi

echo "✅ 設定ファイルを削除しました"

# 3. キャッシュとログのクリア
echo ""
echo "🗑️  キャッシュとログをクリア中..."

# tmp ディレクトリのクリア（ディレクトリ構造は維持）
if [ -d "$PROJECT_ROOT/tmp/cache" ]; then
    find "$PROJECT_ROOT/tmp/cache" -mindepth 1 -type f -delete 2>/dev/null || true
    find "$PROJECT_ROOT/tmp/cache" -mindepth 1 -type d -empty -delete 2>/dev/null || true
    echo "  - tmp/cache をクリア"
fi

if [ -d "$PROJECT_ROOT/tmp/sessions" ]; then
    find "$PROJECT_ROOT/tmp/sessions" -type f -delete 2>/dev/null || true
    echo "  - tmp/sessions をクリア"
fi

if [ -d "$PROJECT_ROOT/tmp" ]; then
    # tests ディレクトリ以外のキャッシュをクリア
    find "$PROJECT_ROOT/tmp" -mindepth 1 -maxdepth 1 -type f -delete 2>/dev/null || true
    echo "  - tmp/ の一時ファイルをクリア"
fi

# debug_kit.sqlite を削除
if [ -f "$PROJECT_ROOT/tmp/debug_kit.sqlite" ]; then
    rm "$PROJECT_ROOT/tmp/debug_kit.sqlite"
    echo "  - tmp/debug_kit.sqlite を削除"
fi

# logs ディレクトリのクリア
if [ -d "$PROJECT_ROOT/logs" ]; then
    find "$PROJECT_ROOT/logs" -type f -name "*.log" -delete 2>/dev/null || true
    echo "  - logs/ をクリア"
fi

# webroot/files のキャッシュをクリア
if [ -d "$PROJECT_ROOT/webroot/files/cache" ]; then
    find "$PROJECT_ROOT/webroot/files/cache" -type f -delete 2>/dev/null || true
    echo "  - webroot/files/cache をクリア"
fi

echo "✅ キャッシュとログをクリアしました"

# 3.5. 必要なディレクトリの作成
echo ""
echo "📁 必要なディレクトリを作成中..."

# tmp/sessions ディレクトリを作成
if [ ! -d "$PROJECT_ROOT/tmp/sessions" ]; then
    mkdir -p "$PROJECT_ROOT/tmp/sessions"
    chmod 777 "$PROJECT_ROOT/tmp/sessions"
    echo "  - tmp/sessions を作成"
fi

# tmp/cache ディレクトリを確認
if [ ! -d "$PROJECT_ROOT/tmp/cache" ]; then
    mkdir -p "$PROJECT_ROOT/tmp/cache"
    chmod 777 "$PROJECT_ROOT/tmp/cache"
    echo "  - tmp/cache を作成"
fi

# logs ディレクトリを確認
if [ ! -d "$PROJECT_ROOT/logs" ]; then
    mkdir -p "$PROJECT_ROOT/logs"
    chmod 777 "$PROJECT_ROOT/logs"
    echo "  - logs を作成"
fi

echo "✅ 必要なディレクトリを作成しました"

# 3.6. 最低限の app_local.php を作成
echo ""
echo "📝 最低限の設定ファイルを作成中..."

# ランダムなソルトを生成
SALT=$(openssl rand -base64 32 | tr -d "=+/" | cut -c1-64)

# app_local.php を作成
cat > "$PROJECT_ROOT/config/app_local.php" << 'PHPEOF'
<?php
/*
 * baserCMS リセット後の最低限の設定
 * インストーラー実行後、この設定は上書きされます
 */
return [
    'debug' => filter_var(env('DEBUG', true), FILTER_VALIDATE_BOOLEAN),
    'Security' => [
        'salt' => env('SECURITY_SALT', 'TEMP_SALT_WILL_BE_REPLACED'),
    ],
];
PHPEOF

# ソルトを置換
sed -i '' "s/TEMP_SALT_WILL_BE_REPLACED/$SALT/g" "$PROJECT_ROOT/config/app_local.php"

echo "  - config/app_local.php を作成（一時的なソルト設定）"
echo "✅ 設定ファイルを作成しました"

# 4. アップロードファイルの削除（オプション）
echo ""
read -p "アップロードファイル (webroot/files/) も削除しますか? (y/N): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    if [ -d "$PROJECT_ROOT/webroot/files" ]; then
        # theme_configs と .gitkeep 以外を削除
        find "$PROJECT_ROOT/webroot/files" -mindepth 1 ! -name '.gitkeep' ! -path '*/theme_configs*' -delete 2>/dev/null || true
        echo "✅ アップロードファイルを削除しました"
    fi
else
    echo "⏭️  アップロードファイルはそのまま保持します"
fi

# 5. コンテナの再起動
echo ""
read -p "コンテナを再起動しますか? (Y/n): " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Nn]$ ]]; then
    echo "🔄 コンテナを再起動中..."
    cd "$PROJECT_ROOT"
    docker compose -f frankenphp/docker-compose.franken.yml restart franken-app
    echo "✅ コンテナを再起動しました"
fi

echo ""
echo "========================================="
echo "✅ baserCMS のリセットが完了しました！"
echo "========================================="
echo ""
echo "次の手順:"
echo "  1. ブラウザで http://localhost:8080 にアクセス"
echo "  2. インストールウィザードに従ってセットアップ"
echo ""
echo "データベース接続情報:"
echo "  - ホスト: franken-db"
echo "  - ポート: 3306"
echo "  - データベース名: baser"
echo "  - ユーザー名: baser"
echo "  - パスワード: baser"
echo ""
