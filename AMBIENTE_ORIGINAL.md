# Executar no ambiente da demonstração

O [SQL guiado](sql/laboratorio_guiado.sql) é o roteiro atualizado para executar os módulos OLAP, Lakehouse, Machine Learning e RAG. Ele usa o esquema `airportdb`, o bucket `lab_lakehouse` e o bucket `lab_rag` no compartimento `gama`, região `us-chicago-1`, namespace `idi1o0a010nx`.

Abra o SQL no DBeaver ou MySQL Workbench e execute um bloco numerado por vez. O [Word](docs/Laboratorio_MySQL_HeatWave.docx) e o [SQL original](sql/laboratorio.sql) continuam no repositório como material anterior; os nomes de tabelas e pastas Lakehouse deles ainda diferem do SQL guiado.

## Arquivos do Lakehouse no roteiro atualizado

O bucket `lab_lakehouse` usa **duas pastas, uma por formato**. As tabelas com colunas definidas e as tabelas com colunas inferidas usam os mesmos arquivos.

| Arquivo no repositório | Objeto no bucket | Quando deve estar presente |
| --- | --- | --- |
| `dados/lakehouse/bank_lab_5col_part_1.csv` | `csv/part_1.csv` | Antes da carga inicial CSV |
| `dados/lakehouse/bank_lab_5col_part_2.csv` | `csv/part_2.csv` | Envie após conferir a primeira carga CSV |
| `dados/lakehouse/bank_lab_5col_part_1.parquet` | `parquet/part_1.parquet` | Antes da carga inicial Parquet |
| `dados/lakehouse/bank_lab_5col_part_2.parquet` | `parquet/part_2.parquet` | Pode estar presente desde o início |

O arquivo `dados/rag/guia_campanha_bancaria.txt` permanece no bucket `lab_rag` com o nome `guia_campanha_bancaria.txt`. O acesso ao GitHub não concede acesso aos buckets OCI.

Com um OCI CLI autenticado e autorizado a gravar nos buckets, o [script de envio](scripts/enviar_objetos.sh) usa os mesmos nomes do SQL guiado: `bash scripts/enviar_objetos.sh guiado-inicio` prepara a primeira carga; `bash scripts/enviar_objetos.sh guiado-csv-parte2` envia o segundo CSV somente depois da consulta inicial. A Console OCI também pode ser usada para os uploads.

## Sequência Lakehouse

1. Na Console OCI, abra `lab_lakehouse` e confirme que `csv/` contém **somente `part_1.csv`**. Se `part_2.csv` ficou de uma execução anterior, retire-o antes de começar.
2. Execute **2.2**: crie a tabela CSV declarando cinco colunas e carregue a primeira parte. O resultado esperado é **2.260 linhas e 271 contratações** (`y = 'yes'`).
3. Envie o segundo CSV para o **mesmo bucket e a mesma pasta**, com o nome `csv/part_2.csv`. Execute **2.3**: o refresh da mesma tabela deve mostrar **4.521 linhas e 521 contratações**.
4. Execute **2.4**: crie outra tabela a partir dos mesmos CSVs, deixando o HeatWave inferir as colunas.
5. Execute **2.5 e 2.6**: crie a tabela Parquet com colunas definidas, carregue a primeira parte e depois inclua o segundo arquivo por carga seletiva. As contagens esperadas são **2.260 → 4.521 linhas** e **271 → 521 contratações**.
6. Execute **2.7** para inferir as colunas dos mesmos Parquets e **2.8** para comparar as quatro tabelas.

## RAG compartilhado entre os roteiros

Os dois roteiros leem `oci://lab_rag@idi1o0a010nx/guia_campanha_bancaria.txt` e usam a mesma tabela `lab_rag.guia_campanha_vetores`. O bucket guarda o TXT; o schema MySQL `lab_rag` guarda os segmentos e vetores.

Vetorize uma vez. Com a tabela pronta, pule a carga e seu acompanhamento e vá direto a **RAG-04** no original ou **4.3** no guiado. Se a carga ainda estiver em andamento, aguarde sua conclusão. Não inicie duas cargas simultâneas para essa tabela. `CREATE SCHEMA IF NOT EXISTS` só trata a existência do schema; não recria nem limpa a tabela vetorial.

Para repetir a vetorização, programe a recriação da tabela, que afeta ambos os roteiros. Os comandos de limpeza RAG permanecem comentados; executar os blocos de consulta não remove vetores.

Em **03/12/2026**, a limpeza manual autorizada removeu somente as duas tabelas duplicadas: `lab_rag_guiado.guia_campanha_vetores` e `lab_rag.guia_campanha_vetores_teste_20261130`. Nos dois schemas, restou apenas `lab_rag.guia_campanha_vetores`, com seus 21 segmentos e vetores de 384 dimensões. O schema vazio `lab_rag_guiado` foi preservado; nenhum bucket ou documento foi removido.

Nas chamadas `ML_RAG`, altere `@pergunta_rag` e refaça todos os `SET`s antes do `CALL`. Para `pdays = -1`, a conclusão correta se limita à ausência de contato em campanha anterior; não implica primeiro contato na campanha atual. A [validação datada](docs/validacao-rag-pdays-2026-12-03.md) registra os testes e a conferência da tabela preservada.

Os objetos antigos em `manual/`, `automatic/`, `dynamic/` e `incremental/` foram removidos do bucket. O Word e o SQL original ainda referenciam esses caminhos e, por isso, a parte Lakehouse deles precisa ser adaptada antes de uma nova execução. O SQL guiado atualizado usa apenas `csv/` e `parquet/`. Nenhuma política IAM foi alterada.
