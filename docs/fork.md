# Pilot West fork

This is Pilot West Studios' fork of [basecamp/once-campfire](https://github.com/basecamp/once-campfire). It runs at https://campfire.pilotweststudios.com on chum-bucket, our home server. These notes record what was costly to work out, so it doesn't have to be worked out again.

## Shipping

`bin/ship` builds the current commit on chum-bucket through the `chum-bucket` Docker context, asks for confirmation and then runs the server's deploy script. The script backs up the database and uploads, swaps the container, health-checks `/up` and rolls back on its own if the check fails. chum-bucket never talks to GitHub: images are built from this laptop's checkout, and the script tags them `campfire-pws:<short sha>`.

- There is no staging, so every ship goes straight to production.
- The script refuses to run with uncommitted changes, so stash any work in progress before shipping (`git stash -u`, ship, `git stash pop`).
- SSH as `chumbucket@chum-bucket`. A bare `ssh chum-bucket` logs in with the laptop's username, and the server rejects it.
- To revert by hand, run `ssh chumbucket@chum-bucket '~/services/campfire/bin/rollback'`.
- Migrations run when the container boots, and rolling back the image does not undo them. Every migration must work with the previous release's code: add tables or nullable columns, and never rename or drop a column in the same release as the code that stops using it.
- Server-side configuration (compose, backups, the tunnel, secrets) is managed from the chum-bucket session, not from this repo.

## Caching shapes every UI change

Campfire caches aggressively, and its caches are shared between users. This matters more than anything else when changing the UI.

- Message HTML is fragment-cached once for everyone, and authenticated pages also go through a response cache (see the README). Anything rendered inside a message is therefore the same for every viewer.
- The sidebar is a permanent Turbo frame that survives page visits, and its rows are cached per membership.

So nothing that depends on who is looking, or which room is open, can be rendered on the server inside those areas. Render the facts that are the same for everyone into data attributes, and let a Stimulus controller decide the rest in the browser with `Current.user.id` and `Current.room.id`, which come from meta tags. The reactions controller works this way: each pill lists its booster ids, and the controller marks the current user's pills. The active-room controller does the same for the highlighted sidebar row.

Two consequences follow:

- Forms inside cached fragments can't carry a per-session CSRF token. Campfire relies on header-only forgery protection (`Sec-Fetch-Site` and `Origin`) instead, which is why the reaction and picker forms are plain `<form>` tags with no `authenticity_token`. Using `form_with` there would put one session's token into everyone's cache, and `fragment_cache_test.rb` checks that it isn't called.
- When the markup of a cached partial changes, its template digest changes and the cache is busted automatically. The message actions cache is the exception: it has a hand-bumped key in `MessagesHelper#cache_message_actions` (`message-actions-v2`), so bump that key whenever `_actions.html.erb` or `_reaction_picker.html.erb` changes.

## Reactions are boosts

Slack-style reactions reuse upstream's `boosts` table without a schema change. `Message::Reactions` groups a message's boosts by content into reactions, counts distinct boosters and toggles a user's boost. `Messages::BoostTogglesController` serves the pills and the picker. Any change to a message's boosts, including those made by bots through the API, re-renders and broadcasts that message's whole reactions container, because one boost can change a count or remove a pill. The emoji offered in the picker are `EmojiHelper::REACTIONS`.

## Notifications skip only the device that has the room open

Upstream sends no push to anyone who has the room open on any device, so a room left open on a laptop kept a phone quiet. Here, as in Slack, a new message still pushes to every one of a member's devices except the one showing the room. Whether the room turns unread still goes by the member, as upstream does it.

A page joins a room's `PresenceChannel` with the endpoint of its browser's push subscription, which names the device. The channel records it in `push_subscription_presences` and refreshes it alongside the membership's presence. Like a membership, a presence counts the pages showing the room, each page once, so closing one of two tabs, or leaving a room as it's opened again, doesn't wake the laptop about a room it shows. `Room::MessagePusher` skips the subscriptions recorded for the room within the last minute. Pages report going hidden at once rather than after five seconds, because a phone suspends an app it has put away within moments. A page that turned notifications on after it opened the room doesn't know its endpoint yet, so its device is notified about that room until the next page visit.

## Sending survives a deploy

Each deploy leaves a few seconds in which the app isn't answering, and the proxy in front of it answers 502 instead. So the composer doesn't give up on the first failure. `models/message_delivery.js` sends a message again while there's no answer, or a 502, 503 or 504, and waits longer each time, for about a minute in all. Text messages go out one after another, so a message held up this way still comes before the ones written after it. If the server gives any other answer, such as a refusal or the sign-in page, or the minute runs out, the message is marked failed with a "Not sent. Try again" button.

Every try carries the same `client_message_id`, and `MessagesController#create` answers a repeat from the same person in the same room with the message already posted. It doesn't post or broadcast it again, because the first try may have arrived with only its answer lost.

The composer posts with `fetch` and renders the Turbo Stream answer itself, rather than letting Turbo submit the form. A form inside the composer's Turbo frame would put "Content missing" in place of the composer whenever the answer was the proxy's error page. For the same reason, the notice of a deleted room is a stream that replaces the composer.

Pictures in messages get the same treatment. Browsers keep a thumbnail's redirect for a day, so a thumbnail that fails during a deploy would otherwise stay broken in that browser until a hard reload. `image_retry_controller.js` watches the message area for pictures that fail to load and asks for each one again, up to three times, adding `?retry=<n>` to the address so the browser doesn't reuse its stored failure.

## Background jobs fail silently

Push notifications for new messages, live unread dots, bot webhooks, password reset emails, deleting a room's messages and removing a banned user's content all run as Resque jobs, in the `workers` process of the container. A job a worker can't decode is lost without a trace: the worker dies while taking it off the queue, resque-pool starts another, and nothing lands in the failed queue or the stats. Only the worker's log shows "Failed to start worker". A lost job isn't tried again once the workers are fixed.

That happened from the first deploy after 2 December 2026, when an upstream dependency bump brought `json` 3.2.0. `multi_json` 1.17.0, which Resque decodes jobs with, called `JSON.parse` in a way `json` 3 refuses, so every job was dropped. The "Send test" button on the push subscriptions page kept working throughout, because it sends without a job, which made it look like a phone problem. `test/jobs/resque_payload_test.rb` decodes a job the way a worker does, so a gem bump that breaks this fails the tests. When anything that runs as a job stops happening, look at the workers' log first.

## Guests

Clients join as guests through a closed room's guest invite link (`/invite/<code>`), which anyone who can administer the room turns on, replaces or turns off from the room's settings. A guest belongs only to the rooms they're given. They aren't added to open rooms, either when they sign up or when a room is later opened to everyone. They see, mention and message only the people they share a room with, and they can't create rooms, open room or account settings, or see the account join link. Staff see guests like anyone else and can message them directly. To give an existing guest another room, add them in that room's member list, where they carry a "Guest" label. Making a guest a member adds them to the open rooms.

Guest is a fourth value of upstream's `role` enum, so it needed no migration. The invite code is a nullable `rooms.guest_join_code` column. The rule to keep in mind is that anything listing or looking up people for the current user must go through `User#reachable_users`, which returns everyone for staff and only roommates for guests. The sidebar, autocomplete, profiles and direct messages already use it, so a new feature that lists people needs it too. Pages that list the whole account use `ensure_not_guest`. `test/controllers/guest_access_test.rb` covers what a guest can reach, and it's the place to add a case for any new page that shows people.

One Rails behaviour cost time here: Rails keeps only one commit callback per method name, so `after_update_commit :some_method` silently replaces an `after_create_commit :some_method` declared elsewhere. `User::Guest` uses a lambda for this reason.

## Buttons say what they do

Every button and link that acts as a button shows a text label beside its icon. Upstream leaned on icon-only controls with the label hidden for screen readers, and many of those icons (copy, regenerate, the crown for admin, a bot next to a plus) left people guessing. We only leave an icon on its own when it is close to universal, and Adam approves each one. Ask before adding a new one.

The approved icon-only controls are the composer's send, search, attach and formatting buttons, the search page's submit arrow, back arrows, close and clear buttons (✕), the + buttons beside the sidebar headings, the mobile menu button, the message options (…) and add-reaction buttons, and the room settings (…) button in the room header. Avatars that link to a profile aren't icons, so they need no label either.

The markup follows from this. Write the label as a plain `<span>` after the icon, and mark the icon `aria-hidden`. A `<span class="for-screen-reader">` inside a `.btn` is what turns it into a round icon-only button (`buttons.css`), so use it only for the approved exceptions above. If the full description is too long to show, show a short label and put the long one in `title`, as the notification button does.

Buttons are compact with a mouse or trackpad (about 32px tall with 14px text) and keep upstream's larger touch targets on touch screens. `workspace.css` sets this under `@media (pointer: fine)`. Don't add `txt-large` to a button to make a form's main action stand out: `btn--reversed` already does that.

## Styling without editing upstream CSS

The layout links every stylesheet, in alphabetical order. The fork's styles live in two new files: `workspace.css` (the left sidebar and its layout), which loads last and overrides upstream's layout, and `reactions.css`. Prefer adding overrides there to editing upstream's stylesheets, since that keeps merges simple.

The layout links stylesheets through `StylesheetsHelper#app_stylesheet_paths` rather than `:all`. This leaves out stylesheets that engines keep for their own pages, such as that of Mailbin, the development mail viewer, which otherwise restyles `body` and every `.btn` in development. If the local preview ever shows blank white buttons or stray padding that production doesn't have, look for another engine stylesheet leaking in this way.

## Merging from upstream

`git fetch upstream && git merge upstream/main`. The fork changes these upstream files, which is where conflicts will appear:

- Sidebar: `app/views/users/sidebars/show.html.erb` and the row partials in `app/views/users/sidebars/rooms/`.
- Reactions: `app/views/messages/_actions.html.erb` (the quick reactions moved into the picker), `app/views/messages/boosts/_boosts.html.erb`, `app/controllers/messages/boosts_controller.rb` and its bot subclass, `app/helpers/emoji_helper.rb`, `app/models/message.rb` (one `include`) and `config/routes.rb` (one line).
- Guests: `app/models/user.rb`, `user/role.rb`, `rooms/open.rb` and `rooms/closed.rb`; the accounts, rooms, directs, autocomplete, sidebar and users controllers; `users/new.html.erb` (the form's URL); the account page and its user row; the closed room's settings and user row; and the room nav and welcome invitation partials.
- Notifications per device: `Room::MessagePusher#relevant_subscriptions`, `PresenceChannel`, `presence_controller.js` (it sends the push endpoint and reports going hidden at once), and their tests `room/push_test.rb` (which replaced "does not notify for connected rooms") and `presence_channel_test.rb`.
- Sending: `composer_controller.js` (it posts with `fetch` and no longer handles `turbo:submit-end`), `file_uploader.js`, `client_message.js` and `messages_controller.js` (the retry button), `RoomsHelper#composer_data_actions`, `MessagesController#create`, and `messages/room_not_found`, which is now a Turbo Stream.
- `app/views/layouts/application.html.erb` (the stylesheet tag) and `MessagesHelper` (the actions cache key).
- The fork deleted `messages/boosts/_boost.html.erb` and `boost_delete_controller.js`. If upstream changes them, port the change to the reaction partials instead.
- Button labels: most views and button helpers now show a visible label (see "Buttons say what they do"), so upstream edits to a button's markup will conflict. Keep the label when resolving.
- The fork removed the translate (🌐) button, `TranslationsHelper` and its CSS. If upstream adds a `translation_button` call, drop it.
- Tests that select on sidebar or boost markup, and the system test helper.

`git diff --stat upstream/main...main` lists the full set.

## Local development on the Mac

`bin/setup` would install mise. On this laptop we use RVM instead, so set up by hand:

1. `rvm install 4.0.10 --autolibs=read-only`. Without `read-only`, RVM upgrades Homebrew packages and has broken ffmpeg before.
2. `bundle config set --local build.openssl "--with-openssl-dir=$(brew --prefix openssl@3)"`, then `bundle install`. The `openssl` gem won't compile against RVM's Ruby without that flag. The setting lives in the git-ignored `.bundle/config`, so a fresh clone needs it again.
3. Install libvips with `brew install vips`. Rails won't boot without it, because `config/initializers/vips.rb` locks libvips down at startup. Afterwards, check that `ffmpeg -version` still runs.
4. Redis must be running on port 6379 (a Homebrew Redis works), then `bin/rails db:prepare` and `bin/dev`.

The database starts empty, and the first visit runs the setup wizard.

For system tests, Homebrew's `chromedriver` falls behind the Chrome for Testing build that Selenium downloads, and the tests then fail to start with a version mismatch. Either run `brew upgrade chromedriver`, or put Selenium's cached driver first on the `PATH` for the run. Under full parallelism some sign-ins time out, and `PARALLEL_WORKERS=3 bin/rails test:system` runs cleanly.
