#!/bin/zsh
# rules.sh OUT [SUITE[/TEST]...]: builds the unit tests (RuleTests/, docs/tests.md) and runs them on the Mac, all of them without names: tools/unit.py, which also says what can be set.
# The first build of a tree takes minutes, and goes through the Mac's queue where there is one; afterwards some suites are built and run in seconds.
set -u; here="${0:A:h}"
exec /usr/bin/python3 -I "$here/unit.py" "$@"
