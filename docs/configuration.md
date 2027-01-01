## Configuration

Campfire is configured with environment variables. This page lists every one of them. The [self-hosting guide](self-hosting.md) shows how to set them when you run the Docker image, and [ONCE](https://github.com/basecamp/once) sets the required ones for you.

Campfire reads these variables when it starts, so restart it after you change one.

### Required

| Variable | What it does |
|---|---|
| `SECRET_KEY_BASE` | The basis for signed cookies, sessions and other signed values. A long, random string. Changing it signs everyone out. |
| `VAPID_PRIVATE_KEY` | The private half of the key pair used to send push notifications. |
| `VAPID_PUBLIC_KEY` | The public half of that key pair. Changing the pair stops existing push subscriptions from working. |

`script/admin/generate-secrets` prints a fresh set of all three. See [Secrets](self-hosting.md#secrets).

### HTTPS

Set one of these two.

| Variable | What it does |
|---|---|
| `TLS_DOMAIN` | The domain Campfire answers on, like `chat.example.com`. Campfire gets a certificate for it from Let's Encrypt and serves HTTPS on port 443. List several domains separated by commas. |
| `DISABLE_SSL` | Set to `true` to serve plain HTTP on port 80, for example behind a proxy that handles HTTPS, or on your own network. |

See [SSL](self-hosting.md#ssl).

### Email (optional)

Email lets people reset their own passwords. It's on when `SMTP_ADDRESS`, `MAILER_FROM_ADDRESS` and a public address (`BASE_URL`, or `TLS_DOMAIN`) are all set.

| Variable | Default | What it does |
|---|---|---|
| `SMTP_ADDRESS` | | The SMTP server, like `smtp.postmarkapp.com`. |
| `MAILER_FROM_ADDRESS` | | Who the emails come from, like `Campfire <campfire@chat.example.com>`. |
| `BASE_URL` | `https://` and the first `TLS_DOMAIN` | Campfire's public address, used for links in emails. Starts with `http://` or `https://`. |
| `SMTP_PORT` | `587` | The port to connect to. |
| `SMTP_USERNAME` | | The login for the SMTP server. |
| `SMTP_PASSWORD` | | The password for the SMTP server. |
| `SMTP_ENABLED` | | Set to `false` to turn email off and keep the other settings. |
| `SMTP_TLS` | | Set to `true` for servers that only accept implicit TLS, usually on port 465. |
| `SMTP_DOMAIN` | | The domain Campfire announces itself as when it connects. |
| `SMTP_AUTHENTICATION` | `plain` | The authentication method, like `login` or `cram_md5`. |
| `SMTP_SSL_VERIFY_MODE` | | Set to `none` to accept a self-signed certificate. |

See the [email guide](email.md).

### Attachments (optional)

| Variable | Default | What it does |
|---|---|---|
| `MAX_ATTACHMENT_SIZE` | No limit | The largest file anyone can attach, in bytes or with a unit: `314KB`, `25MB`, `1.5GB`. `0` means no limit. |

See [Attachment size](self-hosting.md#attachment-size-optional).

### Error reporting (optional)

| Variable | Default | What it does |
|---|---|---|
| `SENTRY_DSN` | | Sends errors to Sentry. |
| `SKIP_TELEMETRY` | | Set to `true` to turn Sentry off completely. |
| `RAILS_LOG_LEVEL` | `info` | How much Campfire logs: `debug`, `info`, `warn`, `error` or `fatal`. |

### Performance (optional)

The defaults fit the CPUs the container can use, so most installs never need these.

| Variable | Default | What it does |
|---|---|---|
| `WEB_CONCURRENCY` | Two thirds of the CPUs, rounded up | How many web server processes Campfire runs. |
| `JOB_CONCURRENCY` | Half the CPUs, rounded up | How many processes run background jobs, apart from the one for video transcoding. |
| `RAILS_MAX_THREADS` | `5` | How many requests each web server process handles at once. |
| `RAILS_MIN_THREADS` | Same as `RAILS_MAX_THREADS` | How many of those threads each process keeps ready. |
| `CAMPFIRE_RESPONSE_CACHE_MB` | `64` | How much memory each web server process uses to cache room, message, sidebar and search pages. `0` turns the cache off. Every request still checks who's asking and whether they're in the room. |
| `HTTP_IDLE_TIMEOUT` | `60` | Seconds an idle connection stays open. |
| `HTTP_READ_TIMEOUT` | `300` | Seconds Campfire waits for a request to arrive, including uploads. |
| `HTTP_WRITE_TIMEOUT` | `300` | Seconds Campfire spends sending a response, including downloads. |

Video transcoding gets a background job process of its own, so a long video never holds up messages and notifications. Digests and emails about missed messages wait for the other jobs, so sending them to everyone doesn't either.

With one CPU, Campfire runs a single web server process and a single background job process to save memory. A single job process, also the default with two CPUs, transcodes videos too, on a thread of its own, so other jobs don't wait for them.

The `HTTP_*` timeouts belong to [Thruster](https://github.com/basecamp/thruster), the web server in front of Campfire. Its README lists the rest of its settings.

### Redis (optional)

| Variable | Default | What it does |
|---|---|---|
| `REDIS_URL` | `redis://localhost:6379` | The Redis that live updates and background jobs use. The container runs its own Redis, so set this only to use a different one. |

### Security (optional)

| Variable | Default | What it does |
|---|---|---|
| `DISABLE_CONTENT_SECURITY_POLICY` | | Set to `true` to stop Campfire from blocking scripts that don't come from Campfire itself. Only for an install whose proxy or customization adds scripts to the page. |
| `SURFGUARD_DENIED_NETWORKS` | | Public networks that link previews, push notifications, imports and bot webhooks never connect to, such as hosts whose firewalls admit your server. List CIDR ranges separated by spaces, like `192.0.2.0/24 2001:db8::/32`, and write IPv4 ranges in IPv4 form. If your network translates IPv6 to IPv4 through a NAT64 prefix other than `64:ff9b::/96`, list the translated IPv6 ranges too. |

### Set by the image

The Docker image sets these. Leave them alone.

| Variable | What it is |
|---|---|
| `RAILS_ENV` | `production`. |
| `APP_VERSION` | The Campfire version, shown at the bottom of the sign-in page. |
| `GIT_REVISION` | The commit the image was built from. |
