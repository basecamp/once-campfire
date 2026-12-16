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
