# Executar no ambiente da demonstração

Este caminho corresponde **exatamente ao guia Word**. Ele usa o esquema `airportdb` já preparado, um DB System com cluster HeatWave e os buckets existentes `lab_lakehouse` e `lab_rag`, no compartimento `gama`, região `us-chicago-1`, namespace `idi1o0a010nx`.

1. Abra o [Word](docs/Laboratorio_MySQL_HeatWave.docx) e use o [SQL original](sql/laboratorio.sql) como apoio para copiar os comandos.
2. Confirme na Console OCI que os objetos abaixo estão nos dois buckets. O acesso ao GitHub **não** concede acesso a esses buckets.
3. Siga a ordem do Word: OLAP → Lakehouse → Machine Learning → Vetorização e RAG. Execute cada bloco separadamente e aguarde as operações assíncronas terminarem.

| Arquivo local | Objeto no bucket |
| --- | --- |
| `dados/lakehouse/bank_lab_5col.csv` | `lab_lakehouse/manual/bank.csv` e `lab_lakehouse/automatic/bank.csv` |
| `dados/lakehouse/bank_lab_5col.parquet` | `lab_lakehouse/manual/bank.parquet` e `lab_lakehouse/automatic/bank.parquet` |
| `dados/lakehouse/bank_lab_5col_part_1.csv` | `lab_lakehouse/dynamic/csv/part_1.csv` |
| `dados/lakehouse/bank_lab_5col_part_2.csv` | `lab_lakehouse/dynamic/csv/part_2.csv` |
| `dados/lakehouse/bank_lab_5col_part_1.csv` | `lab_lakehouse/incremental/csv/part_1.csv` para o SQL guiado |
| `dados/lakehouse/bank_lab_5col_part_2.csv` | `lab_lakehouse/incremental/csv/part_2.csv` para o SQL guiado |
| `dados/lakehouse/bank_lab_5col_part_1.parquet` | `lab_lakehouse/dynamic/parquet/part_1.parquet` |
| `dados/lakehouse/bank_lab_5col_part_2.parquet` | `lab_lakehouse/dynamic/parquet/part_2.parquet` |
| `dados/rag/guia_campanha_bancaria.txt` | `lab_rag/guia_campanha_bancaria.txt` |

Se os arquivos precisarem ser reenviados **nesse ambiente**, o script [enviar_objetos.sh](scripts/enviar_objetos.sh) usa os nomes fixos da demo:

```bash
bash scripts/enviar_objetos.sh inicio
# Após consultar a primeira parte da carga dinâmica:
bash scripts/enviar_objetos.sh segunda-parte
```

O script não cria buckets, não altera políticas e não remove `part_2` de execuções anteriores. Antes de demonstrar a primeira parte da carga dinâmica, confirme que `dynamic/csv/part_2.csv` e `dynamic/parquet/part_2.parquet` ainda não estão presentes.

## Incremento real no SQL guiado

O [SQL guiado](sql/laboratorio_guiado.sql) usa o prefixo separado `incremental/csv/` para mostrar uma alteração real na contagem. Os objetos originais em `dynamic/csv/` permanecem intactos.

1. Confirme na Console OCI que `incremental/csv/part_2.csv` **não** está presente. Se estiver repetindo a demonstração, remova somente esse objeto do prefixo incremental antes de começar.
2. Com uma identidade OCI que tenha permissão de gravar no bucket, execute `bash scripts/enviar_objetos.sh preparar-incremento-csv`. O script envia a primeira parte sem sobrescrever um objeto existente.
3. Execute o bloco **2.4** do SQL guiado. A consulta deve retornar **2.260** linhas e **271** adesões (`y = 'yes'`).
4. Execute `bash scripts/enviar_objetos.sh adicionar-incremento-csv` para enviar a segunda parte ao mesmo prefixo.
5. Execute o bloco **2.5**. A recarga incremental deve retornar **4.521** linhas e **521** adesões. Sem o novo objeto no prefixo, o refresh não acrescenta linhas.

O envio exige permissão de escrita no Object Storage. O script não altera IAM nem cria o bucket.
