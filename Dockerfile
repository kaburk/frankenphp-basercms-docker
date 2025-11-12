# FrankenPHP ベースの baserCMS 5.2 実行用 Dockerfile
# 公式イメージとの差分: Apache -> Caddy(FrankenPHP) / 拡張モジュールは手動導入
# 必要に応じて PHP バージョンはプロジェクト要件へ合わせる
FROM dunglas/frankenphp:1.9-php8.4 AS base

# 作業ディレクトリ
WORKDIR /var/www/html

# 依存ライブラリ & PHP拡張
# baserCMS に必要: pdo_mysql intl mbstring zip gd (画像) json は標準
# gd: jpeg,freetype 有効化
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
        git unzip libicu-dev libonig-dev libzip-dev libpng-dev libjpeg-dev libfreetype6-dev libxml2-dev; \
    docker-php-ext-configure gd --with-freetype --with-jpeg; \
    docker-php-ext-install -j"$(nproc)" intl pdo_mysql mbstring zip gd; \
    rm -rf /var/lib/apt/lists/*;

# Composer (FrankenPHP イメージに含まれていない場合を考慮)
ENV COMPOSER_ALLOW_SUPERUSER=1
RUN if [ ! -x /usr/bin/composer ]; then \
      curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/bin --filename=composer; \
    fi

# ソースコード (bind mount 前提。COPY で vendor キャッシュを持てるように一旦コピー)
COPY . /var/www/html

# composer install (production 想定。開発で Xdebug 等が必要なら別ターゲット化)
# --no-dev は必要に応じて外す
# xdebug は開発用なので --ignore-platform-req で無視
RUN set -eux; \
    composer install --prefer-dist --no-interaction --no-progress --ignore-platform-req=ext-xdebug; \
    chown -R www-data:www-data /var/www/html/vendor

# OPCache 有効化 (パフォーマンス向上)。適宜調整
RUN { \
      echo 'opcache.enable=1'; \
      echo 'opcache.enable_cli=1'; \
      echo 'opcache.memory_consumption=192'; \
      echo 'opcache.interned_strings_buffer=16'; \
      echo 'opcache.max_accelerated_files=10000'; \
      echo 'opcache.validate_timestamps=1'; \
      echo 'opcache.revalidate_freq=2'; \
    } > /usr/local/etc/php/conf.d/opcache.ini

# PHP エラー表示設定（Deprecated 警告を非表示）
RUN { \
      echo 'error_reporting = E_ALL & ~E_DEPRECATED & ~E_STRICT'; \
      echo 'display_errors = Off'; \
      echo 'display_startup_errors = Off'; \
      echo 'log_errors = On'; \
      echo 'error_log = /var/log/php_errors.log'; \
    } > /usr/local/etc/php/conf.d/error-reporting.ini

# 書き込み権限 (初回起動後 bind mount 上で再調整推奨)
# baserCMS は tmp/, logs/, webroot/files/ 等が書き込み対象
RUN chown -R www-data:www-data /var/www/html/tmp /var/www/html/logs || true

# Caddyfile を後で compose でマウントする場合は COPY 不要。ここでは同梱
# ビルドコンテキストがプロジェクトルートなので frankenphp/ 配下を指定
COPY frankenphp/Caddyfile /etc/caddy/Caddyfile

# 起動スクリプトを作成（bind mount で vendor が消えるため起動時に composer install）
RUN echo '#!/bin/sh\n\
cd /var/www/html\n\
if [ ! -d "vendor/cakephp" ]; then\n\
  echo "Installing composer dependencies..."\n\
  composer install --prefer-dist --no-interaction --no-progress --ignore-platform-req=ext-xdebug\n\
fi\n\
exec frankenphp run --config /etc/caddy/Caddyfile --adapter caddyfile\n\
' > /usr/local/bin/start.sh && chmod +x /usr/local/bin/start.sh

EXPOSE 80 443

# カスタム起動スクリプトを使用
CMD ["/usr/local/bin/start.sh"]

# ========================================
# 開発環境用ステージ (Xdebug 有効 + Mailpit)
# ========================================
FROM base AS development

# メール送信設定: Mailpit 経由で送信（開発環境のみ）
# msmtp をインストールして sendmail の代わりに使用
RUN apt-get update && apt-get install -y msmtp msmtp-mta && rm -rf /var/lib/apt/lists/*

# msmtp 設定ファイルを作成
RUN { \
      echo 'account default'; \
      echo 'host franken-mail'; \
      echo 'port 1025'; \
      echo 'from noreply@basercms.local'; \
      echo 'auth off'; \
      echo 'tls off'; \
      echo 'logfile /var/log/msmtp.log'; \
    } > /etc/msmtprc && chmod 644 /etc/msmtprc

# PHP の sendmail_path を msmtp に設定
RUN { \
      echo 'sendmail_path = "/usr/bin/msmtp -t"'; \
    } > /usr/local/etc/php/conf.d/mail.ini

# Xdebug インストール
RUN pecl install xdebug && docker-php-ext-enable xdebug

# Xdebug 設定
RUN { \
      echo 'xdebug.mode=debug'; \
      echo 'xdebug.start_with_request=yes'; \
      echo 'xdebug.client_host=host.docker.internal'; \
      echo 'xdebug.client_port=9003'; \
      echo 'xdebug.log=/var/log/xdebug.log'; \
    } > /usr/local/etc/php/conf.d/xdebug.ini

# OPCache を開発モード向けに調整（リアルタイム反映優先）
RUN { \
      echo 'opcache.enable=1'; \
      echo 'opcache.enable_cli=0'; \
      echo 'opcache.memory_consumption=128'; \
      echo 'opcache.interned_strings_buffer=8'; \
      echo 'opcache.max_accelerated_files=4000'; \
      echo 'opcache.validate_timestamps=1'; \
      echo 'opcache.revalidate_freq=0'; \
    } > /usr/local/etc/php/conf.d/opcache.ini

# 開発環境用エラー表示設定（Deprecated 警告を非表示、その他はログに記録）
RUN { \
      echo 'error_reporting = E_ALL & ~E_DEPRECATED & ~E_STRICT'; \
      echo 'display_errors = Off'; \
      echo 'display_startup_errors = Off'; \
      echo 'log_errors = On'; \
      echo 'error_log = /var/log/php_errors.log'; \
    } > /usr/local/etc/php/conf.d/error-reporting.ini
