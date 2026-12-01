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
| `dados/lakehouse/bank_lab_5col_part_1.csv` | `lab_lakehouse/incremental/part_1/bank_lab_5col_part_1.csv` para o SQL guiado |
| `dados/lakehouse/bank_lab_5col_part_2.csv` | `lab_lakehouse/incremental/part_2/bank_lab_5col_part_2.csv` para o SQL guiado |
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

O [SQL guiado](sql/laboratorio_guiado.sql) usa `incremental/part_1/` e `incremental/part_2/` para mostrar uma alteração real na mesma tabela. Os dois arquivos podem estar no bucket **antes** da demonstração; cada comando SQL escolhe quais arquivos compõem a tabela. Os objetos originais em `dynamic/csv/` permanecem intactos.

1. Confirme na Console OCI os dois objetos com os nomes exatos da tabela acima. Caso faltem, envie com uma identidade autorizada usando `bash scripts/enviar_objetos.sh preparar-incremento-csv` e `bash scripts/enviar_objetos.sh adicionar-incremento-csv`.
2. Execute o bloco **2.4** do SQL guiado. A primeira carga cita somente `part_1` e deve retornar **2.260** linhas e **271** adesões (`y = 'yes'`).
3. Execute o bloco **2.5**. A carga seletiva acrescenta `part_2` à mesma tabela e deve retornar **4.521** linhas e **521** adesões. Não é necessário enviar arquivos durante a apresentação.

O envio exige permissão de escrita no Object Storage. O script não altera IAM nem cria o bucket. A inclusão com uma cópia idêntica da parte 2 em `dynamic/csv/part_2.csv` foi testada; o caminho final `incremental/part_2/` depende do upload desse objeto.
