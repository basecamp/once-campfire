## Email

Campfire works fine without email. Setting it up adds one thing: people who forget their password can reset it themselves, from a "Forgot your password?" link on the sign-in page.

### Without email

When email isn't set up, Campfire doesn't send anything, the "Forgot your password?" link doesn't appear, and the password reset pages aren't available.

Someone who forgets their password can still get back in with help from an administrator.
The sign-in page shows the first administrator's email address, so people know who to ask.

- **A sign-in link.** The administrator opens that person's profile in Campfire, copies the sign-in link shown there, and sends it to them however they like. Opening the link signs them in. It works for 4 hours, and they stay signed in on that device, but their password doesn't change.
- **A new password.** Whoever runs the server can set a new password from the command line and tell the person what it is:

  ```sh
  docker exec campfire script/admin/reset-password person@example.com "a new password"
  ```

  (If you're using Docker Compose, replace `docker exec campfire` with `docker compose exec web`)

### With ONCE

If you run Campfire with [ONCE](https://github.com/basecamp/once), select Campfire on the dashboard, press `s` to open the settings menu, choose Email, and fill in your email provider's SMTP details.
ONCE passes them to Campfire, along with its public address for the links in emails, and restarts it. There's nothing else to set up.
Fill in the from address too: Campfire keeps email off without one.

To turn email off again, clear those settings.

### With Docker

If you run the Docker image yourself (see the [self-hosting guide](self-hosting.md)), configure email with these environment variables.
Any email provider that offers SMTP works, such as Postmark, Amazon SES, Mailgun, or your own mail server.

Email turns on when all three of these are set:

- `SMTP_ADDRESS` - the address of the SMTP server, like `smtp.postmarkapp.com`.
- `MAILER_FROM_ADDRESS` - who the emails come from, like `Campfire <campfire@chat.example.com>`. Most providers only send from addresses or domains you've verified with them.
- `BASE_URL` - Campfire's public address, starting with `http://` or `https://`, like `http://chat.example.com` or `https://chat.example.com`. It's used for the links in emails. If you've set `TLS_DOMAIN`, you can leave this out and Campfire uses `https://` with that domain, or the first one if you've listed several.

If any of them is missing, email stays off. Campfire never builds links from the address a request says it came to, because anyone can fake that and have a password reset link sent pointing at their own site.

You'll usually also need:

- `SMTP_PORT` - the port to connect to. Defaults to `587`.
- `SMTP_USERNAME`/`SMTP_PASSWORD` - the credentials for the SMTP server. Leave them out for a server that doesn't ask for a login, like a relay on your own network.

Less commonly, you might also need some of these:

- `SMTP_ENABLED` - set to `false` to turn email off while keeping the rest of the settings. Email stays on when it's unset.
- `SMTP_TLS` - set to `true` for servers that only accept implicit TLS, usually on port `465`. Leave it unset otherwise: Campfire upgrades the connection with STARTTLS whenever the server offers it.
- `SMTP_DOMAIN` - the domain Campfire announces itself as when it connects (the HELO domain).
- `SMTP_AUTHENTICATION` - the authentication method, if your server needs something other than `plain`, like `login` or `cram_md5`.
- `SMTP_SSL_VERIFY_MODE` - set to `none` to accept a self-signed certificate.

For example:

```sh
docker run \
  --env SMTP_ADDRESS=smtp.postmarkapp.com \
  --env SMTP_USERNAME=$YOUR_SMTP_USERNAME \
  --env SMTP_PASSWORD=$YOUR_SMTP_PASSWORD \
  --env MAILER_FROM_ADDRESS="Campfire <campfire@chat.example.com>" \
  --env TLS_DOMAIN=chat.example.com \
  ...
```

### Checking that it works

Sign out, click "Forgot your password?" on the sign-in page, and enter your email address.
If the link isn't there, email is off. Campfire logs why when it starts, like `Email is off because these aren't set: MAILER_FROM_ADDRESS`.
The email should arrive within a minute. Its link works for 15 minutes, and only once.

If nothing arrives, check Campfire's logs (`docker logs campfire`) for errors from the SMTP server.
Wrong credentials and an unverified `MAILER_FROM_ADDRESS` are the most common causes.

For security, the "Forgot your password?" page responds the same way whether or not an account exists for the address you enter, so a typo looks like success.
Double check the address if nothing arrives.

### In development

Email is off in development by default, like in production without SMTP. Turn it on or off with:

```sh
bin/rails dev:email
```

When it's on, Campfire catches emails instead of sending them. Open http://localhost:3000/mailbin to read them and follow their links.

To see what an email looks like without sending one, open http://localhost:3000/rails/mailers.
