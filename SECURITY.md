# Security policy

Fenestra runs as your user session and talks to NetworkManager, PipeWire, polkit and the lock screen (PAM), so security reports matter.

## Reporting a vulnerability

Please **don't** open a public issue for a security problem. Send a private message to the maintainer on GitHub ([@ukurnnn](https://github.com/ukurnnn)) with:

- what the problem is and where it lives (file, module, or install step);
- how to reproduce it;
- what you think the impact is.

You'll get a reply as soon as the maintainer sees the message. Fixes go to `master` first; a note is added to `CHANGELOG.md` once released.

## Supported versions

Only the latest commit on `master` is supported.
