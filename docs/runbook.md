## Runbook

Fixes for problems that can show up on a running Campfire. Each one says what you'll see, why it happens, and what to run.

### Messages show "Failed to load message content"

**What you'll see:** some older messages with mentions or attachments show "Failed to load message content" instead of their text. The logs have a line like `Exception while rendering message Message#1878, failed with: RuntimeError Unsupported serialization format`.

**Why:** older versions of Campfire signed the links to mentions and attachments inside messages in a format that Campfire no longer reads. Messages written by those versions still have them.

**Fix:** run this once inside the running container:

```sh
docker exec campfire script/admin/resign-marshal-signed-attachments
```

It signs those links again in the current format and prints each message it fixes. Messages that are already fine are left alone, so it's safe to run more than once.

### Pictures or custom emoji show as broken images

**What you'll see:** some resized pictures don't show: a custom emoji, an avatar, or a thumbnail in a room appears as a broken image.

**Why:** Campfire serves a resized picture only once it's been made, which normally happens in a background job right after the upload. If that job never ran, for example because background jobs weren't running at the time, the resized version is missing.

**Fix:** run this inside the running container:

```sh
docker exec campfire script/admin/generate-missing-variants
```

It makes every missing resized picture and prints each one. Pictures over the 250 megapixel limit are skipped, since decoding them costs too much. Anything it can't resize is listed with the reason and skipped.

### Avatars and logos that are too large

**When to run it:** once, after upgrading from a version of Campfire that didn't limit avatar and logo sizes. Nothing looks wrong, but showing a picture over 250 megapixels takes a lot of memory and CPU, however small the file is. Avatars and logos are now checked against that limit when they're uploaded. Ones uploaded before the check weren't.

**Fix:** run this inside the running container:

```sh
docker exec campfire script/admin/prune-oversized-images
```

It removes every avatar and logo over the limit and prints each one. People whose avatar is removed show their initials, and an account whose logo is removed shows the stock icon, until someone uploads a new one.
