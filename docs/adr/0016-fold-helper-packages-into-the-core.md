# 0016. Fold the helper packages into the core

**Status:** Accepted

## Context

The SDK had four packages: `copilotkit`, `copilotkit_flutter`, and two
helpers only `copilotkit` used. `json_utils` holds partial JSON parsing, JSON
Patch and JSON Schema helpers. `phoenix_channels_client` is a Phoenix
channels client ([ADR 0012](0012-phoenix-client-for-intelligence.md)).

All four were `publish_to: none`. pub.dev only publishes a package whose
dependencies are all on pub.dev, so publishing `copilotkit` meant publishing
both helpers first. That is two more packages to document, version and
maintain in public, uploaded in dependency order, and `json_utils` is a very
generic name to claim on pub.dev. Nobody outside the SDK uses either helper.

## Decision

Move both helpers into `copilotkit` as features that import no other feature:

- `json_utils` → `packages/copilotkit/lib/src/json/`, barrel `json.dart`.
- `phoenix_channels_client` → `packages/copilotkit/lib/src/phoenix/`, barrel
  `phoenix.dart`, with its value types and exceptions in `models/`.

Their tests move to the matching folders under `test/src/`, and their
dependencies (`collection`, `web_socket_channel`) join `copilotkit`'s.
`copilotkit` exports neither feature. The two packages are removed from the
workspace, CI and release-please.

`copilotkit` stays a package of its own, separate from `copilotkit_flutter`:
it is the pure Dart client for apps that don't use Flutter or bloc, and
`copilotkit_flutter` re-exports it, so Flutter apps install one package.

## Consequences

- Two packages to publish, `copilotkit` then `copilotkit_flutter`.
- Nothing outside the SDK can depend on the helpers. Because they import no
  other feature, either can become a package again by moving its folder
  back.
- The helpers' public classes are now internal to `copilotkit`, so they can
  change without a breaking release.
