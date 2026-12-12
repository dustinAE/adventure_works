#!/usr/bin/env bash
# Làm lại từ đầu và "sống lại" từng ngày: reset → mỗi ngày (nạp nguồn + dbt build + runbook) → chấm điểm.
#
#   ./scripts/replay.sh                    # ngày 0 → 6 (giai đoạn xây dựng)
#   ./scripts/replay.sh 12                 # chạy luôn giai đoạn sự cố (ngày 7 → 12)
#   ./scripts/replay.sh 6 -s +fct_order_lines   # tham số sau N truyền thẳng cho dbt build
#   TARGET=snowflake ./scripts/replay.sh 12     # mỗi ngày đẩy raw lên Snowflake rồi build trên Snowflake
#                                               # (check.py chỉ chấm được target DuckDB nên bị bỏ qua)
#
# Runbook: nếu có file scripts/hooks/after_day_<N>.sh (chmod +x) thì nó chạy ngay sau dbt build của ngày N.
# Dùng để ghi lại thao tác vận hành khi xử lý sự cố (backfill, full-refresh một model, chạy lại với --vars...).
set -euo pipefail
cd "$(dirname "$0")/.."
export DBT_PROFILES_DIR=.

UNTIL="${1:-6}"
shift || true
EXTRA=("$@")

PY="${PYTHON:-python}"
DBT="${DBT:-dbt}"
TARGET="${TARGET:-dev}"

for day in $(seq 0 "$UNTIL"); do
  if [ "$day" -eq 0 ]; then
    "$PY" scripts/simulate.py reset
  else
    "$PY" scripts/simulate.py next
  fi
  if [ "$TARGET" = "snowflake" ]; then
    "$PY" scripts/load_snowflake.py
  fi
  echo "--- dbt build (ngày $day, target $TARGET) ---"
  "$DBT" build --target "$TARGET" "${EXTRA[@]}" --quiet || echo "⚠️  dbt build có lỗi ở ngày $day (xem log phía trên)"
  hook="scripts/hooks/after_day_${day}.sh"
  if [ -x "$hook" ]; then
    echo "--- runbook $hook ---"
    DBT_PROFILES_DIR=. TARGET="$TARGET" PATH="$(dirname "$(command -v "$DBT")"):$PATH" "$hook" \
      || echo "⚠️  runbook ngày $day lỗi"
  fi
done

echo
if [ "$TARGET" = "dev" ]; then
  "$PY" scripts/check.py || true
else
  echo "(target $TARGET: bỏ qua check.py — chấm bằng target dev)"
fi
