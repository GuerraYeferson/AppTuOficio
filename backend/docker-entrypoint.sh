#!/bin/sh
set -eu

php artisan config:cache
php artisan migrate --force
php artisan db:seed --class=TradeSeeder --force

if [ -n "${ADMIN_EMAIL:-}" ] && [ -n "${ADMIN_PASSWORD:-}" ]; then
    php artisan db:seed --class=AdminSeeder --force
fi

exec apache2-foreground
