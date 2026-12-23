# Agent Guidelines

## Pull Requests

For PRs with visual or UI changes, include screenshots in both light and dark mode with before and after comparisons.

Upload screenshots with `gh` using `--attach` (supported by `gh pr create`, `gh pr edit`, and `gh pr comment`). Reference each local image path in the markdown body (for example, `![Before](./before.png)` alongside `--attach ./before.png`), and `gh` will upload the file and rewrite the link to the uploaded GitHub asset.

Never commit or add PR screenshots to the repository — save them to a temporary directory outside the repo before uploading.

## Releasing

Release from `main` with `bin/release <version>`. Then update the version and changelog on once.com: read `AGENTS.md` in the [basecamp/once.com](https://github.com/basecamp/once.com) repo before making changes there.
