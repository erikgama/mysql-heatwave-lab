# RAG: interpretação de pdays e remoção das cópias

Verificado em **03/12/2026**, no ambiente da demonstração, MySQL HeatWave `26.10.0-cloud`. Evidências: [resultados das consultas e conferência da limpeza](evidencias/rag-pdays-2026-12-03.json).

## Problema e correção

Em uma consulta anterior, o LLM recuperou o trecho correto sobre `pdays = -1`, mas acrescentou que isso significava primeiro contato na campanha atual. Essa conclusão não decorre do campo: o histórico de `pdays` se refere a campanhas anteriores. A quantidade de contatos na campanha atual é indicada por `campaign`.

O documento original e os vetores estavam corretos e foram preservados. Os dois roteiros SQL passaram a separar a pergunta das instruções de geração. O embedding de `@pergunta_rag` é codificado com `TO_BASE64` e enviado por `query_embedding`, enquanto o texto enviado ao gerador orienta a preservar o período de referência, evitar inferências não sustentadas e declarar quando não é possível concluir. A temperatura fica explícita em `0`; ela já era o padrão e não é, isoladamente, a correção.

O modelo padrão `llama3.2-3b-instruct-v1` ainda repetiu a conclusão incorreta em um teste com a recuperação preservada. A versão final explicita a definição temporal nas instruções e seleciona `llama3.1-8b-instruct-v1` nas chamadas dos dois roteiros, mantendo o embedding `multilingual-e5-small`. Não houve alteração global do modelo padrão do servidor ou do Playground, edição do documento, upload ou nova vetorização. Uma chamada independente a `ML_RAG` sem essas opções não recebe automaticamente a mesma orientação.

Um teste com `skip_generate=true` confirmou que o embedding preservado em base64 faz a recuperação devolver os mesmos segmentos e distâncias, com ou sem as instruções no texto de entrada. A representação base64 também foi convertida de volta ao vetor e conferida. A versão inicial com representação textual do vetor foi descartada antes da publicação porque não preservava a recuperação no servidor instalado.

As opções usadas constam na documentação de [ML_RAG](https://dev.mysql.com/doc/heatwave/en/mys-hwgenai-ml-rag.html) e [ML_GENERATE](https://dev.mysql.com/doc/heatwave/en/mys-hwgenai-ml-generate.html); o formato base64 está exemplificado em [Use Your Own Embeddings](https://dev.mysql.com/doc/heatwave/en/mys-hw-genai-byo-embedding-tables.html). O significado de `pdays` para `bank.csv` corresponde à descrição do [Bank Marketing da UCI](https://archive.ics.uci.edu/dataset/222/bank+marketing). Não confundir esse arquivo com variantes do conjunto que usam outros códigos para ausência de contato anterior.

## Consultas reais executadas

Foram executados os blocos de geração **RAG-08 e RAG-09 do original e 4.5 do guiado**, usando a tabela principal. Todos os casos retornaram três citações dessa tabela, sem erro SQL.

| Caso | Observação na resposta |
| --- | --- |
| Significado de `pdays = -1` e contagem | Ausência de contato anterior e **3.705** registros; não acrescentou primeiro contato na campanha atual. |
| Pergunta do roteiro: `pdays` igual a menos um | Explicou a ausência de contato anterior, sem a inferência incorreta. |
| `pdays = -1` prova primeira ligação da campanha atual? | Respondeu **não** e distinguiu campanhas anteriores da atual. |
| `pdays = -1` e vários contatos na campanha atual | Confirmou que pode haver vários contatos na campanha atual e apontou `campaign` como o campo da quantidade; não usou `pdays` para deduzir essa quantidade. |
| Deduzir `campaign` apenas por `pdays = -1` | Não inventou uma quantidade; informou que não é possível concluir. |
| Quantidade de registros com `y = yes` | Respondeu **521**. O exemplo final faz essa pergunta diretamente. |
| Diferença entre `campaign` e `previous` | Separou contatos da campanha atual dos anteriores à campanha atual. |

A validação final reúne **oito execuções em sete casos** no modelo 8B, todas após a limpeza e revisadas contra os trechos citados. A pergunta de significado e contagem de `pdays` foi repetida e manteve **3.705**, sem a inferência incorreta. As tentativas intermediárias com o modelo 3B não são contadas como aprovação da versão final. Os templates dos testes de interpretação e os finais diferem apenas na pergunta de exemplo; a equivalência do SQL após substituir a pergunta foi conferida nos três blocos.

Em um ensaio com o 8B, a pergunta composta sobre significado de `y` e quantidade recebeu a taxa de 11,5%, mas omitiu a contagem absoluta. Por isso, o exemplo final pergunta diretamente `Quantos registros têm y igual a yes na amostra bank.csv?`, cujo retorno foi **521**. Para apresentar o significado de um campo, faça uma pergunta separada. Isso reduz o escopo de cada resposta e não garante acerto para todas as perguntas futuras.

A primeira chamada observada ao 8B levou **110,51 s**. As chamadas aceitas seguintes ficaram entre **10,72 e 15,61 s**. Não foi isolada a causa da primeira demora; os valores não devem ser apresentados como SLA nem como comparação de desempenho entre modelos. Execute uma pergunta antes da apresentação para conferir a disponibilidade e a latência naquele momento.

## Limpeza executada com autorização

Antes de excluir qualquer tabela, a comparação integral confirmou 21 linhas com os mesmos documentos, segmentos, vetores e metadados nas três tabelas. Não foram encontradas referências às cópias nas definições consultadas de views, rotinas, triggers, eventos e chaves estrangeiras do banco, nem no código ativo `src`/`db` do Playground. Isso não equivale a um inventário de clientes externos ou scripts fora desses locais.

Foram excluídas **somente**:

- `lab_rag_guiado.guia_campanha_vetores`;
- `lab_rag.guia_campanha_vetores_teste_20261130`.

Foi preservada **`lab_rag.guia_campanha_vetores`**, com o mesmo resumo SHA-256 dos dados, vetores e metadados antes e depois da limpeza: `f0bfc065fa91ee3967761a23df57e014f09cfcdc35647298276a16b0f80bcdeb`. Os vetores foram comparados pelos valores retornados pelo cliente MySQL.

Após a limpeza, essa era a única tabela nos schemas `lab_rag` e `lab_rag_guiado`. Ela permanecia com **21 segmentos**, vetores de **384 dimensões**, status **`AVAIL_RPDGSTABSTATE`**, progresso **100%** e **21 linhas** no HeatWave. Os lotes de consultas finais também conferem o resumo dos dados antes e depois das inferências.

O schema vazio `lab_rag_guiado` foi mantido. Nenhum bucket, arquivo do Object Storage, objeto de outra demo ou configuração do Playground foi removido ou alterado.

## Reprodução

Com a tabela principal já carregada, pule a vetorização e vá a **RAG-04** no original ou **4.3** no guiado. No bloco de geração:

1. Altere `@pergunta_rag` para a pergunta desejada.
2. Refaça os `SET`s de instruções, embedding e opções.
3. Execute o `CALL` e confira a resposta e as citações.

Para a regressão principal, use `O que significa pdays igual a -1 e quantos registros da amostra têm esse valor?` e depois `Se pdays é -1, posso afirmar que esta é a primeira ligação da campanha atual? Explique.`. Espere **3.705** no primeiro caso e a rejeição da inferência no segundo.

A extração do Word foi conferida como reproduzível; o extrator mantém as orientações atualizadas nas chamadas RAG. Também passaram 20 verificações locais de geração dos roteiros, sintaxe dos scripts, preservação dos dados de origem e adaptação dos URIs para tenancy própria. Nenhum teste local executou os módulos completos de OLAP, Lakehouse ou Machine Learning.
