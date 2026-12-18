#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
source="$root/SurvivalBattleRoyale"
work="$root/build/simulation"
mkdir -p "$work"
"${SWIFTC:-swiftc}" -swift-version 5 -O -module-cache-path "$work/module-cache" \
  "$source/Game/MatchTypes.swift" "$source/Game/Simulation.swift" "$source/Maps/Arena.swift" \
  "$source/Maps/ArenaArt.swift" "$source/Scenes/MatchCamera.swift" \
  "$source/Scenes/CombatBudget.swift" "$source/Scenes/UltraFrameBudget.swift" "$source/Audio/ShotAcoustics.swift" \
  "$source/Game/TouchInput.swift" "$source/Characters/HumanoidMotion.swift" \
  "$source/Weapons/Weapon.swift" "$source/Weapons/WeaponMotion.swift" "$source/AI/BotBrain.swift" "$root/Scripts/SimulationSmoke.swift" \
  -o "$work/smoke"
"$work/smoke"
