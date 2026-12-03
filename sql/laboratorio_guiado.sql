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

-- 0.1 Selecione airportdb, identifique a versão e confira o cluster analítico.
USE airportdb;

-- Mostre a versão do servidor e a política atual de uso do mecanismo secundário.
SELECT VERSION() AS versao, @@use_secondary_engine AS politica_da_sessao;

-- Liste os nós analíticos, o estado e a memória usada e total em GiB.
SELECT id, status, ml_status, cores,
       ROUND(memory_usage / POW(1024,3), 2) AS usado_gib,
       ROUND(memory_total / POW(1024,3), 2) AS total_gib
FROM performance_schema.rpd_nodes;

-- ==========================================================================
-- 1. OLAP | carregar, acompanhar, comparar e escolher colunas
-- Documentação: https://dev.mysql.com/doc/heatwave/en/mys-hw-auto-parallel-load-syntax.html
-- Planos e comparação: https://dev.mysql.com/doc/heatwave/en/mys-hw-run-query.html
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

-- Leia erros e avisos produzidos pelo dry run na sessão atual.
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

-- 1.7 Compare no InnoDB uma métrica de vendas sobre a tabela booking.
-- faixa_preco é o início de cada intervalo de 100 unidades de preço.
-- bilhetes conta reservas; receita_total soma preços; tarifa_media calcula a média.
-- LIMIT 10 limita a saída, mas a agregação analisa a tabela inteira.
SET SESSION use_secondary_engine=OFF;

-- Mostre o plano de execução no InnoDB antes de medir o tempo.
EXPLAIN SELECT FLOOR(price / 100) * 100 AS faixa_preco,
       COUNT(*) AS bilhetes,
       ROUND(SUM(price),2) AS receita_total,
       ROUND(AVG(price),2) AS tarifa_media
FROM airportdb.booking
GROUP BY faixa_preco
ORDER BY receita_total DESC
LIMIT 10;

-- Execute a consulta e observe os valores e o tempo exibido pelo cliente.
SELECT FLOOR(price / 100) * 100 AS faixa_preco,
       COUNT(*) AS bilhetes,
       ROUND(SUM(price),2) AS receita_total,
       ROUND(AVG(price),2) AS tarifa_media
FROM airportdb.booking
GROUP BY faixa_preco
ORDER BY receita_total DESC
LIMIT 10;

-- 1.8 Execute a mesma consulta no RAPID e compare plano, valores e tempo.
SET SESSION use_secondary_engine=FORCED;

-- Confirme no plano que booking é lida no mecanismo secundário RAPID.
EXPLAIN SELECT FLOOR(price / 100) * 100 AS faixa_preco,
       COUNT(*) AS bilhetes,
       ROUND(SUM(price),2) AS receita_total,
       ROUND(AVG(price),2) AS tarifa_media
FROM airportdb.booking
GROUP BY faixa_preco
ORDER BY receita_total DESC
LIMIT 10;

-- Repita a consulta: os valores devem ser iguais aos obtidos no InnoDB.
SELECT FLOOR(price / 100) * 100 AS faixa_preco,
       COUNT(*) AS bilhetes,
       ROUND(SUM(price),2) AS receita_total,
       ROUND(AVG(price),2) AS tarifa_media
FROM airportdb.booking
GROUP BY faixa_preco
ORDER BY receita_total DESC
LIMIT 10;

-- 1.9 Restaure a escolha automática para os próximos exercícios.
-- ON permite ao otimizador escolher; OFF usa InnoDB; FORCED exige RAPID.
SET SESSION use_secondary_engine=ON;

-- 1.10 Descarregue somente airline e confirme que as outras tabelas continuam no RAPID.
CALL sys.HEATWAVE_UNLOAD(
  JSON_ARRAY(JSON_OBJECT('db_name','airportdb','tables',JSON_ARRAY('airline'))),
  JSON_OBJECT('mode','normal','output','compact')
);

-- Conte as entradas de airportdb no inventário RAPID após a descarga.
SELECT COUNT(*) AS tabelas_no_rapid
FROM performance_schema.rpd_table_id AS i
WHERE i.schema_name='airportdb';

-- 1.11 Recarregue somente airline.
CALL sys.HEATWAVE_LOAD(
  JSON_ARRAY(JSON_OBJECT('db_name','airportdb','tables',JSON_ARRAY('airline'))),
  JSON_OBJECT('mode','normal','output','compact')
);

-- Confira estado, progresso e linhas da tabela airline recarregada.
SELECT i.table_name, r.load_status, r.load_progress, r.nrows
FROM performance_schema.rpd_table_id AS i
JOIN performance_schema.rpd_tables AS r USING (id)
WHERE i.schema_name='airportdb' AND i.table_name='airline';

-- 1.12 Descarregue airline para mudar a seleção de colunas.
ALTER TABLE airportdb.airline SECONDARY_UNLOAD;

-- 1.13 Carregue apenas airline_id, iata e base_airport.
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

-- Veja quais colunas de airline estão marcadas como NOT SECONDARY.
SELECT column_name,
       CASE WHEN extra LIKE '%NOT SECONDARY%' THEN 'NAO' ELSE 'SIM' END
         AS incluida_no_rapid
FROM information_schema.columns
WHERE table_schema='airportdb' AND table_name='airline'
ORDER BY ordinal_position;

-- 1.14 Restaure a quarta coluna e a carga completa de airline.
ALTER TABLE airportdb.airline SECONDARY_UNLOAD;

-- Restaure a definição da coluna airlinename antes da nova carga.
ALTER TABLE airportdb.airline
  MODIFY airlinename VARCHAR(30) CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci DEFAULT NULL;

-- Carregue novamente todas as colunas elegíveis de airline.
ALTER TABLE airportdb.airline SECONDARY_LOAD;

-- Confira a coluna EXTRA após restaurar a carga completa.
SELECT column_name, extra
FROM information_schema.columns
WHERE table_schema='airportdb' AND table_name='airline'
ORDER BY ordinal_position;

-- 1.15 Veja uma limitação real: coluna POINT fora do RAPID.
-- A tabela airport_geo pode estar carregada, mas geolocation fica NOT SECONDARY.
SELECT table_name, column_name, column_type, extra
FROM information_schema.columns
WHERE table_schema='airportdb' AND extra LIKE '%NOT SECONDARY%';

-- ==========================================================================
-- 2. LAKEHOUSE | CSV e Parquet: manual, carga seletiva e automático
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

-- Carregue a tabela externa CSV no cluster analítico.
ALTER TABLE lab_lakehouse.campanha_manual_csv SECONDARY_LOAD;

-- Confira linhas, saldo somado e adesões no CSV carregado.
SELECT COUNT(*) AS linhas, SUM(balance) AS saldo_total,
       SUM(y='yes') AS adesoes
FROM lab_lakehouse.campanha_manual_csv;

-- Veja cinco registros e os cinco campos importados do CSV.
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_manual_csv LIMIT 5;

-- 2.3 CSV incremental: comece com part_1.csv em dynamic/csv/.
-- Antes desta carga, deixe somente part_1.csv nessa pasta do bucket.
-- Recrie apenas a tabela externa para repetir a demonstração desde o início.
DROP TABLE IF EXISTS lab_lakehouse.campanha_dinamica_csv;

-- O URI terminado em / acompanha os arquivos dessa mesma pasta.
SET @csv_prefixo = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_dinamica_csv',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','csv','has_header',true,
                            'field_delimiter',','),
      'file',JSON_ARRAY(JSON_OBJECT(
        'uri','oci://lab_lakehouse@idi1o0a010nx/dynamic/csv/'
      ))
    )
  ))
));

-- Simule a criação e carga da primeira parte sem alterar a tabela.
CALL sys.HEATWAVE_LOAD(@csv_prefixo,
  JSON_OBJECT('mode','dryrun','output','compact'));

-- Crie e carregue a tabela com o único arquivo presente na pasta.
CALL sys.HEATWAVE_LOAD(@csv_prefixo,
  JSON_OBJECT('mode','normal','output','compact'));

-- Após a parte 1, confira os 2.260 registros e os 271 clientes que contrataram o depósito a prazo.
SELECT COUNT(*) AS registros_carregados,
       SUM(y = 'yes') AS clientes_que_contrataram
FROM lab_lakehouse.campanha_dinamica_csv;

-- Veja cinco linhas antes da chegada do segundo arquivo.
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_dinamica_csv LIMIT 5;

-- 2.4 Envie part_2.csv para dynamic/csv/ no mesmo bucket, ao lado de part_1.csv.
-- Arquivo local: dados/lakehouse/bank_lab_5col_part_2.csv (disponível no GitHub do lab).
-- Na Console OCI, escolha o bucket lab_lakehouse e o objeto dynamic/csv/part_2.csv.
-- Atualize a MESMA tabela: a rotina reutiliza o prefixo salvo na carga inicial.
-- Não passe engine_attribute no refresh incremental.
CALL sys.HEATWAVE_LOAD(
  JSON_ARRAY(JSON_OBJECT(
    'db_name','lab_lakehouse',
    'tables',JSON_ARRAY('campanha_dinamica_csv')
  )),
  JSON_OBJECT('mode','normal','refresh_external_tables',true,'output','compact'));

-- Após incluir a parte 2, confira os 4.521 registros e os 521 clientes que contrataram.
SELECT COUNT(*) AS registros_carregados,
       SUM(y = 'yes') AS clientes_que_contrataram
FROM lab_lakehouse.campanha_dinamica_csv;

-- Veja cinco linhas da tabela após o refresh incremental.
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_dinamica_csv LIMIT 5;

-- 2.5 CSV automático: informe o arquivo e deixe a rotina criar as colunas.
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

-- Simule a inferência de colunas do arquivo CSV automático.
CALL sys.HEATWAVE_LOAD(@csv_automatico,
  JSON_OBJECT('mode','dryrun','output','compact'));

-- Crie e carregue a tabela inferida do arquivo CSV.
CALL sys.HEATWAVE_LOAD(@csv_automatico,
  JSON_OBJECT('mode','normal','output','compact'));

-- Conte as linhas da tabela CSV criada automaticamente.
SELECT COUNT(*) AS linhas FROM lab_lakehouse.campanha_automatica_csv;

-- Veja cinco registros da tabela CSV automática.
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_automatica_csv LIMIT 5;

-- 2.6 Parquet manual: mesmo conjunto, formato diferente.
CREATE EXTERNAL TABLE lab_lakehouse.campanha_manual_parquet (
  age BIGINT, job LONGTEXT, marital LONGTEXT, balance BIGINT, y LONGTEXT
)
FILE_FORMAT = (FORMAT parquet)
FILES = (URI 'oci://lab_lakehouse@idi1o0a010nx/manual/bank.parquet');

-- Carregue a tabela externa Parquet no cluster analítico.
ALTER TABLE lab_lakehouse.campanha_manual_parquet SECONDARY_LOAD;

-- Confira linhas, saldo somado e adesões no Parquet carregado.
SELECT COUNT(*) AS linhas, SUM(balance) AS saldo_total,
       SUM(y='yes') AS adesoes
FROM lab_lakehouse.campanha_manual_parquet;

-- Veja cinco registros e os cinco campos importados do Parquet.
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_manual_parquet LIMIT 5;

-- 2.7 Parquet em duas partes: comece somente com part_1 (2.260 linhas).
-- Ambos os arquivos podem estar no bucket: este URI cita apenas a parte 1.
SET @parquet_parte_1 = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_dinamica_parquet',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','parquet'),
      'file',JSON_ARRAY(JSON_OBJECT(
        'uri','oci://lab_lakehouse@idi1o0a010nx/dynamic/parquet/part_1.parquet'
      ))
    )
  ))
));

-- Simule a criação e carga da tabela somente com a parte 1.
CALL sys.HEATWAVE_LOAD(@parquet_parte_1,
  JSON_OBJECT('mode','dryrun','output','compact'));

-- Crie e carregue a tabela Parquet com a primeira parte.
CALL sys.HEATWAVE_LOAD(@parquet_parte_1,
  JSON_OBJECT('mode','normal','output','compact'));

-- Após a parte 1, confira os 2.260 registros e os 271 clientes que contrataram.
SELECT COUNT(*) AS registros_carregados,
       SUM(y = 'yes') AS clientes_que_contrataram
FROM lab_lakehouse.campanha_dinamica_parquet;

-- 2.8 Acrescente part_2 à mesma tabela Parquet.
-- Repita os dois URIs para definir o conjunto completo de arquivos desejado.
-- O aviso "Overriding stored engine attribute" é esperado nesta atualização.
SET @parquet_duas_partes = JSON_ARRAY(JSON_OBJECT(
  'db_name','lab_lakehouse',
  'tables',JSON_ARRAY(JSON_OBJECT(
    'table_name','campanha_dinamica_parquet',
    'engine_attribute',JSON_OBJECT(
      'dialect',JSON_OBJECT('format','parquet'),
      'file',JSON_ARRAY(
        JSON_OBJECT('uri','oci://lab_lakehouse@idi1o0a010nx/dynamic/parquet/part_1.parquet'),
        JSON_OBJECT('uri','oci://lab_lakehouse@idi1o0a010nx/dynamic/parquet/part_2.parquet')
      )
    )
  ))
));

-- Atualize a tabela externa para incluir a segunda parte.
CALL sys.HEATWAVE_LOAD(@parquet_duas_partes,
  JSON_OBJECT('mode','normal','refresh_external_tables',true,
              'output','compact'));

-- Após incluir a parte 2, confira os 4.521 registros e os 521 clientes que contrataram.
SELECT COUNT(*) AS registros_carregados,
       SUM(y = 'yes') AS clientes_que_contrataram
FROM lab_lakehouse.campanha_dinamica_parquet;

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

-- Simule a inferência de colunas do arquivo Parquet automático.
CALL sys.HEATWAVE_LOAD(@parquet_automatico,
  JSON_OBJECT('mode','dryrun','output','compact'));

-- Crie e carregue a tabela inferida do arquivo Parquet.
CALL sys.HEATWAVE_LOAD(@parquet_automatico,
  JSON_OBJECT('mode','normal','output','compact'));

-- Conte as linhas da tabela Parquet criada automaticamente.
SELECT COUNT(*) AS linhas FROM lab_lakehouse.campanha_automatica_parquet;

-- Veja cinco registros da tabela Parquet automática.
SELECT age, job, marital, balance, y
FROM lab_lakehouse.campanha_automatica_parquet LIMIT 5;

-- 2.10 Confira status e equivalência dos seis caminhos.
SELECT i.table_name, r.load_status, r.load_progress, r.nrows
FROM performance_schema.rpd_table_id AS i
JOIN performance_schema.rpd_tables AS r USING (id)
WHERE i.schema_name='lab_lakehouse'
ORDER BY i.table_name;

-- Compare contagem, saldo e adesões entre as seis tabelas externas.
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

-- Ao reiniciar o módulo, remova apenas as tabelas geradas neste laboratório.
DROP TABLE IF EXISTS laboratorio_clima_guiado.previsoes;
DROP TABLE IF EXISTS laboratorio_clima_guiado.treino;
DROP TABLE IF EXISTS laboratorio_clima_guiado.teste;
DROP TABLE IF EXISTS laboratorio_clima_guiado.leituras;

-- Desligue o RAPID enquanto prepara a amostra no InnoDB.
SET SESSION use_secondary_engine=OFF;

-- Extraia uma amostra de weatherdata com a classe weather_label.
CREATE TABLE laboratorio_clima_guiado.leituras AS
SELECT log_date, time, station, temp, humidity, airpressure,
       wind, winddirection, CAST(weather AS CHAR(32)) AS weather_label
FROM airportdb.weatherdata
WHERE weather IS NOT NULL
  AND log_date IS NOT NULL AND time IS NOT NULL AND station IS NOT NULL
  AND MOD(TO_DAYS(log_date)*24 + HOUR(time) + station, 401)=0;

-- Restaure ON para permitir o uso do mecanismo secundário.
SET SESSION use_secondary_engine=ON;

-- 3.2 Separe treino e teste sem compartilhar as mesmas medições.
CREATE TABLE laboratorio_clima_guiado.treino AS
SELECT temp, humidity, airpressure, wind, winddirection, weather_label
FROM laboratorio_clima_guiado.leituras
WHERE MOD(CRC32(CONCAT(log_date,' ',time,' ',station)),5)<>0;

-- Reserve uma parte disjunta da amostra para testar o modelo.
CREATE TABLE laboratorio_clima_guiado.teste AS
SELECT temp, humidity, airpressure, wind, winddirection, weather_label
FROM laboratorio_clima_guiado.leituras
WHERE MOD(CRC32(CONCAT(log_date,' ',time,' ',station)),5)=0;

-- Conte as observações usadas para treinar o classificador.
SELECT COUNT(*) AS linhas_treino FROM laboratorio_clima_guiado.treino;

-- Conte as observações reservadas para testar o classificador.
SELECT COUNT(*) AS linhas_teste FROM laboratorio_clima_guiado.teste;

-- Veja quantos exemplos de cada classe existem no treino.
SELECT weather_label, COUNT(*) AS linhas
FROM laboratorio_clima_guiado.treino
GROUP BY weather_label ORDER BY linhas DESC;

-- 3.3 Crie um nome único e treine. Aguarde ML_TRAIN terminar.
SHOW GLOBAL STATUS LIKE 'rapid_ml_status';

-- Crie um identificador único para esta execução do treinamento.
SET @modelo_clima_guiado = CONCAT(
  'modelo_clima_guiado_', DATE_FORMAT(NOW(6),'%Y%m%d_%H%i%s_%f')
);

-- Exiba o identificador que será usado nas etapas seguintes.
SELECT @modelo_clima_guiado AS identificador_do_modelo;

-- Treine o classificador e aguarde a rotina terminar.
CALL sys.ML_TRAIN(
  'laboratorio_clima_guiado.treino', 'weather_label',
  JSON_OBJECT('task','classification'), @modelo_clima_guiado
);

-- 3.4 Confirme Ready no catálogo e carregue o modelo para inferência.
-- Se a conexão caiu, recupere o último modelo pronto deste treino.
SET @modelo_clima_guiado = CAST(COALESCE(
  @modelo_clima_guiado,
  (SELECT model_handle
   FROM ML_SCHEMA_admin.MODEL_CATALOG
   WHERE train_table_name='laboratorio_clima_guiado.treino'
     AND JSON_UNQUOTE(JSON_EXTRACT(model_metadata,'$.status'))='Ready'
   ORDER BY model_id DESC LIMIT 1)
) AS CHAR CHARACTER SET utf8mb4);

SELECT model_id, model_handle, model_type, train_table_name,
       JSON_UNQUOTE(JSON_EXTRACT(model_metadata,'$.status')) AS estado
FROM ML_SCHEMA_admin.MODEL_CATALOG
WHERE model_handle=@modelo_clima_guiado;

-- Carregue o modelo treinado na memória para fazer previsões.
CALL sys.ML_MODEL_LOAD(@modelo_clima_guiado,NULL);

-- 3.5 Consulte a legenda dos códigos e faça previsões.
-- weather_label e Prediction usam os códigos do ENUM weather de airportdb.
-- A origem define nove classes; a amostra atual de treino não contém o código 7.
SELECT codigo, classe_original, significado_pt
FROM (
  SELECT 1 AS codigo, 'Nebel-Schneefall' AS classe_original,
         'Neblina e neve' AS significado_pt
  UNION ALL SELECT 2, 'Schneefall', 'Neve'
  UNION ALL SELECT 3, 'Regen', 'Chuva'
  UNION ALL SELECT 4, 'Regen-Schneefall', 'Chuva e neve'
  UNION ALL SELECT 5, 'Nebel-Regen', 'Neblina e chuva'
  UNION ALL SELECT 6, 'Nebel-Regen-Gewitter', 'Neblina, chuva e trovoada'
  UNION ALL SELECT 7, 'Gewitter', 'Trovoada'
  UNION ALL SELECT 8, 'Nebel', 'Neblina'
  UNION ALL SELECT 9, 'Regen-Gewitter', 'Chuva e trovoada'
) AS legenda
ORDER BY codigo;

-- Preveja uma observação nova; Prediction é o código da classe prevista.
SELECT JSON_PRETTY(sys.ML_PREDICT_ROW(
  JSON_OBJECT('temp',12,'humidity',92,'airpressure',1007,
              'wind',3.2,'winddirection',180),
  @modelo_clima_guiado,NULL
)) AS previsao_chuva;

-- Compare três observações; os nomes dos cenários não são o resultado previsto.
WITH cenarios AS (
  SELECT 'Chuva' AS cenario, 12.0 AS temp, 92.0 AS humidity,
         1007.0 AS airpressure, 3.2 AS wind, 180 AS winddirection
  UNION ALL SELECT 'Neve', -7.9, 91, 1042, 15, 60
  UNION ALL SELECT 'Neblina', -0.4, 99, 1024, 6, 262
)
SELECT cenario, temp, humidity,
       JSON_UNQUOTE(JSON_EXTRACT(sys.ML_PREDICT_ROW(
         JSON_OBJECT('temp',temp,'humidity',humidity,
                     'airpressure',airpressure,'wind',wind,
                     'winddirection',winddirection),
         @modelo_clima_guiado,NULL
       ),'$.Prediction')) AS classe_prevista
FROM cenarios;

-- 3.6 Preveja todas as linhas reservadas para teste.
CALL sys.ML_PREDICT_TABLE(
  'laboratorio_clima_guiado.teste', @modelo_clima_guiado,
  'laboratorio_clima_guiado.previsoes', NULL
);

-- Confira quantas linhas receberam previsão em lote.
SELECT COUNT(*) AS linhas_previstas
FROM laboratorio_clima_guiado.previsoes;

-- Veja a distribuição de todas as classes previstas no lote.
SELECT Prediction AS classe_prevista, COUNT(*) AS linhas
FROM laboratorio_clima_guiado.previsoes
GROUP BY Prediction ORDER BY linhas DESC;

-- Mostre um exemplo de cada classe, com a classe real ao lado.
WITH amostras AS (
  SELECT weather_label AS classe_real, Prediction AS classe_prevista,
         temp, humidity,
         ROW_NUMBER() OVER (PARTITION BY Prediction
                            ORDER BY temp,humidity) AS posicao
  FROM laboratorio_clima_guiado.previsoes
)
SELECT classe_real, classe_prevista, temp, humidity
FROM amostras WHERE posicao=1 ORDER BY classe_prevista;

-- 3.7 Meça acurácia e veja a importância global dos atributos.
CALL sys.ML_SCORE(
  'laboratorio_clima_guiado.teste', 'weather_label',
  @modelo_clima_guiado, 'accuracy', @acuracia_clima_guiado, NULL
);

-- Mostre a acurácia calculada sobre o conjunto de teste.
SELECT @acuracia_clima_guiado AS acuracia;

-- Leia a importância global das variáveis registrada no catálogo.
SELECT JSON_PRETTY(JSON_EXTRACT(
  model_explanation,'$.permutation_importance'
)) AS importancia_das_colunas
FROM ML_SCHEMA_admin.MODEL_CATALOG
WHERE model_handle=@modelo_clima_guiado;

-- ==========================================================================
-- 4. VETORIZAÇÃO E RAG | perguntar ao documento em português
-- Documentação: https://dev.mysql.com/doc/heatwave/en/mys-hwgenai-vector-store-load.html
-- ==========================================================================

-- 4.1 Use o mesmo schema e a mesma tabela vetorial do roteiro original.
CREATE SCHEMA IF NOT EXISTS lab_rag;

-- Se a tabela já estiver pronta, pule a carga e 4.2 e siga em 4.3.
-- Se houver uma carga em andamento, acompanhe-a em 4.2; não inicie outra.
-- Se a conexão cair após VECTOR_STORE_LOAD, retome em 4.2: a tarefa continua.
-- CREATE SCHEMA IF NOT EXISTS não torna a vetorização repetível.
-- Para vetorizar de novo, planeje a recriação da tabela compartilhada.
-- A exclusão abaixo afeta os dois roteiros; execute somente quando decidir refazer:
-- DROP TABLE IF EXISTS lab_rag.guia_campanha_vetores;

-- Envie o TXT do Object Storage para segmentação e vetorização.
CALL sys.VECTOR_STORE_LOAD(
  'oci://lab_rag@idi1o0a010nx/guia_campanha_bancaria.txt',
  JSON_OBJECT(
    'schema_name','lab_rag',
    'table_name','guia_campanha_vetores',
    'language','pt',
    'formats',JSON_ARRAY('txt'),
    'embed_model_id','multilingual-e5-small',
    'description','Guia em português da campanha bancária',
    'task_name','Carga do guia da campanha bancária',
    'chunking',JSON_OBJECT('split_by','paragraph','max',160,
                           'by','words','overlap',20)
  )
);

-- 4.2 Aguarde a tarefa acima terminar. Repita este SELECT até COMPLETED/100.
-- Localize a tarefa mais recente com o nome usado neste módulo.
SET @tarefa_rag = (
  SELECT tarefa.id
  FROM JSON_TABLE(mysql_tasks.task_status_list('GenAI_Load',0,50),
    '$[*]' COLUMNS(id VARCHAR(36) PATH '$.id',
                   nome VARCHAR(255) PATH '$.name')) AS tarefa
  WHERE tarefa.nome='Carga do guia da campanha bancária'
  LIMIT 1
);

-- Exiba o identificador da tarefa assíncrona encontrado.
SELECT @tarefa_rag AS id_da_tarefa;

-- Acompanhe estado e progresso; avance após COMPLETED e 100%.
SELECT JSON_UNQUOTE(JSON_EXTRACT(
         mysql_tasks.task_status_brief(@tarefa_rag),'$.status')) AS estado,
       JSON_EXTRACT(
         mysql_tasks.task_status_brief(@tarefa_rag),'$.progress') AS progresso;

-- 4.3 Inspecione os segmentos criados e a dimensão dos vetores.
DESCRIBE lab_rag.guia_campanha_vetores;

-- Conte os segmentos gerados a partir do documento.
SELECT COUNT(*) AS segmentos FROM lab_rag.guia_campanha_vetores;

-- Veja trechos de exemplo e a dimensão dos vetores armazenados.
SELECT segment_number, LEFT(segment,180) AS trecho,
       VECTOR_DIM(segment_embedding) AS dimensoes
FROM lab_rag.guia_campanha_vetores
ORDER BY segment_number LIMIT 5;

-- 4.4 Gere o vetor de uma pergunta e encontre os trechos mais próximos.
-- Após reconectar, refaça este SET antes de consultar as distâncias.
SET @vetor_pergunta = sys.ML_EMBED_ROW(
  'O que significa pdays igual a menos um?',
  JSON_OBJECT('model_id','multilingual-e5-small')
);

-- Confira a dimensão do vetor gerado para a pergunta.
SELECT VECTOR_DIM(@vetor_pergunta) AS dimensoes;

-- Ordene trechos por distância cosseno; menor valor indica maior proximidade.
SELECT segment_number, LEFT(segment,180) AS trecho,
       ROUND(DISTANCE(segment_embedding,@vetor_pergunta,'COSINE'),4)
         AS distancia
FROM lab_rag.guia_campanha_vetores
ORDER BY distancia LIMIT 5;

-- 4.5 Pergunte ao documento; o segundo argumento recebe a resposta JSON.
-- Liste os modelos de geração disponíveis neste DB System.
SELECT model_id, provider, default_model
FROM sys.ML_SUPPORTED_LLMS
WHERE JSON_CONTAINS(capabilities,JSON_QUOTE('GENERATION'))
ORDER BY default_model DESC, model_id;

-- Se o driver do DBeaver mostrar S1009 para o parâmetro OUT, execute apenas este
-- bloco como script nativo no cliente MySQL local ou use o MySQL Workbench.
-- Após reconectar, refaça este CALL antes de consultar @resposta_rag.
CALL sys.ML_RAG(
  'Responda em português: o que representa y e quantos clientes aderiram na amostra?',
  @resposta_rag,
  JSON_OBJECT(
    'vector_store',JSON_ARRAY('lab_rag.guia_campanha_vetores'),
    'n_citations',3,
    'model_options',JSON_OBJECT('language','pt')
  )
);

-- Mostre o texto da resposta e a quantidade de citações retornadas.
SELECT JSON_UNQUOTE(JSON_EXTRACT(@resposta_rag,'$.text')) AS resposta,
       JSON_LENGTH(JSON_EXTRACT(@resposta_rag,'$.citations'))
         AS quantidade_de_citacoes;

-- Confira os trechos citados que sustentam a resposta.
SELECT cit.ordem, LEFT(cit.trecho,180) AS trecho,
       ROUND(cit.distancia,4) AS distancia
FROM JSON_TABLE(@resposta_rag,'$.citations[*]'
  COLUMNS(ordem FOR ORDINALITY,
          trecho VARCHAR(2000) PATH '$.segment',
          distancia DOUBLE PATH '$.distance')) AS cit;

SELECT JSON_UNQUOTE(JSON_EXTRACT(@resposta_rag, '$.text')) AS resposta;

-- ==========================================================================
-- 5. LIMPEZA OPCIONAL | execute somente depois de conferir os resultados
-- Execute apenas para objetos que você criou com os módulos 2, 3 e 4 acima.
-- Deixe comentado para manter as tabelas e o modelo disponíveis para demonstração.
-- ==========================================================================

-- Descarregue o modelo da memória, se não precisar mais de previsões.
-- CALL sys.ML_MODEL_UNLOAD(@modelo_clima_guiado);

-- Remova do catálogo apenas o modelo criado nesta execução.
-- DELETE FROM ML_SCHEMA_admin.MODEL_CATALOG
-- WHERE model_handle=@modelo_clima_guiado
--   AND train_table_name='laboratorio_clima_guiado.treino';

-- Confirme a exclusão do modelo no catálogo.
-- COMMIT;

-- Remova a tabela com as previsões em lote.
-- DROP TABLE laboratorio_clima_guiado.previsoes;

-- Remova os dados reservados para teste.
-- DROP TABLE laboratorio_clima_guiado.teste;

-- Remova os dados usados no treinamento.
-- DROP TABLE laboratorio_clima_guiado.treino;

-- Remova a amostra de leituras meteorológicas.
-- DROP TABLE laboratorio_clima_guiado.leituras;

-- A tabela vetorial é compartilhada pelos dois roteiros.
-- Remova somente se decidir refazer a vetorização e não houver uso em andamento.
-- DROP TABLE lab_rag.guia_campanha_vetores;

-- Remova a tabela externa CSV criada manualmente.
-- DROP TABLE lab_lakehouse.campanha_manual_csv;

-- Remova a tabela externa Parquet criada manualmente.
-- DROP TABLE lab_lakehouse.campanha_manual_parquet;

-- Remova a tabela CSV criada com as duas partes.
-- DROP TABLE lab_lakehouse.campanha_dinamica_csv;

-- Remova a tabela Parquet criada a partir do prefixo.
-- DROP TABLE lab_lakehouse.campanha_dinamica_parquet;

-- Remova a tabela CSV criada por inferência automática.
-- DROP TABLE lab_lakehouse.campanha_automatica_csv;

-- Remova a tabela Parquet criada por inferência automática.
-- DROP TABLE lab_lakehouse.campanha_automatica_parquet;
