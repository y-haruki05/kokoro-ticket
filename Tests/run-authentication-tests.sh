#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
test_build_dir=$(mktemp -d /private/tmp/kokoro-auth-tests.XXXXXX)
xcrun swiftc -parse-as-library -module-cache-path "$test_build_dir/module-cache" \
  kokoro-ticket/Models/AppError.swift \
  kokoro-ticket/Models/AuthUser.swift \
  kokoro-ticket/Models/AuthSession.swift \
  kokoro-ticket/Services/Authentication/EmailAddressValidator.swift \
  kokoro-ticket/Services/Authentication/AuthenticationValidator.swift \
  kokoro-ticket/Repositories/AuthRepository.swift \
  kokoro-ticket/Stores/SessionStore.swift \
  Tests/AuthenticationRegressionTests.swift \
  -o "$test_build_dir/auth-tests"
"$test_build_dir/auth-tests"
