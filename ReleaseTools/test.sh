#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -module-cache-path .build/modules Market.swift Quotes.swift USMarket.swift Checks.swift -o .build/Checks
.build/Checks
swiftc -module-cache-path .build/modules Appearance.swift AppearanceChecks.swift -o .build/AppearanceChecks
.build/AppearanceChecks
swiftc -module-cache-path .build/modules -D RELEASE_CHECKS Market.swift Quotes.swift USMarket.swift Appearance.swift Switcher.swift Holdings.swift ReleaseFeatures.swift Updates.swift Preferences.swift App.swift ReleaseTools/UpdateChecks.swift ReleaseTools/Checks.swift -o .build/ReleaseChecks
.build/ReleaseChecks
