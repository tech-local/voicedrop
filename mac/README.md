# Building VoiceDrop

Use a Mac with Xcode and its Command Line Tools. VoiceDrop is a native Swift and AppKit app. It has no third-party runtime dependencies.

From the repository root, run `mac/test.sh --ui` and then `mac/build.sh`. The build writes `mac/build/VoiceDrop.app`. Open it with `open mac/build/VoiceDrop.app`. A full build targets macOS 14 and includes Apple silicon and Intel. Tests run on the current architecture.

Build with Xcode 26 or later to include local speech and language model support. The app uses these features only on compatible Macs with the resources already installed.

The test harness uses a simulated microphone, a private pasteboard and disposable directories. It does not register a shortcut, change system permissions, use the network or record the room. The UI checks construct windows offscreen. For a manual end-to-end check, compile the offline receiver with `xcrun swiftc mac/Tests/Receiver.swift -o mac/build/Receiver` and run it. Hold the shortcut while the receiver is active. Verify the duration and file name. Press R to reset or Esc while idle to quit.

## Local signing

The default build is ad hoc signed for development. Do not distribute that app as a trusted release. Rebuilding locally can invalidate approvals. If an enabled permission appears stale, remove only VoiceDrop from the relevant Privacy & Security list and grant access to your new build. Avoid running multiple copies.

## Release process for maintainers

1. Update the version and build number in `Info.plist`. Run the app tests, the site checks and `packaging/build-dmg.sh --test`. Use a clean checkout and the intended developer team.
2. For a local Developer ID Application identity, set `SIGN_IDENTITY` to its full name and run `mac/build.sh`. Check the output using `mac/check-bundle.sh mac/build/VoiceDrop.app --release`.
3. For cloud signing, set `SIGN_IDENTITY` to the team’s Apple Development identity. Set `BUILD_DIR` to a fresh absolute directory. Run `mac/archive.sh`, then `xcodebuild -exportArchive -archivePath "$BUILD_DIR/VoiceDrop.xcarchive" -exportOptionsPlist mac/ExportOptions.plist -exportPath "$BUILD_DIR/export" -allowProvisioningUpdates`. This needs cloud-managed Developer ID access. It can update signing assets in the developer account. Check the exported app with the release check above.
4. Set `NOTARY_PROFILE` to a preconfigured notarytool Keychain profile. For optional disk image signing, set `DMG_SIGN_IDENTITY` to the local Developer ID Application identity. Run `scripts/package-release.sh /absolute/path/to/VoiceDrop.app`. The script notarises a staging copy of the app if needed, staples its ticket, then packages and notarises the disk image. Review Apple’s submission logs, both staple results, mount checks and Gatekeeper assessment. For team API authentication use the same sequence with notarytool’s key, key ID and issuer options, supplied through the protected release environment. Do not commit credentials.
5. Publish the DMG and its SHA-256 file together on a tagged release. Test a fresh download and first launch on a separate Mac. Never instruct people to disable Gatekeeper. If a check fails, keep the download on the last verified version or direct visitors to the source while resolving it.

The included release validation is specific to Tech Local. Forks should use their own identifier, team, signing identities and distribution checks. Apple documents [Developer ID](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) and [notarisation](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
