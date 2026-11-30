#!/bin/bash
set -euo pipefail
JDK="${1:?Usage: check-oracle-jdk.sh JAVA_HOME}"
test -f "$JDK/release"
grep -Fxq 'JAVA_VERSION="27.0.1.1"' "$JDK/release" || { echo "Expected Oracle JDK 27.0.1.1" >&2; exit 1; }
grep -Fxq 'IMPLEMENTOR="Oracle Corporation"' "$JDK/release" || { echo "Expected Oracle Corporation JDK" >&2; exit 1; }
test -x "$JDK/bin/java"
test -x "$JDK/bin/keytool"
test -d "$JDK/legal"
lipo "$JDK/bin/java" -verify_arch arm64
lipo "$JDK/bin/keytool" -verify_arch arm64
unset JAVA_TOOL_OPTIONS JDK_JAVA_OPTIONS _JAVA_OPTIONS
"$JDK/bin/java" -Djava.awt.headless=true -version >&2
