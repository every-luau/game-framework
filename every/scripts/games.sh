#!/usr/bin/env bash
# Makes games from the commit that is here, changes them as people do, and runs what
# ci.yml runs in a game. Run it from the root of game-framework: bash every/scripts/games.sh
set -euo pipefail

framework=$PWD
work=$(mktemp -d)

# embr finds the version of lune in the ember.toml above.
cp ember.toml "$work/ember.toml"

# `every create --main` takes the branch main, which is not always what CI checks.
git clone --quiet --no-local . "$work/framework"
git -C "$work/framework" checkout --quiet -B main

command -v cygpath > /dev/null && export EVERY_FRAMEWORK="$(cygpath -m "$work/framework")" || export EVERY_FRAMEWORK="$work/framework"
export GIT_AUTHOR_NAME=every GIT_AUTHOR_EMAIL=every GIT_COMMITTER_NAME=every GIT_COMMITTER_EMAIL=every

make() {
  cd "$work"
  lune run "$framework/every/src/main" create "$1" --main > /dev/null
  cd "$work/$1"
}

# The steps of ci.yml.
check() {
  echo "::group::$1"
  embr run cloud generate
  embr run sourcemap
  embr run check
  embr run lint
  embr run specs
  embr run typecheck
  embr build
  echo "::endgroup::"
  echo "$1 is fine"
}

make Empty
# First, while the game has nothing that another command made.
embr run verify
check "a new game"

make Shop
embr run new Shop
embr run new Loading Provider
cat >> cloud.toml <<'TOML'

[products.coins]
name = "Coins"
price = 99
gives = { coins = 10 }
TOML
echo '{}' > .vscode/settings.json
check "a game with features, products and its own editor"

make Demo
embr run demo
check "a game with the demo"

make Places
sed -i 's/^universe = 0/universe = 123\nplaces = { lobby = 456, arena = 789 }/' cloud.toml
embr run new common/Shop
embr run new arena/Race
embr run demo
check "a game of several places"
