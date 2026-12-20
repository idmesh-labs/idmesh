# ADR 0005: Auth methods and notifiers are plugins, in-process or out-of-process

- Status: accepted
- Date: 2026-12-20

## Context

Authentication methods (password, magic link, passkey, TOTP, SMS, LDAP, upstream
OIDC/SAML) and notification channels change often and are sometimes owned by
different teams or written in different languages.

## Decision

Define plugin contracts for auth methods and notifiers. Built-in plugins are V
code registered in a central registry and toggled by config. Third-party plugins
can run out of process over a signed HTTP contract, in any language, with their
own deployment and Dockerfile. Config controls which plugins are active.

## Consequences

- New methods do not require forking the authority.
- Out-of-process plugins are isolated but add latency and an operational unit.
- The contract must be versioned and covered by conformance tests.
- Secrets are passed via config/environment, never logged.
