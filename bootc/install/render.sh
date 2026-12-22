#!/bin/bash
# Render the node kickstart from the template and private inputs.
#
#   render.sh <template> <inventory.tsv> <vars.env>  > ks.cfg
#
# - template:  bootc/install/node.ks, with @@NAME@@ placeholders.
# - inventory: one node per line, tab or space separated: mac hostname ip role
#              (role: init | server | agent). Lines starting with # are skipped.
# - vars:      KEY=value lines (plain or already decrypted by sops).
#
# @@INVENTORY@@ is replaced by the inventory's rows; every other @@NAME@@ by
# the variable NAME from vars. Fails if a placeholder is left unfilled, so a
# missing secret never produces a half-working kickstart.
set -euo pipefail

[ $# -eq 3 ] || { echo "usage: $0 <template> <inventory.tsv> <vars.env>" >&2; exit 2; }
template=$1 inventory=$2 vars=$3

rows=$(grep -vE '^\s*(#|$)' "$inventory" | awk '
    NF != 4 { print "inventory line " NR ": expected 4 fields, got " NF > "/dev/stderr"; exit 1 }
    $4 !~ /^(init|server|agent)$/ { print "inventory line " NR ": bad role " $4 > "/dev/stderr"; exit 1 }
    { printf "%s %s %s %s\n", tolower($1), $2, $3, $4 }')
[ "$(printf '%s\n' "$rows" | awk '$4 == "init"' | wc -l)" -le 1 ] \
    || { echo "inventory: more than one init node" >&2; exit 1; }

python3 - "$template" "$vars" "$rows" <<'PY'
import re, sys
template, vars_path, rows = sys.argv[1], sys.argv[2], sys.argv[3]
values = {"INVENTORY": rows}
for line in open(vars_path):
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    key, sep, value = line.partition("=")
    if not sep:
        sys.exit(f"vars: not KEY=value: {line!r}")
    values[key.strip()] = value.strip().strip('"').strip("'")
text = open(template).read()
missing = sorted({m for m in re.findall(r"@@([A-Z0-9_]+)@@", text) if m not in values})
if missing:
    sys.exit("vars: missing " + ", ".join(missing))
sys.stdout.write(re.sub(r"@@([A-Z0-9_]+)@@", lambda m: values[m.group(1)], text))
PY
