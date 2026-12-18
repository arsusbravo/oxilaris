# syntax=docker/dockerfile:1

# Keep NODE_VERSION in sync with .nvmrc and PHP_VERSION with composer.json ("php": "^8.3").
ARG PHP_VERSION=8.3
ARG NODE_VERSION=22

############################################
# 1. PHP dependencies (cached until composer.lock changes)
############################################
FROM composer:2 AS vendor
WORKDIR /app
COPY composer.json composer.lock ./
RUN composer install \
        --no-dev --no-interaction --no-progress --prefer-dist \
        --no-scripts --no-autoloader \
        --ignore-platform-reqs

############################################
# 2. Front-end build (cached until package-lock.json changes)
############################################
FROM node:${NODE_VERSION}-alpine AS assets
WORKDIR /app
COPY package.json package-lock.json .npmrc ./
RUN npm ci
# tailwind.config.js scans Laravel's pagination views, so copy them in to get the same CSS.
COPY --from=vendor /app/vendor/laravel/framework/src/Illuminate/Pagination/resources/views \
                   ./vendor/laravel/framework/src/Illuminate/Pagination/resources/views
COPY vite.config.js postcss.config.js tailwind.config.js ./
COPY resources ./resources
RUN npm run build

############################################
# 3. Runtime: nginx + PHP-FPM on port 8080, as www-data
############################################
FROM serversideup/php:${PHP_VERSION}-fpm-nginx AS app

# All required extensions (pdo_mysql, mbstring, fileinfo, openssl, ...) are in the base image.
ENV PHP_OPCACHE_ENABLE=1 \
    HEALTHCHECK_PATH=/up

WORKDIR /var/www/html

# Libraries first so code changes don't reinstall them.
COPY --chown=www-data:www-data --from=vendor /app/vendor ./vendor
COPY --chown=www-data:www-data . .
COPY --chown=www-data:www-data --from=assets /app/public/build ./public/build

USER www-data

# The autoloader needs the app code; package:discover runs at startup (manifest is rebuilt automatically).
RUN composer dump-autoload --no-dev --optimize --no-interaction --no-scripts \
 && mkdir -p storage/app/public storage/app/private \
             storage/framework/cache/data storage/framework/sessions storage/framework/views \
             storage/logs bootstrap/cache

EXPOSE 8080
