# OXIlaris

Laravel 13 (PHP 8.3) + Blade/Alpine + Vue 3 islands, built with Vite. MySQL. Queued jobs (database queue), no scheduler.

## Local development

### Herd (unchanged)

```bash
composer install
npm ci
npm run dev        # or: npm run build
php artisan migrate
```

### Docker (optional)

Runs its own MySQL 8.4, PHP and Vite under the Compose project `oxilaris-dev`. Your `.env` is read; database and URL values are overridden inside the containers only.

```bash
docker compose -f compose.dev.yaml up -d          # http://localhost:8088, Vite on :5174, MySQL on 127.0.0.1:33061
docker compose -f compose.dev.yaml logs -f app
docker compose -f compose.dev.yaml exec app php artisan migrate
docker compose -f compose.dev.yaml down           # add -v to drop the dev database
```

Don't run `npm run dev` on the Mac at the same time: both write `public/hot`.

### Tests

```bash
php artisan test
```

## Production

The server runs Traefik (network `proxy`) and MySQL 8.4 (network `db`, host `mysql`) separately. The repo lives in `/srv/apps/<SITE>`.

```bash
cp .env.production.example .env      # fill in, see comments in the file
docker compose up -d --build         # builds the image, runs migrations, starts app + queue
docker compose ps
docker compose logs -f app queue
docker compose exec app php artisan about
docker compose exec app php artisan down    # maintenance mode
docker compose exec app php artisan up
```

On startup, the `app` container runs `storage:link`, `migrate --force` and `optimize`. It never seeds or wipes. In production these commands are blocked: `migrate:fresh`, `migrate:refresh`, `migrate:reset`, `migrate:rollback`, `db:wipe` and `db:seed`.

Uploaded files live in the named volume `<SITE>_storage` (mounted at `storage/app`).

## Moving the existing data

Placeholders: `<DB_NAME>` is the database name, and `<SITE>` is the site name (also the Compose project and volume prefix).
Keep `dump.sql` and the storage archive **out of the repo**. `*.sql` is git-ignored and docker-ignored, but store them outside `/srv/apps/<SITE>` anyway.

**1. Old server: maintenance mode** (stops writes. Also stop its queue worker, so no jobs run twice):

```bash
php artisan down
```

**2. Old server: dump the database**

```bash
mysqldump --single-transaction --routines --events --default-character-set=utf8mb4 \
  -u <USER> -p <DB_NAME> > dump.sql
# If the old server is MySQL with GTID enabled, also add: --set-gtid-purged=OFF
tar czf storage-app.tgz -C /path/to/old/site/storage app
```

Check the dump before importing:

```bash
grep -c 'DROP TABLE IF EXISTS' dump.sql     # should be > 0
head -1 dump.sql                            # MariaDB "sandbox" line? see below
grep -o 'COLLATE[= ][a-z0-9_]*' dump.sql | sort | uniq -c
```

- **No `DROP TABLE IF EXISTS`** (dumped with `--skip-add-drop-table` or `--skip-opt`): the import fails on the tables the new app already created at its first start. Empty the target database first: drop and recreate it with your DB script, and keep the app stopped until the import is done.
- **Dump from MariaDB**: recent MariaDB `mysqldump` writes `/*M!999999\- enable the sandbox mode */` as line 1, which the MySQL client rejects. Remove it: `sed -i '1{/999999/d}' dump.sql`. MariaDB 11.x may also use `utf8mb4_uca1400_ai_ci`, which MySQL doesn't know. Replace it: `sed -i 's/utf8mb4_uca1400_ai_ci/utf8mb4_unicode_ci/g' dump.sql`.

Copy both files to the new server (outside the repo folder).

**3. New server: stop the app** (and the queue)

```bash
cd /srv/apps/<SITE> && docker compose stop app queue
```

**4. Import**

```bash
docker exec -i mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot <DB_NAME>' < dump.sql
```

Before starting the queue, look for pending jobs that came along in the dump. They would run again on the new server:

```bash
docker exec mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot <DB_NAME> -e "SELECT id, queue, LEFT(payload,120) FROM jobs"'
```

**5. Start the app.** Only migrations newer than the old server's run:

```bash
docker compose up -d
docker compose logs app | grep -A20 'Running migrations'
```

**6. Copy the uploaded files into the `storage` volume**

```bash
docker run --rm -v <SITE>_storage:/dest -v "$PWD/../storage-app.tgz":/src.tgz:ro alpine \
  sh -c 'tar xzf /src.tgz -C /tmp && cp -a /tmp/app/. /dest/ && chown -R 33:33 /dest'
docker compose restart app
```

**7. Compare row counts** (run on both servers and compare):

```bash
# Old server
for t in users stores products product_variants channel_integrations channel_listings ad_campaigns ai_content_requests job_logs channel_type_settings migrations; do
  echo "$t $(mysql -u <USER> -p<PASSWORD> -N -e "SELECT COUNT(*) FROM $t" <DB_NAME>)"
done

# New server
for t in users stores products product_variants channel_integrations channel_listings ad_campaigns ai_content_requests job_logs channel_type_settings migrations; do
  echo "$t $(docker exec mysql sh -c "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -uroot -N -e 'SELECT COUNT(*) FROM $t' <DB_NAME>")"
done
```

Then check a few uploaded product images and log in once. Bring the old site back up (`php artisan up`) only if you are rolling back.
