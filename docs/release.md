# Preparing v0.1.0

Target: `github.com/lanice/blood-discord`, public source under the
[MIT license](../LICENSE). The Blood package is `discord` in `discord/`.
The intended version is `0.1.0`; the Git tag is `v0.1.0`. Neither the
repository nor the tag is assumed to be published.

## Before tagging

1. Review the exact tree and history for public disclosure. Check the
   [dependency notices](../THIRD_PARTY.md), [FFI boundary](protocol.md#binding-contract)
   and the versions in `discord/package.blood`, `discord/wire.blood` and
   `nix/native.nix`. Release source only; do not attach native binaries.
2. **Live acceptance remains open for v0.1.0.** The owner approved this
   initial source release with the limitation documented in the changelog.
   A successful downstream session does not establish coverage of the
   [live checklist](verification.md#opt-in-live-acceptance). Any further
   live testing requires separate approval. Record the revision and results
   without credentials or private IDs.
3. After approval, update the README status and date the
   [release notes](../CHANGELOG.md). Commit the final tree. Run
   [all offline checks](verification.md#offline-release-checks) in a clean
   checkout of that commit, including the Git consumer, native sanitizers
   and soak. Record the revision and results. Recheck any live behavior
   affected by subsequent changes. Never move an existing release tag.

## Owner commands after approval

Only after explicit publication approval, use an empty GitHub repository
with `main` as the default branch. Publish the reviewed revision and its
annotated tag together:

```sh
set -eu
DISCORD_REPO=https://github.com/lanice/blood-discord.git
test -z "$(git status --porcelain)"
release=$(git rev-parse --verify HEAD)
nix develop -c scripts/consumer
git tag -a v0.1.0 "$release" -m 'discord for Blood v0.1.0'
git push --atomic "$DISCORD_REPO" "$release:refs/heads/main" refs/tags/v0.1.0
git ls-remote "$DISCORD_REPO" refs/heads/main 'refs/tags/v0.1.0^{}'
```

Check that both reported revisions equal `$release`. There is no Blood
registry upload. After publication, from a fresh Blood 0.0.26 application
in the same shell, verify the public tag and lockfile:

```sh
blood pkg add "$DISCORD_REPO" --tag v0.1.0 --name discord \
  --path discord --caps Clock,Net,Random --allow-ffi
blood pkg lock
blood pkg fetch
grep -F "$release" package.lock
blood check
```

Build the consumer with the [matching native binding](../README.md#native-link-requirements).
Use the dated `0.1.0` changelog section for the GitHub release on the
existing tag. Keep the consumer manifest and lockfile together.
