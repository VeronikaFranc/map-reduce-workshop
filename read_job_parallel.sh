#!/usr/bin/env bash
set -euo pipefail

pad="    "

# --- Parse arguments ---
workers=1
infile=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -w|--workers)
            workers="$2"
            shift 2
            ;;
        *)
            infile="$1"
            shift
            ;;
    esac
done

if [[ -z "$infile" ]]; then
    echo "Usage: $0 [-w|--workers N] <file>"
    exit 1
fi

echo ""
echo "${pad}------------------------------------------------"
printf "%sFile:    %s\n" "$pad" "$infile"
printf "%sWorkers: %d\n" "$pad" "$workers"
size=$(du -h "$infile" | cut -f1 | tr -d ' ')
printf "%sSize:    %sB\n" "$pad" "$size"
lines=$(wc -l < "$infile" | tr -d ' ')
printf "%sLines:   %'d\n" "$pad" "$lines"
echo "${pad}------------------------------------------------"

# --- Run workers in parallel via GNU parallel ---
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

block_size=$(( $(stat -f%z "$infile") / workers + 1 ))

# Wrapper script that times each worker and saves output
wrapper=$(cat <<'WRAPPER'
#!/usr/bin/env bash
worker_id=$1
tmpdir=$2
start=$(date +%s%N)
output=$(python read.py)
end=$(date +%s%N)
elapsed_ms=$(( (end - start) / 1000000 ))
elapsed_s=$(echo "scale=3; $elapsed_ms / 1000" | bc)
echo "$elapsed_s" > "$tmpdir/time_$worker_id"
echo "$output" > "$tmpdir/output_$worker_id"
WRAPPER
)
echo "$wrapper" > "$tmpdir/wrapper.sh"
chmod +x "$tmpdir/wrapper.sh"

job_start=$(date +%s%N)
cat "$infile" | parallel --pipe --block "$block_size" -j "$workers" --keep-order \
    bash "$tmpdir/wrapper.sh" '{#}' "$tmpdir"
job_end=$(date +%s%N)
job_elapsed_ms=$(( (job_end - job_start) / 1000000 ))
job_elapsed_s=$(echo "scale=3; $job_elapsed_ms / 1000" | bc)

# Detect actual worker count (parallel may use fewer if file is small)
actual_workers=$(ls "$tmpdir"/output_* 2>/dev/null | wc -l | tr -d ' ')

printf "%sExecution time: %ss\n" "$pad" "$job_elapsed_s"
echo "${pad}------------------------------------------------"

# --- Build combined table ---
# Collect all unique keys (left of ':') across all workers, preserving first-seen order
declare -a all_keys=()
declare -A seen_keys=()
for i in $(seq 1 "$actual_workers"); do
    while IFS=: read -r key _; do
        key=$(echo "$key" | xargs)
        if [[ -n "$key" && -z "${seen_keys[$key]:-}" ]]; then
            all_keys+=("$key")
            seen_keys[$key]=1
        fi
    done < "$tmpdir/output_$i"
done

# Load each worker's output into associative arrays
for i in $(seq 1 "$actual_workers"); do
    declare -A "worker_${i}=()"
    while IFS=: read -r key val; do
        key=$(echo "$key" | xargs)
        val=$(echo "$val" | xargs)
        if [[ -n "$key" ]]; then
            eval "worker_${i}[\"$key\"]=\"$val\""
        fi
    done < "$tmpdir/output_$i"
done

# Compute sum column values
declare -A sum_vals=()
for key in "${all_keys[@]}"; do
    total=0
    for i in $(seq 1 "$actual_workers"); do
        val=$(eval "echo \"\${worker_${i}[\"$key\"]:-}\"")
        num=$(echo "$val" | tr -d ',')
        if [[ "$num" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
            total=$(echo "$total + $num" | bc)
        fi
    done
    sum_vals["$key"]="$total"
done

# Compute total execution time
total_exec="0"
for i in $(seq 1 "$actual_workers"); do
    elapsed_s=$(cat "$tmpdir/time_$i")
    total_exec=$(echo "$total_exec + $elapsed_s" | bc)
done

# Add Execution time to keys for display
all_keys+=("Execution time")
for i in $(seq 1 "$actual_workers"); do
    elapsed_s=$(cat "$tmpdir/time_$i")
    eval "worker_${i}[\"Execution time\"]=\"${elapsed_s}s\""
done
sum_vals["Execution time"]="${total_exec}s"

# Determine column widths
declare -a col_widths=()
for i in $(seq 1 "$actual_workers"); do
    header="Worker_$i"
    max_w=${#header}
    for key in "${all_keys[@]}"; do
        val=$(eval "echo \"\${worker_${i}[\"$key\"]:-}\"")
        (( ${#val} > max_w )) && max_w=${#val}
    done
    col_widths+=("$max_w")
done

# Sum column width
sum_header="Sum"
sum_width=${#sum_header}
for key in "${all_keys[@]}"; do
    val="${sum_vals[$key]}"
    (( ${#val} > sum_width )) && sum_width=${#val}
done

# Key column width
key_width=0
for key in "${all_keys[@]}"; do
    (( ${#key} > key_width )) && key_width=${#key}
done

# Print header
header_line=$(printf "%-${key_width}s" "")
for i in $(seq 1 "$actual_workers"); do
    idx=$((i - 1))
    w=${col_widths[$idx]}
    header_line+="  $(printf "%-${w}s" "Worker_$i")"
done
header_line+="  $(printf "%-${sum_width}s" "Sum")"
echo "${pad}${header_line}"

# Print rows
for key in "${all_keys[@]}"; do
    row=$(printf "%-${key_width}s" "$key")
    for i in $(seq 1 "$actual_workers"); do
        idx=$((i - 1))
        w=${col_widths[$idx]}
        val=$(eval "echo \"\${worker_${i}[\"$key\"]:-}\"")
        row+="  $(printf "%-${w}s" "$val")"
    done
    row+="  $(printf "%-${sum_width}s" "${sum_vals[$key]}")"
    echo "${pad}${row}"
done

echo "${pad}------------------------------------------------"
echo ""
