# CopilotKit Flutter SDK

[![Very Good Ventures][logo_black]][very_good_ventures_link_light]
[![Very Good Ventures][logo_white]][very_good_ventures_link_dark]

Developed with 💙 by [Very Good Ventures][very_good_ventures_link] 🦄

[![ci][ci_badge]][ci_link]
[![coverage][coverage_badge]][ci_link]
[![pub package][pub_badge]][pub_link]
[![License: MIT][license_badge]][license_link]
[![style: very good analysis][very_good_analysis_badge]][very_good_analysis_link]

---

This repository holds the Flutter SDK for [CopilotKit](https://copilotkit.ai),
a port of the CopilotKit React Native SDK. A Flutter app uses it to chat with an
agent on a Copilot Runtime over AG-UI: replies stream in, the agent calls tools
that run in the app and render Flutter widgets in the chat, and it answers from
data the app shares with it.

<!-- prettier-ignore -->
> [!WARNING]
> This is a **beta** version of the official CopilotKit Flutter SDK. The API may
> change between releases, and it is not yet recommended for production use.
> Please [open an issue](https://github.com/VGVentures/copilotkit_flutter_sdk/issues)
> if you run into a problem.

## Install from pub.dev

To use the SDK in your app, add the Flutter package:

```sh
flutter pub add copilotkit_flutter
```

For Dart without Flutter, add the core instead:

```sh
dart pub add copilotkit
```

| Package | What it is |
| --- | --- |
| [`copilotkit_flutter`](https://pub.dev/packages/copilotkit_flutter) | Flutter widgets and blocs. Re-exports the core. |
| [`copilotkit`](https://pub.dev/packages/copilotkit) | Pure Dart core: the client, agents, tools and the AG-UI transport. |

The rest of this README gets you from a fresh clone to the demo app running on
a simulator, emulator, or device.

## Prerequisites

Install these tools before you start. Flutter itself is pinned by `.fvmrc`, so
you install it through FVM.

- [FVM](https://fvm.app) (Flutter Version Management).
- Xcode for iOS, Android Studio (Android SDK) for Android, or both.
- Node.js 20 or later, for the local Copilot Runtime.
- An API key for a supported model provider: OpenAI (the default), Google
  Gemini, Anthropic, or MiniMax.

## Quick start

Follow these steps from the repository root. The runtime and the app run in two
separate terminals.

1. Install the pinned Flutter version and fetch the dependencies of every
   package:

   ```sh
   fvm install
   fvm flutter pub get
   ```

2. In a first terminal, export your model key and start the local runtime:

   ```sh
   export OPENAI_API_KEY=<your key>
   ./example/tool/start_runtime.sh
   ```

   To use Gemini instead, export `GOOGLE_API_KEY` and pick a Google model:

   ```sh
   export GOOGLE_API_KEY=<your key>
   COPILOTKIT_MODEL=google:gemini-3.8-flash ./example/tool/start_runtime.sh
   ```

   The first run installs the runtime's Node dependencies. The script then
   prints the runtime URLs, including one with your LAN address.

3. In a second terminal, run the example app with the URL that matches your
   target:

   ```sh
   cd example
   fvm flutter run --dart-define=RUNTIME_URL=http://localhost:8200/api/copilotkit
   ```

   | Target | Runtime URL |
   | --- | --- |
   | iOS simulator | `http://localhost:8200/api/copilotkit` |
   | Android emulator | `http://10.0.2.2:8200/api/copilotkit` |
   | Physical device on the same network | The LAN URL printed in step 2 |

<!-- prettier-ignore -->
> [!IMPORTANT]
> The key lives only in your shell or in the git-ignored `example/tool/.env`.
> Never commit it, and never put it in any other file inside this repository.

If you run the app without `RUNTIME_URL`, it shows a setup screen with the
command to use instead of the chat. For runtime options, such as the port and
the model, see [`example/README.md`](example/README.md).

## Try the demo

The example app ships with placeholder demo content so you can check the full
flow before the real demo scenario exists. It lives in
`example/lib/demo/widgets/weather_demo.dart` and will be replaced.

<!-- prettier-ignore -->
> [!NOTE]
> The weather tool and the demo user are placeholders. The forecast is fake,
> works offline, and is the same every time for a given city.

Send these prompts to see each part of the SDK:

- **Streaming reply:** "Tell me a fun fact about Flutter." The answer streams in
  word by word and renders as markdown.
- **Frontend tool with generative UI:** "What's the weather in Lima?" The agent
  calls the `showWeather` tool, which runs in the app, and a weather card
  appears in the chat while it runs.
- **Human in the loop:** "Delete my draft files." The agent calls the
  `confirmAction` tool and an approval card with **Approve** and **Reject**
  appears; the agent continues with your answer.
- **App context:** "Where do I live?" The agent answers from the current user
  that the app shares as context (Ada, from Lima).
- **Stop:** Tap the stop button while a reply streams. The partial reply stays,
  and you can send the next message.

For the full list of checks, see the
[manual test checklist](example/README.md#manual-test-checklist). If messages
fail, see [Troubleshooting](example/README.md#troubleshooting).

## Web

The SDK runs on Flutter web, including WebAssembly builds. A browser calls the
runtime across origins, so the runtime must answer CORS preflight requests; see
[Web and CORS](packages/copilotkit/README.md#web-and-cors) for the headers it
needs, and [`example/README.md`](example/README.md#run-on-the-web) to run the
example app in Chrome.

## Repository layout

The repository is a Dart pub workspace with three packages.

| Path | What it is |
| --- | --- |
| `packages/copilotkit` | Pure Dart core: `CopilotKitClient` (agents, frontend and human-in-the-loop tools, context and runs), `CopilotAgent` (one conversation, with its `CopilotAgentState` as `state` and `stream`), and the AG-UI transport. No Flutter or bloc dependency. |
| `packages/copilotkit_flutter` | Flutter layer: `CopilotKit`, `CopilotAgentScope`, `AgentStateBuilder`, `CopilotTool`, `CopilotHumanInTheLoop`, `ToolRenderer`, `ToolCallWidget`, `CopilotContext`, `CopilotChatProvider` and `CopilotChatBloc`. Re-exports the core. |
| `example` | Demo app, plus the local runtime in `example/tool/`. |

## Development

To set up the repository, run the checks CI runs, and open a pull request,
see [`CONTRIBUTING.md`](CONTRIBUTING.md). The architecture is in
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), and the project conventions
are in [`docs/CONVENTIONS.md`](docs/CONVENTIONS.md).

## Security and conduct

To report a vulnerability, follow [`SECURITY.md`](SECURITY.md). Everyone taking
part in this project is expected to follow the
[Code of Conduct](CODE_OF_CONDUCT.md).

## License

Released under the [MIT License](LICENSE).

[ci_badge]: https://github.com/VGVentures/copilotkit_flutter_sdk/actions/workflows/main.yaml/badge.svg
[ci_link]: https://github.com/VGVentures/copilotkit_flutter_sdk/actions/workflows/main.yaml
[coverage_badge]: https://raw.githubusercontent.com/VGVentures/copilotkit_flutter_sdk/main/coverage_badge.svg
[license_badge]: https://img.shields.io/badge/license-MIT-blue.svg
[license_link]: https://opensource.org/licenses/MIT
[logo_black]: https://raw.githubusercontent.com/VGVentures/very_good_brand/main/styles/README/vgv_logo_black.png#gh-light-mode-only
[logo_white]: https://raw.githubusercontent.com/VGVentures/very_good_brand/main/styles/README/vgv_logo_white.png#gh-dark-mode-only
[pub_badge]: https://img.shields.io/pub/v/copilotkit_flutter.svg
[pub_link]: https://pub.dev/packages/copilotkit_flutter
[very_good_analysis_badge]: https://img.shields.io/badge/style-very_good_analysis-B22C89.svg
[very_good_analysis_link]: https://pub.dev/packages/very_good_analysis
[very_good_ventures_link]: https://verygood.ventures
[very_good_ventures_link_dark]: https://verygood.ventures#gh-dark-mode-only
[very_good_ventures_link_light]: https://verygood.ventures#gh-light-mode-only
