#!/usr/bin/env bash
# Checks for the app/ workspace: format, analyze, import rules, tests.
#
#   scripts/check.sh                      every package (before hand-off)
#   scripts/check.sh --package <dir>      one package, e.g. packages/text_en
#
# <dir> is relative to app/ (a leading "app/" is accepted). Test output shows
# failures only. Formatting is applied in place; CHECK_STRICT_FORMAT=1 makes a
# needed reformat fail the run instead (for CI).
set -euo pipefail

cd "$(dirname "$0")/.."

package=""
if [ "${1:-}" = "--package" ]; then
  package="${2:?usage: check.sh --package <dir>}"
  package="${package#app/}"
  package="${package%/}"
  [ -f "$package/pubspec.yaml" ] || { echo "no pubspec.yaml in $package" >&2; exit 2; }
fi

dart pub get >/dev/null

format_flags=""
[ "${CHECK_STRICT_FORMAT:-}" = 1 ] && format_flags="--set-exit-if-changed"

# Mechanical lints are fixed in place, not reported. Only codes that edit the
# file itself: other fixes (missing_dependency) would touch pubspec.yaml.
apply_fixes() {
  dart fix --apply \
    --code=unnecessary_type_name_in_constructor \
    --code=prefer_const_constructors \
    --code=prefer_const_literals_to_create_immutables \
    --code=prefer_const_declarations \
    --code=unnecessary_const \
    --code=unnecessary_new \
    --code=unnecessary_import \
    --code=directives_ordering \
    "$1" | grep -v '^Nothing to fix' || true
}

run_tests() {
  local dir="$1"
  [ -d "$dir/test" ] || return 0
  echo "== tests: $dir"
  # Pure Dart packages use `dart test`, Flutter packages use `flutter test`.
  if grep -q '^  flutter:' "$dir/pubspec.yaml"; then
    (cd "$dir" && flutter test --reporter failures-only)
  else
    (cd "$dir" && dart test --reporter failures-only)
  fi
}

if [ -n "$package" ]; then
  apply_fixes "$package"
  dart format $format_flags "$package"
  dart analyze --fatal-infos "$package"
  dart run tool/check_imports.dart
  run_tests "$package"
  exit 0
fi

apply_fixes .
dart format $format_flags .
dart analyze --fatal-infos

# Dependency rules between packages (docs/Architecture-app.md, section 1),
# then the tests of the rule checker itself.
dart run tool/check_imports.dart
(dart test --reporter failures-only tool/test)

# Packages are found by pubspec.yaml, so features/* are covered too.
for pubspec in app/pubspec.yaml packages/*/pubspec.yaml packages/features/*/pubspec.yaml; do
  [ -f "$pubspec" ] || continue
  run_tests "$(dirname "$pubspec")"
done
