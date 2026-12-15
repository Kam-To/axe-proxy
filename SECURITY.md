# Security

## Reporting a problem

Use **Security → Report a vulnerability** on GitHub if private reporting is available. If the button is missing, open an issue asking for a private contact channel and omit the details. Keep reproduction steps and sensitive data out of public issues until the maintainer responds.

Include the proxy, AXe, Xcode and macOS versions and a minimal reproduction with synthetic data. Redact device identifiers, home directories, app contents and credentials. Screenshots and accessibility trees can reveal private information.

## Local trust boundary

- The proxy creates same-user Unix sockets in an owner-only directory under `/private/tmp` and checks the peer UID on both ends. It opens no TCP listener. Processes running under your account share access to the worker.
- Only use trusted executables and installation directories. The installer checks a pinned upstream archive. An explicit `AXE_PROXY_AXE` or an executable found on PATH is your choice of code to run.
- The worker keeps per-session counters in memory. UI text and command arguments still pass through the caller, worker and AXe. Avoid secrets in command lines, shell history and MCP logs.
- A timed-out input may already have reached the simulator. Inspect the current UI before retrying. Use `proxy stop` to close active sessions when you finish.
