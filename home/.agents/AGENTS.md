# Global agent rules

Use Conventional Commits unless the project specifies a different convention.

Never write credentials, tokens, or machine-local state into a repository.

Open every pull request with the `open-pr` skill, whatever tool creates it (`gh pr create`, a `pull_request_create` tool).

Remove each throwaway worktree you create, such as the `ui-screenshots` skill's `ui-before`, with `git worktree remove` as soon as you are done with it.
