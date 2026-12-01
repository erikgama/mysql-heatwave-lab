-- LABORATÓRIO GUIADO | MySQL HeatWave
-- Ambiente da demonstração: MySQL HeatWave, airportdb e buckets lab_lakehouse/lab_rag.
-- Abra este arquivo no DBeaver ou MySQL Workbench e execute UM BLOCO NUMERADO POR VEZ.
-- Mantenha a mesma conexão para as variáveis @ e os relatórios de sys.
-- DBeaver no Mac: selecione o bloco e use Executar script SQL (Option+X).
-- Workbench: selecione o bloco e use o botão de execução do trecho selecionado.
-- As chamadas de carga e treino só avançam quando terminam. VECTOR_STORE_LOAD é assíncrona:
-- aguarde COMPLETED/100 no bloco 4.2 antes de executar os blocos seguintes.
-- Para observar uma carga enquanto ela ocorre, execute a consulta de progresso em
-- OUTRA conexão. Não execute o arquivo inteiro de uma vez.
-- Os comandos de limpeza do fim estão comentados para preservar seus resultados.

-- ==========================================================================
-- 0. CONEXÃO | confirmar o ambiente
-- ==========================================================================

-- 0.1 Identifique a versão e confirme que o cluster analítico está disponível.
USE airportdb;
SELECT VERSION() AS versao, @@use_secondary_engine AS politica_da_sessao;
SELECT id, status, ml_status, cores,
       ROUND(memory_usage / POW(1024,3), 2) AS usado_gib,
       ROUND(memory_total / POW(1024,3), 2) AS total_gib
FROM performance_schema.rpd_nodes;

-- ==========================================================================
-- 1. OLAP | carregar, acompanhar, comparar e escolher colunas
-- Documentação: https://dev.mysql.com/doc/heatwave/en/mys-hw-auto-parallel-load-syntax.html
-- ==========================================================================

-- 1.1 Recomece a prática com airportdb descarregado do RAPID.
-- A descarga preserva as tabelas e linhas no InnoDB.
CALL sys.HEATWAVE_UNLOAD(
  JSON_ARRAY('airportdb'),
  JSON_OBJECT('mode','normal','output','compact')
);

-- 1.2 Confira que as tabelas continuam no InnoDB e não aparecem no RAPID.
SELECT b.table_name, b.engine,
       COALESCE(r.load_status, 'FORA_DO_RAPID') AS estado
FROM information_schema.tables AS b
LEFT JOIN performance_schema.rpd_table_id AS i
  ON i.schema_name=b.table_schema AND i.table_name=b.table_name
LEFT JOIN performance_schema.rpd_tables AS r ON r.id=i.id
WHERE b.table_schema='airportdb' AND b.table_type='BASE TABLE'
ORDER BY b.table_name;

-- 1.3 Planeje a carga. dryrun gera o plano sem carregar dados.
-- A coluna espacial airport_geo.geolocation pode aparecer no relatório como excluída.
CALL sys.HEATWAVE_LOAD(
  JSON_ARRAY('airportdb'),
  JSON_OBJECT('mode','dryrun','output','compact')
);
SELECT stage, type, log
FROM sys.heatwave_autopilot_report
WHERE type IN ('error','warn')
ORDER BY id;
-- Para consultar os DDLs planejados, execute separadamente:
-- SELECT log->>'$.sql' AS comando_gerado
-- FROM sys.heatwave_autopilot_report WHERE type='sql' ORDER BY id;

-- 1.4 Carregue o esquema inteiro; aguarde a chamada terminar.
CALL sys.HEATWAVE_LOAD(
  JSON_ARRAY('airportdb'),
  JSON_OBJECT('mode','normal','output','compact')
);

-- 1.5 ACOMPANHAMENTO: rode em outra conexão durante o bloco 1.4.
-- load_progress vai até 100; AVAIL_RPDGSTABSTATE indica tabela disponível.
SELECT b.table_name,
       COALESCE(r.load_status, 'FORA_DO_RAPID') AS estado,
       r.load_progress, r.nrows,
       ROUND(r.size_bytes / POW(1024,2), 1) AS memoria_mib
FROM information_schema.tables AS b
LEFT JOIN performance_schema.rpd_table_id AS i
  ON i.schema_name=b.table_schema AND i.table_name=b.table_name
LEFT JOIN performance_schema.rpd_tables AS r ON r.id=i.id
WHERE b.table_schema='airportdb' AND b.table_type='BASE TABLE'
ORDER BY b.table_name;

-- 1.6 Confirme o resultado final: todas as 14 tabelas devem estar disponíveis.
SELECT COUNT(*) AS tabelas_no_rapid,
       SUM(r.load_status='AVAIL_RPDGSTABSTATE') AS tabelas_disponiveis
FROM performance_schema.rpd_table_id AS i
JOIN performance_schema.rpd_tables AS r USING (id)
WHERE i.schema_name='airportdb';

-- 1.7 Execute uma agregação no InnoDB. Veja o plano e o tempo do cliente.
SET SESSION use_secondary_engine=OFF;
EXPLAIN SELECT YEAR(log_date) AS ano, MONTH(log_date) AS mes,
       ROUND(AVG(temp),2) AS temperatura_media,
       ROUND(AVG(humidity),2) AS umidade_media
FROM airportdb.weatherdata
GROUP BY ano, mes ORDER BY ano, mes LIMIT 12;
SELECT YEAR(log_date) AS ano, MONTH(log_date) AS mes,
       ROUND(AVG(temp),2) AS temperatura_media,
       ROUND(AVG(humidity),2) AS umidade_media
FROM airportdb.weatherdata
GROUP BY ano, mes ORDER BY ano, mes LIMIT 12;

-- 1.8 Repita a mesma consulta exigindo RAPID. Compare plano, valores e tempo.
SET SESSION use_secondary_engine=FORCED;
EXPLAIN SELECT YEAR(log_date) AS ano, MONTH(log_date) AS mes,
       ROUND(AVG(temp),2) AS temperatura_media,
       ROUND(AVG(humidity),2) AS umidade_media
FROM airportdb.weatherdata
GROUP BY ano, mes ORDER BY ano, mes LIMIT 12;
SELECT YEAR(log_date) AS ano, MONTH(log_date) AS mes,
       ROUND(AVG(temp),2) AS temperatura_media,
       ROUND(AVG(humidity),2) AS umidade_media
FROM airportdb.weatherdata
GROUP BY ano, mes ORDER BY ano, mes LIMIT 12;

-- 1.9 Deixe o otimizador escolher entre InnoDB e RAPID.
-- ON permite escolher; OFF usa InnoDB; FORCED exige RAPID ou retorna erro.
SET SESSION use_secondary_engine=ON;
EXPLAIN SELECT YEAR(log_date) AS ano, MONTH(log_date) AS mes,
       ROUND(AVG(temp),2) AS temperatura_media
FROM airportdb.weatherdata
GROUP BY ano, mes LIMIT 12;

-- 1.10 Busca pontual pela chave: caso típico de InnoDB.
SET SESSION use_secondary_engine=OFF;
EXPLAIN SELECT booking_id, flight_id, passenger_id, price
FROM airportdb.booking WHERE booking_id=1000;
SELECT booking_id, flight_id, passenger_id, price
FROM airportdb.booking WHERE booking_id=1000;
SET SESSION use_secondary_engine=ON;

-- 1.11 Descarregue somente airline e confirme que as outras tabelas continuam no RAPID.
CALL sys.HEATWAVE_UNLOAD(
  JSON_ARRAY(JSON_OBJECT('db_name','airportdb','tables',JSON_ARRAY('airline'))),
  JSON_OBJECT('mode','normal','output','compact')
);
SELECT COUNT(*) AS tabelas_no_rapid
FROM performance_schema.rpd_table_id AS i
WHERE i.schema_name='airportdb';

-- 1.12 Recarregue somente airline.
CALL sys.HEATWAVE_LOAD(
  JSON_ARRAY(JSON_OBJECT('db_name','airportdb','tables',JSON_ARRAY('airline'))),
  JSON_OBJECT('mode','normal','output','compact')
);
SELECT i.table_name, r.load_status, r.load_progress, r.nrows
FROM performance_schema.rpd_table_id AS i
JOIN performance_schema.rpd_tables AS r USING (id)
WHERE i.schema_name='airportdb' AND i.table_name='airline';

-- 1.13 Descarregue airline para mudar a seleção de colunas.
ALTER TABLE airportdb.airline SECONDARY_UNLOAD;

-- 1.14 Carregue apenas airline_id, iata e base_airport.
CALL sys.HEATWAVE_LOAD(
  JSON_ARRAY(JSON_OBJECT(
    'db_name','airportdb',
    'tables',JSON_ARRAY(JSON_OBJECT(
      'table_name','airline',
      'columns',JSON_ARRAY('airline_id','iata','base_airport')
    ))
  )),
  JSON_OBJECT('mode','normal','output','compact')
);
SELECT column_name,
       CASE WHEN extra LIKE '%NOT SECONDARY%' THEN 'NAO' ELSE 'SIM' END
         AS incluida_no_rapid
FROM information_schema.columns
WHERE table_schema='airportdb' AND table_name='airline'
ORDER BY ordinal_position;

-- 1.15 Restaure a quarta coluna e a carga completa de airline.
ALTER TABLE airportdb.airline SECONDARY_UNLOAD;
ALTER TABLE airportdb.airline
  MODIFY airlinename VARCHAR(30) CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci DEFAULT NULL;
ALTER TABLE airportdb.airline SECONDARY_LOAD;
SELECT column_name, extra
FROM information_schema.columns
WHERE table_schema='airportdb' AND table_name='airline'
ORDER BY ordinal_position;

-- 1.16 Veja uma limitação real: coluna POINT fora do RAPID.
-- A tabela airport_geo pode estar carregada, mas geolocation fica NOT SECONDARY.
SELECT table_name, column_name, column_type, extra
FROM information_schema.columns
WHERE table_schema='airportdb' AND extra LIKE '%NOT SECONDARY%';

-- ==========================================================================
-- 2. LAKEHOUSE | CSV e Parquet: manual, por prefixo e automático
-- Documentação: https://dev.mysql.com/doc/heatwave/en/mys-hw-lakehouse-create-table-manually-task.html
-- ==========================================================================

-- 2.1 Prepare o schema. Os objetos devem existir nos buckets OCI da demonstração.
CREATE SCHEMA IF NOT EXISTS lab_lakehouse;

-- 2.2 CSV manual: declare cinco campos e o URI do arquivo.
CREATE EXTERNAL TABLE lab_lakehouse.campanha_manual_csv (
  age BIGINT, job LONGTEXT, marital LONGTEXT, balance BIGINT, y LONGTEXT
)
FILE_FORMAT = (FORMAT csv HEADER ON)
FILES = (URI 'oci://lab_lakehouse@idi1o0a010nx/manual/bank.csv');
ALTER TABLE lab_lakehouse.campanha_manual_csv SECONDARY_LOAD;
SELECT COUNT(*) AS linhas, SUM(balance) AS saldo_total,
       SUM(y='yes') AS adesoes
FROM lab_lakehouse.campanha_manual_csv;
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_manual_csv LIMIT 5;

-- 2.3 Parquet manual: mesmo conjunto, formato diferente.
CREATE EXTERNAL TABLE lab_lakehouse.campanha_manual_parquet (
  age BIGINT, job LONGTEXT, marital LONGTEXT, balance BIGINT, y LONGTEXT
)
FILE_FORMAT = (FORMAT parquet)
FILES = (URI 'oci://lab_lakehouse@idi1o0a010nx/manual/bank.parquet');
ALTER TABLE lab_lakehouse.campanha_manual_parquet SECONDARY_LOAD;
SELECT COUNT(*) AS linhas, SUM(balance) AS saldo_total,
       SUM(y='yes') AS adesoes
FROM lab_lakehouse.campanha_manual_parquet;
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_manual_parquet LIMIT 5;

-- 2.4 CSV em duas pastas: comece apenas com part_1 (2.260 linhas).
-- Os dois CSVs podem estar no bucket antes da demonstração: este URI cita só a parte 1.
SET @csv_parte_1 = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_dinamica_csv',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','csv','has_header',true,
                            'field_delimiter',','),
      'file',JSON_ARRAY(JSON_OBJECT(
        'uri','oci://lab_lakehouse@idi1o0a010nx/incremental/part_1/bank_lab_5col_part_1.csv'
      ))
    )
  ))
));
CALL sys.HEATWAVE_LOAD(@csv_parte_1,
  JSON_OBJECT('mode','dryrun','output','compact'));
CALL sys.HEATWAVE_LOAD(@csv_parte_1,
  JSON_OBJECT('mode','normal','output','compact'));
SELECT COUNT(*) AS linhas_antes, SUM(y = 'yes') AS adesoes_antes
FROM lab_lakehouse.campanha_dinamica_csv;

-- 2.5 Carga seletiva: inclua a parte 2, que já está em outra pasta do bucket.
-- Repita todos os arquivos desejados e o mesmo dialeto da carga inicial.
-- O aviso "Overriding stored engine attribute" é esperado nesta alteração.
SET @csv_duas_partes = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_dinamica_csv',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','csv','has_header',true,
                            'field_delimiter',',','record_delimiter','\n'),
      'file',JSON_ARRAY(
        JSON_OBJECT('uri','oci://lab_lakehouse@idi1o0a010nx/incremental/part_1/bank_lab_5col_part_1.csv'),
        JSON_OBJECT('uri','oci://lab_lakehouse@idi1o0a010nx/incremental/part_2/bank_lab_5col_part_2.csv')
      )
    )
  ))
));
CALL sys.HEATWAVE_LOAD(@csv_duas_partes,
  JSON_OBJECT('mode','normal','refresh_external_tables',true,'output','compact'));
SELECT COUNT(*) AS linhas_depois, SUM(y = 'yes') AS adesoes_depois
FROM lab_lakehouse.campanha_dinamica_csv;
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_dinamica_csv LIMIT 5;

-- 2.6 Parquet por prefixo: repita o fluxo de inferência e carga.
SET @parquet_prefixo = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_dinamica_parquet',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','parquet'),
      'file',JSON_ARRAY(JSON_OBJECT(
        'uri','oci://lab_lakehouse@idi1o0a010nx/dynamic/parquet/'
      ))
    )
  ))
));
CALL sys.HEATWAVE_LOAD(@parquet_prefixo,
  JSON_OBJECT('mode','dryrun','output','compact'));
CALL sys.HEATWAVE_LOAD(@parquet_prefixo,
  JSON_OBJECT('mode','normal','output','compact'));
SELECT COUNT(*) AS linhas FROM lab_lakehouse.campanha_dinamica_parquet;

-- 2.7 Atualize o prefixo Parquet.
CALL sys.HEATWAVE_LOAD(
  JSON_ARRAY(JSON_OBJECT('db_name','lab_lakehouse',
    'tables',JSON_ARRAY('campanha_dinamica_parquet'))),
  JSON_OBJECT('mode','normal','refresh_external_tables',true,
              'output','compact')
);
SELECT COUNT(*) AS linhas FROM lab_lakehouse.campanha_dinamica_parquet;

-- 2.8 CSV automático: informe o arquivo e deixe a rotina criar as colunas.
SET @csv_automatico = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_automatica_csv',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','csv','has_header',true,
                            'field_delimiter',','),
      'file',JSON_ARRAY(JSON_OBJECT(
        'uri','oci://lab_lakehouse@idi1o0a010nx/automatic/bank.csv'
      ))
    )
  ))
));
CALL sys.HEATWAVE_LOAD(@csv_automatico,
  JSON_OBJECT('mode','dryrun','output','compact'));
CALL sys.HEATWAVE_LOAD(@csv_automatico,
  JSON_OBJECT('mode','normal','output','compact'));
SELECT COUNT(*) AS linhas FROM lab_lakehouse.campanha_automatica_csv;
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_automatica_csv LIMIT 5;

-- 2.9 Parquet automático: inferência do esquema a partir do arquivo.
SET @parquet_automatico = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_automatica_parquet',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','parquet'),
      'file',JSON_ARRAY(JSON_OBJECT(
        'uri','oci://lab_lakehouse@idi1o0a010nx/automatic/bank.parquet'
      ))
    )
  ))
));
CALL sys.HEATWAVE_LOAD(@parquet_automatico,
  JSON_OBJECT('mode','dryrun','output','compact'));
CALL sys.HEATWAVE_LOAD(@parquet_automatico,
  JSON_OBJECT('mode','normal','output','compact'));
SELECT COUNT(*) AS linhas FROM lab_lakehouse.campanha_automatica_parquet;
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_automatica_parquet LIMIT 5;

-- 2.10 Confira status e equivalência dos seis caminhos.
SELECT i.table_name, r.load_status, r.load_progress, r.nrows
FROM performance_schema.rpd_table_id AS i
JOIN performance_schema.rpd_tables AS r USING (id)
WHERE i.schema_name='lab_lakehouse'
ORDER BY i.table_name;
SELECT 'manual_csv' AS caminho, COUNT(*) AS linhas,
       SUM(balance) AS saldo_total, SUM(y='yes') AS adesoes
FROM lab_lakehouse.campanha_manual_csv
UNION ALL SELECT 'manual_parquet',COUNT(*),SUM(balance),SUM(y='yes')
FROM lab_lakehouse.campanha_manual_parquet
UNION ALL SELECT 'dinamica_csv',COUNT(*),SUM(balance),SUM(y='yes')
FROM lab_lakehouse.campanha_dinamica_csv
UNION ALL SELECT 'dinamica_parquet',COUNT(*),SUM(balance),SUM(y='yes')
FROM lab_lakehouse.campanha_dinamica_parquet
UNION ALL SELECT 'automatica_csv',COUNT(*),SUM(balance),SUM(y='yes')
FROM lab_lakehouse.campanha_automatica_csv
UNION ALL SELECT 'automatica_parquet',COUNT(*),SUM(balance),SUM(y='yes')
FROM lab_lakehouse.campanha_automatica_parquet;

-- ==========================================================================
-- 3. MACHINE LEARNING | classificar o tempo
-- Documentação: https://dev.mysql.com/doc/heatwave/en/mys-hwaml-ml-train.html
-- ==========================================================================

-- 3.1 Crie uma amostra separada; weather_label é a classe a prever.
-- Regen=chuva; Nebel=neblina; Schneefall=neve; Gewitter=trovoada.
CREATE SCHEMA IF NOT EXISTS laboratorio_clima_guiado;
SET SESSION use_secondary_engine=OFF;
CREATE TABLE laboratorio_clima_guiado.leituras AS
SELECT log_date, time, station, temp, humidity, airpressure,
       wind, winddirection, CAST(weather AS CHAR(32)) AS weather_label
FROM airportdb.weatherdata
WHERE weather IS NOT NULL
  AND MOD(TO_DAYS(log_date)*24 + HOUR(time) + station, 401)=0;
SET SESSION use_secondary_engine=ON;

-- 3.2 Separe treino e teste sem compartilhar as mesmas medições.
CREATE TABLE laboratorio_clima_guiado.treino AS
SELECT temp, humidity, airpressure, wind, winddirection, weather_label
FROM laboratorio_clima_guiado.leituras
WHERE MOD(CRC32(CONCAT(log_date,' ',time,' ',station)),5)<>0;
CREATE TABLE laboratorio_clima_guiado.teste AS
SELECT temp, humidity, airpressure, wind, winddirection, weather_label
FROM laboratorio_clima_guiado.leituras
WHERE MOD(CRC32(CONCAT(log_date,' ',time,' ',station)),5)=0;
SELECT COUNT(*) AS linhas_treino FROM laboratorio_clima_guiado.treino;
SELECT COUNT(*) AS linhas_teste FROM laboratorio_clima_guiado.teste;
SELECT weather_label, COUNT(*) AS linhas
FROM laboratorio_clima_guiado.treino
GROUP BY weather_label ORDER BY linhas DESC;

-- 3.3 Crie um nome único e treine. Aguarde ML_TRAIN terminar.
SHOW GLOBAL STATUS LIKE 'rapid_ml_status';
SET @modelo_clima_guiado = CONCAT(
  'modelo_clima_guiado_', DATE_FORMAT(NOW(6),'%Y%m%d_%H%i%s_%f')
);
SELECT @modelo_clima_guiado AS identificador_do_modelo;
CALL sys.ML_TRAIN(
  'laboratorio_clima_guiado.treino', 'weather_label',
  JSON_OBJECT('task','classification'), @modelo_clima_guiado
);

-- 3.4 Confirme Ready no catálogo e carregue o modelo para inferência.
SELECT model_id, model_handle, model_type, train_table_name,
       JSON_UNQUOTE(JSON_EXTRACT(model_metadata,'$.status')) AS estado
FROM ML_SCHEMA_admin.MODEL_CATALOG
WHERE model_handle=@modelo_clima_guiado;
CALL sys.ML_MODEL_LOAD(@modelo_clima_guiado,NULL);

-- 3.5 Preveja uma observação nova; Prediction é a classe prevista.
SELECT JSON_PRETTY(sys.ML_PREDICT_ROW(
  JSON_OBJECT('temp',12,'humidity',92,'airpressure',1007,
              'wind',3.2,'winddirection',180),
  @modelo_clima_guiado,NULL
)) AS previsao_de_uma_linha;

-- 3.6 Preveja todas as linhas reservadas para teste.
CALL sys.ML_PREDICT_TABLE(
  'laboratorio_clima_guiado.teste', @modelo_clima_guiado,
  'laboratorio_clima_guiado.previsoes', NULL
);
SELECT weather_label AS classe_real, Prediction AS classe_prevista
FROM laboratorio_clima_guiado.previsoes LIMIT 10;
SELECT COUNT(*) AS linhas_previstas
FROM laboratorio_clima_guiado.previsoes;

-- 3.7 Meça acurácia e veja a importância global dos atributos.
CALL sys.ML_SCORE(
  'laboratorio_clima_guiado.teste', 'weather_label',
  @modelo_clima_guiado, 'accuracy', @acuracia_clima_guiado, NULL
);
SELECT @acuracia_clima_guiado AS acuracia;
SELECT JSON_PRETTY(JSON_EXTRACT(
  model_explanation,'$.permutation_importance'
)) AS importancia_das_colunas
FROM ML_SCHEMA_admin.MODEL_CATALOG
WHERE model_handle=@modelo_clima_guiado;

-- ==========================================================================
-- 4. VETORIZAÇÃO E RAG | perguntar ao documento em português
-- Documentação: https://dev.mysql.com/doc/heatwave/en/mys-hwgenai-vector-store-load.html
-- ==========================================================================

-- 4.1 Crie vetores em schema próprio deste roteiro; preserva lab_rag existente.
CREATE SCHEMA IF NOT EXISTS lab_rag_guiado;
CALL sys.VECTOR_STORE_LOAD(
  'oci://lab_rag@idi1o0a010nx/guia_campanha_bancaria.txt',
  JSON_OBJECT(
    'schema_name','lab_rag_guiado',
    'table_name','guia_campanha_vetores',
    'language','pt',
    'formats',JSON_ARRAY('txt'),
    'embed_model_id','multilingual-e5-small',
    'description','Guia em português da campanha bancária',
    'task_name','Vetorização do laboratório guiado',
    'chunking',JSON_OBJECT('split_by','paragraph','max',160,
                           'by','words','overlap',20)
  )
);

-- 4.2 Aguarde a tarefa acima terminar. Repita este SELECT até COMPLETED/100.
-- O identificador abaixo aponta para a tarefa GenAI_Load mais recente desta conta.
SET @tarefa_rag_guiado = JSON_UNQUOTE(JSON_EXTRACT(
  mysql_tasks.task_status_list('GenAI_Load',0,1),'$[0].id'
));
SELECT @tarefa_rag_guiado AS id_da_tarefa;
SELECT JSON_UNQUOTE(JSON_EXTRACT(
         mysql_tasks.task_status_brief(@tarefa_rag_guiado),'$.status')) AS estado,
       JSON_EXTRACT(
         mysql_tasks.task_status_brief(@tarefa_rag_guiado),'$.progress') AS progresso;

-- 4.3 Inspecione os segmentos criados e a dimensão dos vetores.
DESCRIBE lab_rag_guiado.guia_campanha_vetores;
SELECT COUNT(*) AS segmentos FROM lab_rag_guiado.guia_campanha_vetores;
SELECT segment_number, LEFT(segment,180) AS trecho,
       VECTOR_DIM(segment_embedding) AS dimensoes
FROM lab_rag_guiado.guia_campanha_vetores
ORDER BY segment_number LIMIT 5;

-- 4.4 Gere o vetor de uma pergunta e encontre os trechos mais próximos.
SET @vetor_pergunta_guiado = sys.ML_EMBED_ROW(
  'O que significa pdays igual a menos um?',
  JSON_OBJECT('model_id','multilingual-e5-small')
);
SELECT VECTOR_DIM(@vetor_pergunta_guiado) AS dimensoes;
SELECT segment_number, LEFT(segment,180) AS trecho,
       ROUND(DISTANCE(segment_embedding,@vetor_pergunta_guiado,'COSINE'),4)
         AS distancia
FROM lab_rag_guiado.guia_campanha_vetores
ORDER BY distancia LIMIT 5;

-- 4.5 Pergunte ao documento; o segundo argumento recebe a resposta JSON.
-- Se o driver do DBeaver mostrar S1009 para o parâmetro OUT, execute apenas este
-- bloco como script nativo no cliente MySQL local ou use o MySQL Workbench.
CALL sys.ML_RAG(
  'Responda em português: o que representa y e quantos clientes aderiram na amostra?',
  @resposta_rag_guiado,
  JSON_OBJECT(
    'vector_store',JSON_ARRAY('lab_rag_guiado.guia_campanha_vetores'),
    'n_citations',3,
    'model_options',JSON_OBJECT('language','pt')
  )
);
SELECT JSON_UNQUOTE(JSON_EXTRACT(@resposta_rag_guiado,'$.text')) AS resposta,
       JSON_LENGTH(JSON_EXTRACT(@resposta_rag_guiado,'$.citations'))
         AS quantidade_de_citacoes;

-- ==========================================================================
-- 5. LIMPEZA OPCIONAL | execute somente depois de conferir os resultados
-- Execute apenas para objetos que você criou com os módulos 2, 3 e 4 acima.
-- Deixe comentado para manter as tabelas e o modelo disponíveis para demonstração.
-- ==========================================================================

-- CALL sys.ML_MODEL_UNLOAD(@modelo_clima_guiado);
-- DELETE FROM ML_SCHEMA_admin.MODEL_CATALOG
-- WHERE model_handle=@modelo_clima_guiado
--   AND train_table_name='laboratorio_clima_guiado.treino';
-- COMMIT;
-- DROP TABLE laboratorio_clima_guiado.previsoes;
-- DROP TABLE laboratorio_clima_guiado.teste;
-- DROP TABLE laboratorio_clima_guiado.treino;
-- DROP TABLE laboratorio_clima_guiado.leituras;
-- DROP TABLE lab_rag_guiado.guia_campanha_vetores;
-- DROP TABLE lab_lakehouse.campanha_manual_csv;
-- DROP TABLE lab_lakehouse.campanha_manual_parquet;
-- DROP TABLE lab_lakehouse.campanha_dinamica_csv;
-- DROP TABLE lab_lakehouse.campanha_dinamica_parquet;
-- DROP TABLE lab_lakehouse.campanha_automatica_csv;
-- DROP TABLE lab_lakehouse.campanha_automatica_parquet;
