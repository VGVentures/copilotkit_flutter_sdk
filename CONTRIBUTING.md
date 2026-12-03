# Contributing to the CopilotKit Flutter SDK

Thank you for your interest in contributing. This guide explains how to
report problems, how to set up the repository, and how to get a change from
your machine into `main`.

## How can I contribute?

You can report a bug, ask for a feature, improve the docs, or send a code
change. Talk to the maintainers before you start significant work on a new
or existing feature: open an issue first, so you know that the change fits
the SDK and that nobody is already working on it.

## Found a bug?

Open an [issue](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/new)
that describes what you did, what you expected, and what happened instead.
Include the Flutter version, the platform, and a log or a stack trace if you
have one. A pull request with a fix is even better.

## Missing a feature?

Open an [issue](https://github.com/VGVentures/copilotkit_flutter_sdk/issues/new)
that describes the feature and the problem it solves. If it's a feature of
another CopilotKit SDK, link to its docs.

## Contributing to documentation

The docs live in this repository, next to the code they describe:

- `README.md` gets you from a fresh clone to the demo app.
- Each package's `README.md` shows how to use that package.
- Doc comments in `lib/` are the API reference.
- `docs/ARCHITECTURE.md` describes how the SDK is built,
  `docs/CONVENTIONS.md` holds the rules for code, tests and doc comments, and
  `docs/adr/` records architecture decisions.

A docs change goes through the same pull request process as a code change.

## How do I make a code contribution?

Follow these steps to get a change from a fresh clone into a merged pull
request.

### Step 1: Clone the repository

Clone the repository and open its root folder:

```sh
git clone https://github.com/VGVentures/copilotkit_flutter_sdk.git
cd copilotkit_flutter_sdk
```

### Step 2: Prepare the development environment

Install these tools first:

- [Flutter](https://docs.flutter.dev/get-started/install) 3.47 or later.
- [Very Good CLI](https://cli.vgv.dev), to run the tests of every package.
- Node.js 20 or later, for the spell checker and the local Copilot Runtime.

Then fetch the dependencies of every package in the workspace:

```sh
flutter pub get
```

To run the example app against a local runtime, follow the quick start in
[`README.md`](README.md#quick-start).

### Step 3: Create a branch

Create a branch from `main`. Name it after the type of change and a short
description, for example `feat/tool-renderer`, `fix/stop-race` or
`docs/flutter-readme`:

```sh
git checkout -b <type>/<short-description>
```

### Step 4: Make your changes

Read [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and
[`docs/CONVENTIONS.md`](docs/CONVENTIONS.md) before you change code. The
first describes the packages and their layers, the layout of each package,
and how data flows through them. The second holds the conventions for code,
tests and doc comments. They apply to every change, whether an agent or a
person writes it. If you use a coding agent, it reads
[`AGENTS.md`](AGENTS.md), which points it to the same documents.

### Step 5: Run the checks

CI runs these checks on every pull request, and each one blocks the merge.
Run them from the repository root before you push:

1. Analyze the whole workspace:

   ```sh
   flutter analyze
   ```

2. Check the formatting:

   ```sh
   dart format --set-exit-if-changed .
   ```

3. Run every package's tests. Each package needs 100% line coverage:

   ```sh
   very_good test --coverage --min-coverage 100 --recursive
   ```

4. Check the spelling. Add project terms to
   `.github/.cspell/project_words.txt`:

   ```sh
   npx cspell --config .github/cspell.json '**/*.{md,dart,yml,yaml}'
   ```

5. If you changed code that `build_runner` generates, regenerate it in
   `packages/copilotkit` and in `example`, and commit the result:

   ```sh
   dart run build_runner build
   ```

6. If you changed doc comments or a package README, generate the docs of
   each package you touched into a temporary folder and fix every warning.
   `dart doc` exits successfully even with warnings, but CI fails unless it
   reports `Found 0 warnings and 0 errors`:

   ```sh
   dart doc --validate-links -o "$(mktemp -d)" packages/copilotkit
   dart doc --validate-links -o "$(mktemp -d)" packages/copilotkit_flutter
   ```

7. Regenerate the `api.txt` of each package whose `test/api_test.dart`
   fails, and commit it. The file lists everything the package's library
   exports, including `@internal` members, the non-public types they name
   and the pubspec's `environment` section. So an internal change, an SDK
   upgrade or a rebase onto newer code can make the test fail even when
   the public API is the same, and the diff shows reviewers what changed.
   `copilotkit_flutter` re-exports `copilotkit`, so a change to the core
   also changes `copilotkit_flutter/api.txt`:

   ```sh
   dart run api_summary --write -p packages/copilotkit
   dart run api_summary --write -p packages/copilotkit_flutter
   ```

CI also builds the example app for the web with WebAssembly.

To check the runtime contract from the command line, send a request to a
running runtime. Add `--via-client true` to send the same request through
`CopilotKitClient`:

```sh
cd packages/copilotkit
dart run tool/round_trip.dart --url http://localhost:8200/api/copilotkit
```

To check the replay, the thread routes and a reconnect against a running
runtime, run the live tests. They are skipped unless
`COPILOTKIT_LIVE_RUNTIME_URL` is set, and every run adds a thread, so point
them at a runtime without a Learning container:

```sh
cd packages/copilotkit
COPILOTKIT_LIVE_RUNTIME_URL=http://localhost:8200/api/copilotkit \
  dart run test/live_test.dart
```

#### Re-recording A2UI fixtures

The fixtures in `packages/copilotkit/test/fixtures/a2ui/<runtime version>/`
are real traffic from the Copilot Runtime and its A2UI middleware, one file
per case. `example/tool/runtime/record-a2ui.ts` records them. It needs no
model and no API key: each case runs a scripted AG-UI agent that emits the
same tool calls on every run, so the middleware's validation, retries,
statuses and activities are the runtime's own. Re-record after you bump the
runtime the example pins, or when you add a case.

The example runtime pins `@copilotkit/runtime` 1.79.0, and
`example/tool/runtime-1.91` pins 1.91.0. Record each version with its own
install:

```sh
cd example/tool/runtime
npm ci
npm run record:a2ui

cd ../runtime-1.91
npm ci
cd ../runtime
npm run record:a2ui -- --runtime-dir ../runtime-1.91
```

Pass `--case <name>` to record one case. The `item_refresh` case is the
example app's A2UI flow, with its own catalog and agent id, and goes to
`example/test/fixtures/a2ui/<runtime version>/` instead, where
`example/test/a2ui/widgets/a2ui_page_test.dart` replays it. The recorder starts the runtime
on a free local port for each case and posts the requests the Flutter
client sends. Each file starts with a `{"fixture": {...}}` header (the
runtime and middleware versions and what the case does), then the
runtime's `{"info": {...}}`, then for each request a
`{"request": {"route", "body"}}` line followed by the events it streamed.

To keep the diffs to what the runtime changed, the recorder rewrites every
UUID to `uuid-<n>`, numbered by first appearance in the file, and drops the
`timestamp` of every event. Thread, run, message and tool call ids come
from the script, so the same runtime records the same bytes. Read the diff:
a change in a recorded shape is a change the client must handle, and
`packages/copilotkit/test/fixtures_test.dart` and
`packages/copilotkit_flutter/test/a2ui_recorded_fixtures_test.dart` replay
every file.

### Step 6: Commit your changes

Stage the changes that belong together and commit them with a message in
the format described in [Commit messages](#commit-messages):

```sh
git add <files>
git commit -m "<type>(<package>): <subject>"
```

Keep each commit to one logical change.

### Step 7: Push your branch

Push the branch to the repository:

```sh
git push origin <branch-name>
```

### Step 8: Open a pull request

Open a pull request against `main`:

1. Give it a title in the commit message format. A CI check rejects titles
   that don't follow it.
2. In the description, explain what changed and why, link the issue it
   fixes, and list anything you want the reviewer to look at.
3. Wait for a maintainer to review it, and push changes for their comments.

Ship multi-step work as a stack of small pull requests with
[`gh stack`](https://github.com/github/gh-stack), one pull request per step.
Each pull request is reviewed on its own and builds on the one below it.

## Commit messages

Commits and pull request titles follow
[Conventional Commits](https://www.conventionalcommits.org):

```text
<type>(<package>): <subject>
```

For example:

```text
fix(copilotkit): keep the partial reply when a run is stopped
```

The scope is the package the change is in: `copilotkit`,
`copilotkit_flutter` or `example`.
Leave it out when a change spans the repository.

### Types

Use one of these types:

- **feat:** A new feature.
- **fix:** A bug fix.
- **docs:** A change to the documentation only.
- **style:** A change that doesn't affect the meaning of the code, such as
  formatting.
- **refactor:** A code change that neither fixes a bug nor adds a feature.
- **perf:** A code change that improves performance.
- **test:** New tests, or fixes to existing tests.
- **chore:** A change to the build, the CI, or the tooling.

### Breaking changes

If your change can break code that works today, add `!` after the type and
scope:

```text
refactor(copilotkit)!: replace RunErrorEvent with a core RunError
```

Put the same `!` in the pull request title.

## Releases

Each package (`copilotkit` and `copilotkit_flutter`) has its own version,
changelog and tags.
[release-please](https://github.com/googleapis/release-please) reads the
Conventional Commits merged to `main` and keeps one release pull request
open per package that has releasable changes. Nobody edits versions or
changelogs by hand. The one exception is the `0.1.0` entry of each
changelog, written by hand for the first release and tagged by hand, so
release-please starts from those tags.

- **A release pull request** bumps the package's version in its
  `pubspec.yaml` and adds the new entries to its `CHANGELOG.md`. It
  updates itself as more commits land on `main`.
- **Merging it is the approval.** A maintainer reviews the version and the
  changelog and merges it. release-please then tags the merge commit as
  `<package>-v<version>`, for example `copilotkit-v0.1.1`, and creates a
  GitHub release. release-please never merges its own pull requests.
- **Publishing is not wired up yet.** The packages are `publish_to: none`,
  and nothing is published to pub.dev. The first release is uploaded by
  hand. After it, a tag will publish its package (#241).

### Versions

While a package is at 0.x, a minor release may break its API:

- A commit with `!` (see [Breaking changes](#breaking-changes)) bumps the
  minor version: `0.1.3` becomes `0.2.0`.
- `feat`, `fix` and `perf` commits bump the patch version: `0.1.0`
  becomes `0.1.1`.
- Other types (`docs`, `refactor`, `test`, `chore`, …) don't start a
  release on their own.

A commit belongs to each package whose folder it changes, so give it the
scope of that package.

`copilotkit_flutter` depends on `copilotkit: ^0.1.0`. A patch release keeps
that constraint valid. After a breaking release, for example `copilotkit`
0.2.0, `pub get` fails in CI on the release pull request. Raise the
dependent's constraint (`copilotkit: ^0.2.0` in `copilotkit_flutter`) in a
commit on that pull request.
Give the commit the dependent's scope so it queues a release of the
dependent too.

### The release token

Tags and pull requests created with the default `GITHUB_TOKEN` don't
start other workflows, so CI wouldn't run on release pull requests. The
`release` workflow uses the `RELEASE_PLEASE_TOKEN` secret instead. Until
the secret is set, the workflow skips release-please and leaves a warning
on the run. The secret is a fine-grained personal access token that a
maintainer creates:

- **Repository access:** only this repository.
- **Permissions:** read and write on contents, pull requests and issues
  (for the release labels).
- **Expiration:** at most a year. Before it expires, create a new token
  and replace the secret.

## Need help?

Open an [issue](https://github.com/VGVentures/copilotkit_flutter_sdk/issues)
with your question, or ask the maintainers in your pull request.
