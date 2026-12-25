#!/bin/bash
# Copyright 2026 The Rattle contributors
# SPDX-License-Identifier: Apache-2.0

# A large string constant needs a proof without listing its bytes in a contract.
set -euo pipefail
source "$(dirname "$0")/../steps.sh"
library=core

proving_step() {
  step "$@" "${logic[@]}" --checked-logic "$work/core.logic" --untracked
}

core=$(dirname "$0")/../../../library/core
step logic core "${logic[@]}"
step interface core "$core/src/lib.rt"
proving_step contracts core "$core/src/lib.rt" \
  $(find -L "$core/specs" -name '*.antt' -printf '--antt %P=%p\n') \
  $(find -L "$core/proofs" -path '*/proofs/Impls*.antt' -printf '--antt ../proofs/%P=%p\n')

echo 'pub from Rattle.core.specs.Lemmas.Auto use with_repeats as default_tactic' > "$work/Lib.antt"
below=("$work/app.rt" --interface "$work/core.interface" --contracts "$work/core.contracts")

{
  printf 'pub const BIG: &str = "'
  head -c 1000000 < /dev/zero | tr '\0' a
  printf '";\npub fn length() -> usize { BIG.len() }\n'
} > "$work/app.rt"

proving_step contracts app "${below[@]}"
proving_step theorem app "${below[@]}" --contracts "$work/app.contracts" \
  --antt "Lib.antt=$work/Lib.antt"
