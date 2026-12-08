# Security Policy

## Supported versions

Lumivo has not published a release yet. Until the first release, security fixes are made on the `main` branch only.

| Version | Supported |
|---|---|
| `main` (unreleased) | Yes |
| Published releases | None released yet |

This table will be updated when v0.1.0-alpha is published. Upstream Veyra releases are maintained by the Veyra project, not by Lumivo.

## Reporting a vulnerability

**Please do not report security vulnerabilities in public issues, discussions or pull requests.**

Report them privately through GitHub's private vulnerability reporting:

1. Go to the [Security tab](https://github.com/ro1h/Lumivo/security) of the repository.
2. Click **Report a vulnerability** (or open [this link](https://github.com/ro1h/Lumivo/security/advisories/new) directly).
3. Describe the issue, the affected component, steps to reproduce, and the impact you expect.

If you cannot use GitHub's reporting form, contact the maintainer via GitHub (@ro1h) and ask for a private channel; do not include vulnerability details in the first public message.

### What to include

- Lumivo version or commit hash, and whether you built from source or used a package
- Windows version and GPU
- The component involved (for example: portable updater, virtual camera, network or streaming sources, file parsing, IPC, installer)
- A minimal proof of concept or reproduction steps
- Whether the issue is already public or known to others

### What to expect

This is a small volunteer-maintained project. We aim to:

- acknowledge your report within 7 days,
- give an initial assessment within 14 days,
- keep you informed while a fix is prepared, and
- credit you in the advisory and changelog if you wish.

Please give us reasonable time to release a fix before disclosing publicly.

## Scope

In scope:

- Code in this repository, including the portable update verification, the virtual camera components, local IPC, media parsing, and network/streaming clients.
- Build and release workflows in `.github/workflows/`.

Out of scope (report to the respective vendor or project instead):

- Vulnerabilities in third-party runtimes and SDKs (NVIDIA, AMD, Intel, Microsoft, Qt, FFmpeg, chiaki-ng, Moonlight, Sunshine and others), unless Lumivo's use of them introduces the problem.
- Issues in upstream Veyra releases that do not affect Lumivo.

## Download safety

Download Lumivo only from the official [GitHub Releases page](https://github.com/ro1h/Lumivo/releases) once releases are available. Verify the SHA-256 checksum of a download against the `SHA256SUMS.txt` file attached to the same release before running it. If you find a site distributing modified Lumivo builds, please report it.
