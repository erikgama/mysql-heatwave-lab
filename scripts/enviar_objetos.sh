#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NAMESPACE="idi1o0a010nx"
REGION="us-chicago-1"

put() {
  local bucket="$1" source="$2" object="$3"
  oci os object put \
    --namespace-name "$NAMESPACE" \
    --bucket-name "$bucket" \
    --region "$REGION" \
    --file "$ROOT/$source" \
    --name "$object" \
    --force
}

put_incremental_csv() {
  local source="$1" object="$2"
  oci os object put \
    --namespace-name "$NAMESPACE" \
    --bucket-name lab_lakehouse \
    --region "$REGION" \
    --file "$ROOT/$source" \
    --name "$object" \
    --no-overwrite
}

case "${1:-}" in
  guiado-inicio)
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_1.csv csv/part_1.csv
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_1.parquet parquet/part_1.parquet
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_2.parquet parquet/part_2.parquet
    put lab_rag dados/rag/guia_campanha_bancaria.txt guia_campanha_bancaria.txt
    ;;
  guiado-csv-parte2)
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_2.csv csv/part_2.csv
    ;;
  inicio)
    put lab_lakehouse dados/lakehouse/bank_lab_5col.csv manual/bank.csv
    put lab_lakehouse dados/lakehouse/bank_lab_5col.parquet manual/bank.parquet
    put lab_lakehouse dados/lakehouse/bank_lab_5col.csv automatic/bank.csv
    put lab_lakehouse dados/lakehouse/bank_lab_5col.parquet automatic/bank.parquet
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_1.csv dynamic/csv/part_1.csv
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_1.parquet dynamic/parquet/part_1.parquet
    put lab_rag dados/rag/guia_campanha_bancaria.txt guia_campanha_bancaria.txt
    ;;
  segunda-parte)
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_2.csv dynamic/csv/part_2.csv
    put lab_lakehouse dados/lakehouse/bank_lab_5col_part_2.parquet dynamic/parquet/part_2.parquet
    ;;
  preparar-incremento-csv)
    put_incremental_csv dados/lakehouse/bank_lab_5col_part_1.csv incremental/part_1/bank_lab_5col_part_1.csv
    ;;
  adicionar-incremento-csv)
    put_incremental_csv dados/lakehouse/bank_lab_5col_part_2.csv incremental/part_2/bank_lab_5col_part_2.csv
    ;;
  *)
    printf 'Uso: %s {guiado-inicio|guiado-csv-parte2|inicio|segunda-parte|preparar-incremento-csv|adicionar-incremento-csv}\n' "$0" >&2
    exit 2
    ;;
esac
