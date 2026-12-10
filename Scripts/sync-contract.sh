#!/usr/bin/env bash
# Copies the parts of the router this SDK is generated from and tested against out of
# GetStream/Agents, the router's repository, into Contract/, and records the commit they came from
# in Contract/SOURCE:
#
#     Scripts/sync-contract.sh                          # GetStream/Agents at main
#     Scripts/sync-contract.sh <branch, tag or commit>
#     AGENTS_REPO=../Agents Scripts/sync-contract.sh    # from a local checkout instead of GitHub
#
# - openapi.yaml: the spec. Scripts/generate.py generates the client from it, and PostureTests
#   reads which operations it opens to a device.
# - sessionws.go and tool_call_state.go: the frames the session socket writes, which WireTests
#   holds AgentEvent.Kind to.
#
# Afterwards, `uv run Scripts/generate.py --check` says whether the client must be regenerated,
# and the tests say whether a frame or a value the router added needs a name here.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
contract="$root/Contract"
repository="https://github.com/GetStream/Agents"
ref="${1:-main}"
files=(
  "acceleration/api/openapi.yaml"
  "acceleration/internal/api/sessionws.go"
  "acceleration/internal/session/tool_call_state.go"
)

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

if [ -n "${AGENTS_REPO:-}" ]; then
  commit="$(git -C "$AGENTS_REPO" rev-parse --verify "$ref^{commit}")"
  for file in "${files[@]}"; do
    git -C "$AGENTS_REPO" show "$commit:$file" > "$work/$(basename "$file")"
  done
else
  if [[ "$ref" =~ ^[0-9a-f]{40}$ ]]; then
    commit="$ref"
  else
    # A tag's peeled commit (^{}) comes before the tag object, so it is the one taken.
    commit="$(git ls-remote "$repository.git" "refs/heads/$ref" "refs/tags/$ref^{}" "refs/tags/$ref" | head -n 1 | cut -f 1)"
  fi
  if [ -z "$commit" ]; then
    echo "no branch or tag $ref in $repository; pass a full commit id instead" >&2
    exit 1
  fi
  for file in "${files[@]}"; do
    curl -fsSL "https://raw.githubusercontent.com/GetStream/Agents/$commit/$file" -o "$work/$(basename "$file")"
  done
fi

# Only once every file is fetched, so a failed fetch leaves Contract/ as it was.
for file in "${files[@]}"; do
  mv "$work/$(basename "$file")" "$contract/$(basename "$file")"
done
printf 'repository %s\ncommit %s\n' "$repository" "$commit" > "$contract/SOURCE"

echo "Contract/ is GetStream/Agents at $commit"
