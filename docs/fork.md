# Pilot West fork

This is Pilot West Studios' fork of [basecamp/once-campfire](https://github.com/basecamp/once-campfire). It runs at https://campfire.pilotweststudios.com on chum-bucket, our home server. These notes record what was costly to work out, so it doesn't have to be worked out again.

## Shipping

`bin/ship` builds the current commit on chum-bucket through the `chum-bucket` Docker context, asks for confirmation and then runs the server's deploy script. The script backs up the database and uploads, swaps the container, health-checks `/up` and rolls back on its own if the check fails. chum-bucket never talks to GitHub: images are built from this laptop's checkout, and the script tags them `campfire-pws:<short sha>`.

- There is no staging, so every ship goes straight to production.
- The script refuses to run with uncommitted changes, so stash any work in progress before shipping (`git stash -u`, ship, `git stash pop`).
- SSH as `chumbucket@chum-bucket`. A bare `ssh chum-bucket` logs in with the laptop's username, and the server rejects it.
- To revert by hand, run `ssh chumbucket@chum-bucket ~/services/campfire/bin/rollback`.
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

## Styling without editing upstream CSS

The layout links every stylesheet, in alphabetical order. The fork's styles live in two new files: `workspace.css` (the left sidebar and its layout), which loads last and overrides upstream's layout, and `reactions.css`. Prefer adding overrides there to editing upstream's stylesheets, since that keeps merges simple.

The layout links stylesheets through `StylesheetsHelper#app_stylesheet_paths` rather than `:all`. This leaves out stylesheets that engines keep for their own pages, such as that of Mailbin, the development mail viewer, which otherwise restyles `body` and every `.btn` in development. If the local preview ever shows blank white buttons or stray padding that production doesn't have, look for another engine stylesheet leaking in this way.

## Merging from upstream

`git fetch upstream && git merge upstream/main`. The fork changes these upstream files, which is where conflicts will appear:

- Sidebar: `app/views/users/sidebars/show.html.erb` and the row partials in `app/views/users/sidebars/rooms/`.
- Reactions: `app/views/messages/_actions.html.erb` (the quick reactions moved into the picker), `app/views/messages/boosts/_boosts.html.erb`, `app/controllers/messages/boosts_controller.rb` and its bot subclass, `app/helpers/emoji_helper.rb`, `app/models/message.rb` (one `include`) and `config/routes.rb` (one line).
- `app/views/layouts/application.html.erb` (the stylesheet tag) and `MessagesHelper` (the actions cache key).
- The fork deleted `messages/boosts/_boost.html.erb` and `boost_delete_controller.js`. If upstream changes them, port the change to the reaction partials instead.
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
