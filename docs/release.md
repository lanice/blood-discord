# Preparing v0.1.0

This is a candidate. No repository URL, license, remote, public release or
tag is implied. The package version in the manifest is the intended release
version. [Changelog](../CHANGELOG.md) and [dependency notices](../THIRD_PARTY.md)
are part of the review.

Before publishing, the owner must choose the repository, visibility and
license, add the approved license text, and set the project URL in
`discord/wire.blood`. Review upstream notices and the FFI surface. Complete
the [live acceptance checklist](verification.md#opt-in-live-acceptance) with
explicit authorization and record any limitations. Update the candidate
labels in the README and changelog. Commit the approved changes, rerun
[all offline checks](verification.md#offline-release-checks) from a clean
checkout, then fix the release revision. Never move an existing release tag.

## Owner commands after approval

The example below assumes a new Git repository with the owner-approved
branch named main. Set `DISCORD_REPO` to its HTTPS Git URL without embedded
credentials. Do not run these commands until publication is authorized.

```sh
set -eu
: "${DISCORD_REPO:?Set the approved HTTPS Git URL}"
test -z "$(git status --porcelain)"
release=$(git rev-parse --verify HEAD)
nix develop -c scripts/consumer
git tag -a v0.1.0 "$release" -m 'discord for Blood v0.1.0'
git push --atomic "$DISCORD_REPO" "$release:refs/heads/main" refs/tags/v0.1.0
git ls-remote "$DISCORD_REPO" refs/heads/main 'refs/tags/v0.1.0^{}'
```

Check that both reported revisions equal `$release`. There is no registry
upload. From a fresh Blood application after publication use

```sh
blood pkg add "$DISCORD_REPO" --tag v0.1.0 --name discord \
  --path discord --caps Clock,Net,Random --allow-ffi
blood pkg lock
blood pkg fetch
grep -F "$release" package.lock
blood check
```

Build the binding from that same revision. Follow the [Git installation
instructions](../README.md#install-from-git) and commit the consumer
manifest and lockfile. Future native ABI changes require a matching
binding rebuild.
