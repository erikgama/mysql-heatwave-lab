# Laboratório prático de MySQL HeatWave

Este repositório reúne o guia Word, um roteiro SQL e os arquivos CSV, Parquet e TXT usados nos módulos **OLAP, Lakehouse, Machine Learning e vetorização com RAG**.

## Escolha seu caminho

| Situação | Comece aqui | O que será usado |
| --- | --- | --- |
| Você tem acesso ao ambiente da demonstração | [Executar no ambiente original](AMBIENTE_ORIGINAL.md) | O SQL guiado atualizado, com os buckets e o namespace da demo. |
| Você quer reproduzir o laboratório na sua tenancy OCI | [Preparar uma tenancy própria](TENANCY_PROPRIA.md) | Seus DB System, cluster, buckets, namespace e uma cópia do SQL com URIs adaptados. |

O [SQL guiado](sql/laboratorio_guiado.sql) é o roteiro atualizado para executar a demonstração. O Word e o SQL extraído dele permanecem disponíveis como material anterior; seus caminhos Lakehouse antigos foram removidos do bucket da demonstração e precisam ser adaptados antes de executar essa parte. Quem usar outra tenancy deve adaptar os URIs ao próprio namespace e bucket.

## Material do laboratório

| Arquivo | Uso |
| --- | --- |
| [Guia completo em Word](docs/Laboratorio_MySQL_HeatWave.docx) | Objetivo, sequência, comandos e explicações de cada módulo. |
| [Roteiro SQL original](sql/laboratorio.sql) | Blocos SQL extraídos do Word, prontos para abrir em um cliente MySQL. |
| [SQL guiado](sql/laboratorio_guiado.sql) | Execução por etapas no DBeaver ou Workbench, com consultas de conferência após cada carga. |
| [Guia de apresentação do RAG](docs/Guia_Campanha_Bancaria.docx) | Perguntas e contexto do documento vetorizado. |
| [Dados Lakehouse](dados/lakehouse) | CSV e Parquet de cinco campos; duas partes para demonstrar refresh incremental no CSV e carga seletiva no Parquet. |
| [Documento TXT do RAG](dados/rag/guia_campanha_bancaria.txt) | Conteúdo em português enviado ao Object Storage. |

O SQL original pode ser refeito com `python3 scripts/extrair_sql.py`. A extração mantém os blocos do Word e complementa o RAG com as instruções de geração e reutilização atualizadas. Execute os comandos **por bloco e na ordem do Word**; alguns demonstram erros esperados ou removem objetos de prática. Para acompanhar uma carga, abra uma segunda conexão. Mantenha a conexão principal para as variáveis `@` e o relatório do Autopilot.

## Um único destino para o RAG

O roteiro original e o guiado usam o mesmo **bucket OCI `lab_rag`**, o documento `guia_campanha_bancaria.txt` e a mesma **tabela MySQL `lab_rag.guia_campanha_vetores`**. Bucket e schema são recursos diferentes que compartilham o nome `lab_rag`; o roteiro guiado não precisa de outro schema.

Se a tabela já estiver pronta, reutilize os vetores: no original, siga em **RAG-04**; no guiado, em **4.3**. Não repita `VECTOR_STORE_LOAD` nem o acompanhamento de uma nova tarefa. Se uma carga estiver em andamento, acompanhe-a antes de consultar a tabela. Para refazer a vetorização, planeje a recriação da tabela compartilhada, pois ela atende aos dois roteiros.

Os roteiros não removem automaticamente cópias antigas de vetores. No ambiente da demonstração, as duas cópias foram conferidas e removidas em uma limpeza manual autorizada em **03/12/2026**; a tabela principal foi preservada. Veja a [validação do RAG e a limpeza](docs/validacao-rag-pdays-2026-12-03.md). O Playground é um projeto separado e continua com sua própria configuração de armazenamento.

### Interpretação de `pdays`

Na amostra `bank.csv`, `pdays = -1` indica que o cliente **não foi contatado em uma campanha anterior**. Isso não determina quantos contatos ocorreram na campanha atual; essa quantidade é indicada por `campaign`. O guia registra **3.705** ocorrências de `pdays = -1`.

Os dois roteiros separam `@pergunta_rag` das instruções de geração. O embedding é calculado somente da pergunta e passado em base64 a `ML_RAG` por `query_embedding`; as instruções explicitam o período de referência. As chamadas selecionam `llama3.1-8b-instruct-v1`, disponível no ambiente da demonstração, porque o modelo padrão 3B ainda produziu a interpretação errada em um teste. Confira a disponibilidade do 8B na consulta de modelos do próprio roteiro antes de executar em outro ambiente.

Ao trocar a pergunta, refaça os `SET`s do bloco antes do `CALL`, inclusive o embedding e as opções. A mudança atua nessas chamadas SQL; não reconfigura globalmente o LLM nem altera os documentos ou vetores.

Os dados Lakehouse derivam da amostra pública [Bank Marketing da UCI](https://archive.ics.uci.edu/dataset/222/bank+marketing). Cada arquivo completo tem 4.521 linhas e os campos `age`, `job`, `marital`, `balance` e `y`. As duas partes têm 2.260 e 2.261 linhas.

Para demonstrar a inclusão da segunda parte em CSV e Parquet no SQL guiado, veja [Executar no ambiente da demonstração](AMBIENTE_ORIGINAL.md#sequência-lakehouse).

## Escopo da publicação

O repositório GitHub é público; **os buckets OCI não são públicos**. O GitHub distribui os arquivos, enquanto cada participante prepara suas próprias permissões e recursos OCI. Não inclua credenciais, chaves privadas, configuração do OCI CLI ou logs de conexão em commits.
