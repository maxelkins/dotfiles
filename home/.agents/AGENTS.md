# Global agent rules

Use Conventional Commits unless the project specifies a different convention.

Never write credentials, tokens, or machine-local state into a repository.

Open every pull request with the `open-pr` skill, whatever tool creates it (`gh pr create`, a `pull_request_create` tool).

Stop a background process with the tool that started it (TaskStop) or by its exact PID, so the signal reaches only that process.

Wait for a server to be ready with `curl --retry 20 --retry-connrefused --retry-delay 1 <url>`.
