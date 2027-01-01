# Contributing

All are welcome to make bug reports, feature requests, and pull requests for our scenario. We do not require you to have any coding knowledge to make bug reports and feature requests. If you have any questions ask us in our discord.

For developers wanting to add features please follow these guidelines:

- All lua code is documented using ldoc.
- Set the `CLUSTERIO` environment variable to your clusterio development install path, the lint needs it to resolve `modules/clusterio/*`.
- Lua is checked with [emmylua](https://github.com/EmmyLuaLs/emmylua-analyzer-rust), configured by `.emmyrc.json`. Install the EmmyLua extension rather than sumnekolua / luals, and use factoriomod-debug to generate the factorio api types. Note that an inline cast must be written `--[[@as T]]`, the spaced form is not parsed.
- Changes should be made on your own fork and merged into `main` through a pull request.
- Each pull request should be limited to one feature or a few bug fixes and link to the related issue page.
- Fill in the Changelog section of the pull request template, or replace its code block with `None.` and a reason. A CI check validates it and the release notes are built from it.
- Pull requests are automatically linted, then built and tested against the latest Clusterio release and `master`.
- Pull requests are manually reviewed to maintain code and language quality.
- New features should have the branch names: `feature/feature-name`
- Bug fixes should have the branch names: `fix/bug-name`
- Commits should have meaningful messages.

## Releases

Releases go through a pull request from a `release/<version>` branch.

1. Run the [Release workflow](.github/workflows/release.yml) from the Actions tab on `main` with the new version, e.g. `7.1.0`, and optionally a release name. It sets the version in every `exp_*/package.json` with `scripts/prepare_release.mts` and opens a pull request with the release notes in its description. If a merged pull request has a missing or malformed changelog section the workflow fails and lists the problems. Fix that pull request description and run it again, or tick `force` to continue anyway.
2. Review the pull request. Everything under "Release notes" in the description becomes the GitHub release notes, so edit them there. The release name is the part after the version in the title. Merge it before any other pull request, anything merged in between is released without being in the notes.
3. Merging runs the [Publish workflow](.github/workflows/publish.yml). It builds against the latest clusterio release, publishes the packages to npm, then tags the merge commit and creates the GitHub release.

If main needs a clusterio change that is not released yet, the publish fails before anything is published or tagged. Re-run the failed workflow once clusterio has released.

Workflows do not run for pull requests opened by the Actions token, so the release pull request has no CI checks.
