## Running Campfire on several servers

A single Campfire container keeps everything to itself: an SQLite database and uploaded files in `/rails/storage`, and a Redis it starts on its own. That's how [ONCE](https://github.com/basecamp/once) runs it, and it's what we recommend.

If you need Campfire to keep running when a server goes down, you can run several containers behind a load balancer instead. They then share:

- a PostgreSQL or MySQL database, instead of SQLite
- an S3-compatible bucket for uploaded files, instead of the storage volume
- a Redis for live updates, background jobs and caching, instead of the one each container starts

You run and look after these yourself. This guide shows how to point Campfire at them.

### What you need

- **PostgreSQL**, or **MySQL** 8.0 or later. We test with PostgreSQL 17 and MySQL 8.4. MariaDB isn't supported.
- **An S3-compatible bucket**: AWS S3, or a service that speaks its API, like Cloudflare R2, Backblaze B2, DigitalOcean Spaces or MinIO.
- **Redis**. Campfire keeps its background jobs in it, so configure it not to evict keys: `maxmemory-policy noeviction`.
- **A load balancer** that handles HTTPS and passes WebSockets through.

Create an empty database and a user that owns it. On PostgreSQL, give the database a UTF-8 locale, like `en_US.UTF-8`, or search won't find words in scripts other than Latin. Campfire creates its tables the first time it starts.

### Configuring the containers

Give every container the same settings. Besides those in the [configuration reference](configuration.md):

#### Secrets

Every container must have the same `SECRET_KEY_BASE`, `VAPID_PRIVATE_KEY` and `VAPID_PUBLIC_KEY`. Otherwise a request handled by another container signs people out, and push notifications stop working.

#### Database

Set `DATABASE_ADAPTER` to `postgresql` or `mysql`, then the variables for that database:

| Variable | Default | What it does |
|---|---|---|
| `DATABASE_ADAPTER` | `sqlite` | `sqlite`, `postgresql` or `mysql`. |
| `POSTGRES_HOST` | `127.0.0.1` | The PostgreSQL server. |
| `POSTGRES_PORT` | `5432` | |
| `POSTGRES_USER` | `postgres` | |
| `POSTGRES_PASSWORD` | | |
| `POSTGRES_DATABASE` | `campfire_production` | |
| `POSTGRES_SSL_MODE` | `prefer` | Set to `require`, or `verify-full` to check the server's certificate as well. |
| `MYSQL_HOST` | `127.0.0.1` | The MySQL server. |
| `MYSQL_PORT` | `3306` | |
| `MYSQL_USER` | `root` | |
| `MYSQL_PASSWORD` | | |
| `MYSQL_DATABASE` | `campfire_production` | |
| `MYSQL_SSL_MODE` | | Set to `required`, or `verify_identity` to check the server's certificate as well. |

#### File storage

Set `ACTIVE_STORAGE_SERVICE` to `s3`, then the variables for your bucket:

| Variable | Default | What it does |
|---|---|---|
| `ACTIVE_STORAGE_SERVICE` | `local` | `local` keeps files in `/rails/storage`. `s3` keeps them in a bucket. |
| `S3_BUCKET` | | The bucket's name. |
| `S3_REGION` | `us-east-1` | The bucket's region. |
| `S3_ACCESS_KEY_ID` | | |
| `S3_SECRET_ACCESS_KEY` | | |
| `S3_ENDPOINT` | | The service's address, for anything but AWS, like `https://<account>.r2.cloudflarestorage.com`. |
| `S3_FORCE_PATH_STYLE` | | Set to `true` for services that want the bucket in the path rather than the host name, like MinIO. |
| `S3_REQUEST_CHECKSUM_CALCULATION` | `when_supported` | Set to `when_required` for services that reject the checksums newer AWS clients send. |
| `S3_RESPONSE_CHECKSUM_VALIDATION` | `when_supported` | Likewise, for the checksums they send back. |

Browsers download files straight from the bucket, and upload chat exports to import straight to it. Allow that in the bucket's CORS settings, with your Campfire's address in place of `https://chat.example.com`:

```json
[
  {
    "AllowedOrigins": [ "https://chat.example.com" ],
    "AllowedMethods": [ "GET", "PUT" ],
    "AllowedHeaders": [ "*" ],
    "MaxAgeSeconds": 3600
  }
]
```

#### Redis

Set `REDIS_URL` to your Redis, like `redis://redis.internal:6379` or `rediss://:password@redis.example.com:6380`. The container then doesn't start a Redis of its own.

#### HTTPS

Let the load balancer handle HTTPS, and set `DISABLE_SSL=true` on the containers. Don't set `TLS_DOMAIN`: each container would ask Let's Encrypt for a certificate of its own. If you send email, set `BASE_URL` to Campfire's public address.

### The load balancer

- Send traffic to port 80 on each container.
- Pass WebSockets through. Live updates use them, at `/cable`.
- Check each container's health at `/up`.
- Sticky sessions aren't needed.
- Allow uploads as large as `MAX_ATTACHMENT_SIZE`.

### Starting and upgrading

Each container prepares the database when it starts: it creates the tables on the first start, and migrates them after an upgrade. Start one container, wait until `/up` answers, then start the others.

To upgrade, do the same: replace one container, wait for it to answer, then replace the rest.

### Example

Two containers on one host, with Docker Compose. In production you'd run them on different servers, with the database, Redis and load balancer on others still.

```yaml
x-campfire: &campfire
  image: ghcr.io/basecamp/once-campfire:latest
  restart: unless-stopped
  environment:
    SECRET_KEY_BASE: ...
    VAPID_PRIVATE_KEY: ...
    VAPID_PUBLIC_KEY: ...
    DISABLE_SSL: "true"
    DATABASE_ADAPTER: postgresql
    POSTGRES_HOST: db.internal
    POSTGRES_USER: campfire
    POSTGRES_PASSWORD: ...
    ACTIVE_STORAGE_SERVICE: s3
    S3_BUCKET: campfire-files
    S3_REGION: eu-central-1
    S3_ACCESS_KEY_ID: ...
    S3_SECRET_ACCESS_KEY: ...
    REDIS_URL: redis://redis.internal:6379

services:
  campfire-1:
    <<: *campfire
    ports:
      - "8081:80"

  campfire-2:
    <<: *campfire
    ports:
      - "8082:80"
```

### What's different

- **Backups.** Back up the database and the bucket with their own tools. `script/admin/prepare-backup`, and ONCE's backups, leave them out.
- **Caching.** A single container keeps recently shown pages in memory, and learns from SQLite when to drop them. Several containers can't, so they render every page afresh.
- **Search** differs a little between databases:
  - SQLite and PostgreSQL find "plan" and "planning" whichever you type.
  - MySQL finds words that start with what you typed, so "plan" finds "planning", but "planning" doesn't find "plan".
  - MySQL ignores words shorter than three letters.
  - PostgreSQL ignores common words like "the" and "about".
  - Campfire creates MySQL's search index without its list of common words, so they can be found. An index rebuilt by other tools, like a restore from `mysqldump`, gets the list back unless `innodb_ft_enable_stopword` is off.
- **Moving an existing Campfire** from SQLite and a storage volume to these services isn't covered.
