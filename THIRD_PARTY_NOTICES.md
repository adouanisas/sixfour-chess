# SixFour component inventory

[The CycloneDX 1.5 inventory](sbom.cdx.json) covers the app, its generated
chess resources, remote analysis services and the direct Bundler dependency.
It is a release inventory, not a full build environment or license audit.

## In the iOS app

The Swift engine and guided review are implemented in the repository. The
[Xcode project](SixFourChess/SixFourChess.xcodeproj/project.pbxproj) declares
no external package product or third-party framework. Core ML, Accelerate,
SQLite and the UI and audio APIs are supplied by the platform.

- [Asset provenance](ASSET_PROVENANCE.md) records the project's MIT declarations
  for the compiled NNUE model, Polyglot opening book, icons and logo. The SBOM
  hashes each model file and the book relative to the app's Resources folder.
  Xcode compiles the artwork catalog separately.
- [BoardEncoder](SixFourChess/SixFourChess/Sources/AI/RAG/BoardEncoder.swift)
  implements Polyglot hashing. The source identifies the 781 constants as
  specification values. Their original import history is not documented here.
- The model package and compiled copy in SixFourChess/scripts/output are
  generation artifacts. Only the Resources copy is needed in the app.

## External services

[Master mode](SixFourChess/SixFourChess/Sources/AI/StockfishCloudAI.swift)
queries Lichess Cloud Eval first and Stockfish Online as a fallback. Both
receive board positions in FEN. Neither service supplies a bundled executable.
Review [Lichess privacy](https://lichess.org/privacy) and
[Stockfish Online terms](https://stockfish.online/) before changing usage.
GitHub Issues and GitHub Pages are user-opened support and policy links.

## Tools outside the app

| Tool | Evidence and scope |
| --- | --- |
| [fastlane 2.238.0](https://github.com/fastlane/fastlane/tree/2.238.0) | MIT, development and CI. The SBOM marks it excluded from runtime. [Gemfile.lock](Gemfile.lock) records resolved gems and checksums. |
| actions/checkout v6, ruby/setup-ruby v1 | [CI](.github/workflows/ci.yml) references major tags, not fixed revisions. |
| PyTorch 2.6.0, coremltools 9.0 | Versions recorded by the [model export](SixFourChess/SixFourChess/Resources/nnue.mlmodelc/metadata.json). [Training](SixFourChess/scripts/prepare_nnue.py) also imports NumPy and chess. |
| python-chess (chess.polyglot) | [Opening book generation](SixFourChess/scripts/generate_opening_book.py). No Python interpreter or package is embedded. |
| Pillow and SF Pro fonts | [Screenshot production](documentation/product/SCREENSHOTS.md). The documented Pillow example is not a dependency lock. |

The [project license](LICENSE) covers SixFour source and project-owned assets.
External tools retain their own licenses. Python and CI tool licenses and
transitive gem licenses are not individually attested by this inventory.

## Release check

Compare app versions and linked products with Xcode, recheck service URLs,
verify resource SHA-256 values against the release bundle, and reconcile
fastlane with the lockfile. Refresh the inventory when these inputs change
and validate it against the CycloneDX 1.5 JSON schema.
