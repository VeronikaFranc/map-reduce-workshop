#!/usr/bin/env bash
set -euo pipefail

pad="    "

echo ""
echo "${pad}------------------------"

infile="$1"
printf "%sFile:   %s\n" "$pad" "$infile"
size=$(du -h "$infile" | cut -f1 | tr -d ' ')
printf "%sSize:   %sB\n" "$pad" "$size"
lines=$(wc -l < "$infile" | tr -d ' ')
printf "%sLines:  %'d\n" "$pad" "$lines"
echo "${pad}------------------------"

start=$(date +%s%N)
output=$(python read.py < "$infile")
end=$(date +%s%N)

elapsed_ms=$(( (end - start) / 1000000 ))
elapsed_s=$(echo "scale=3; $elapsed_ms / 1000" | bc)
printf "%sExecution time: %ss\n" "$pad" "$elapsed_s"
echo "${pad}------------------------"
echo "$output" | column -t -s ':' | sed "s/^/${pad}/"
echo "${pad}------------------------"
echo ""

