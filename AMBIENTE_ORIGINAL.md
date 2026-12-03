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
| `dados/lakehouse/bank_lab_5col_part_1.parquet` | `lab_lakehouse/dynamic/parquet/part_1.parquet` |
| `dados/lakehouse/bank_lab_5col_part_2.parquet` | `lab_lakehouse/dynamic/parquet/part_2.parquet` |
| `dados/rag/guia_campanha_bancaria.txt` | `lab_rag/guia_campanha_bancaria.txt` |

Se os arquivos precisarem ser reenviados **nesse ambiente**, o script [enviar_objetos.sh](scripts/enviar_objetos.sh) usa os nomes fixos da demo:

```bash
bash scripts/enviar_objetos.sh inicio
# Após consultar a primeira parte da carga dinâmica:
bash scripts/enviar_objetos.sh segunda-parte
```

O script não cria buckets, não altera políticas e não remove `part_2` de execuções anteriores. Para demonstrar o refresh incremental do CSV, confirme que `dynamic/csv/part_2.csv` ainda não está presente na primeira carga. O Parquet do SQL guiado usa arquivos explícitos e dispensa essa preparação.

## Incremento real no SQL guiado

O [SQL guiado](sql/laboratorio_guiado.sql) usa o prefixo `dynamic/csv/` para a tabela CSV. Os dois arquivos ficam na **mesma pasta**. A primeira carga lê o arquivo presente; o refresh detecta o segundo após seu envio. Para Parquet, o roteiro usa carga seletiva com `dynamic/parquet/part_1.parquet` e `dynamic/parquet/part_2.parquet`; os dois podem estar no bucket antes da apresentação.

1. Antes do bloco **2.3**, confirme na Console OCI que `dynamic/csv/` contém `part_1.csv`, mas ainda não contém `part_2.csv`. Se a parte 2 veio de uma execução anterior, remova esse objeto pelo Console antes de começar.
2. Execute **2.3**. A primeira carga CSV deve retornar **2.260** linhas e **271** contratações (`y = 'yes'`).
3. Envie `dados/lakehouse/bank_lab_5col_part_2.csv` com o nome de objeto `dynamic/csv/part_2.csv` no mesmo bucket. Execute **2.4**. O refresh na mesma tabela deve retornar **4.521** linhas e **521** contratações.
4. Para Parquet, execute **2.7** com `part_1.parquet` e **2.8** com os dois arquivos. A tabela Parquet deve mostrar as mesmas contagens: **2.260 → 4.521** linhas e **271 → 521** contratações.

O envio exige permissão de escrita no Object Storage. O script não altera IAM nem cria o bucket.

## RAG compartilhado entre os roteiros

Os dois roteiros leem `oci://lab_rag@idi1o0a010nx/guia_campanha_bancaria.txt` e usam a mesma tabela `lab_rag.guia_campanha_vetores`. O bucket guarda o TXT; o schema MySQL `lab_rag` guarda os segmentos e vetores.

Vetorize uma vez. Com a tabela pronta, pule a carga e seu acompanhamento e vá direto a **RAG-04** no original ou **4.3** no guiado. Se a carga ainda estiver em andamento, aguarde sua conclusão. Não inicie duas cargas simultâneas para essa tabela. `CREATE SCHEMA IF NOT EXISTS` só trata a existência do schema; não recria nem limpa a tabela vetorial.

Para repetir a vetorização, programe a recriação da tabela, que afeta ambos os roteiros. Os comandos de limpeza RAG permanecem comentados. Esta atualização dos arquivos não executa limpeza, migração nem exclusão no banco.
