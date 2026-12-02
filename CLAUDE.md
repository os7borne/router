# Router: instructions for Claude

## "Bump and ship" (also "ship it", "release", "publish the build")
When the user says this, do the whole release without asking for each step:

1. **Bump.** Pick the next version (patch unless the user says otherwise). In `Info.plist` set `CFBundleShortVersionString` and raise `CFBundleVersion` by 1 (Sparkle compares it).
2. **Notes.** Move the "Unreleased" entries in `CHANGELOG.md` under `## [<version>] - <today>` (write one if empty, from `git log` since the last tag). Write `notes/<version>.md` in the same style as the older ones (`## What's new`, plain-language bullets, shown in Sparkle's update window).
3. **agent.md.** Update the file map if files were added.
4. **Commit** as `Release <version>` with a one-line body, with the usual Co-Authored-By trailer.
5. **Ship.** Run `tools/ship.sh` (use `--reuse` only if `dist/Router.zip` was already built for this exact commit). It checks everything first, then builds, signs, notarizes, staples, verifies Gatekeeper, generates the Sparkle appcast, tags, pushes, and creates the GitHub release with `Router.zip` and `appcast.xml`. Notarization takes a few minutes, so run it with a long timeout or in the background.
6. **Report** the release URL, or the exact error if the script stopped. If it fails partway, fix the cause and re-run; the preflight stops on a tag or release that already exists, so do not delete one without asking.

Never skip notarization or the appcast, and never hand-edit `dist/appcast.xml`.
