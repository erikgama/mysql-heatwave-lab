#!/usr/bin/env python3
"""Extrai os blocos SQL do guia Word, preservando a ordem do laboratório."""

from pathlib import Path
from textwrap import wrap
from xml.etree import ElementTree
from zipfile import ZipFile


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs" / "Laboratorio_MySQL_HeatWave.docx"
TARGET = ROOT / "sql" / "laboratorio.sql"
W = "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}"


def paragraphs():
    with ZipFile(SOURCE) as archive:
        root = ElementTree.fromstring(archive.read("word/document.xml"))
    for paragraph in root.iter(W + "p"):
        style_element = paragraph.find(W + "pPr/" + W + "pStyle")
        style = style_element.get(W + "val") if style_element is not None else "Normal"
        pieces = []
        for element in paragraph.iter():
            if element.tag == W + "t":
                pieces.append(element.text or "")
            elif element.tag == W + "br":
                pieces.append("\n")
            elif element.tag == W + "tab":
                pieces.append("\t")
        value = "".join(pieces).strip()
        if value:
            yield style, value


def short_explanation(value):
    value = " ".join(value.removeprefix("O que faz:").split())
    first = value.split(". ", 1)[0].rstrip(".")
    return first + "." if first else ""


def rag_generation_sql(output_variable):
    """Complementa o Word com a orientação temporal validada no laboratório."""
    return f"""-- Altere somente a pergunta e refaça os SETs antes de cada chamada.
SET @pergunta_rag =
  'Quantos registros têm y igual a yes na amostra bank.csv?';

SET @instrucoes_rag = CONCAT(
  'Responda em português somente com base nos trechos recuperados. ',
  'Preserve os períodos de referência e não faça inferências que o documento não sustenta. ',
  'Ao explicar pdays = -1, escreva explicitamente: ausência de contato em campanhas anteriores. ',
  'O número de contatos na campanha atual é informado por campaign, não por pdays. ',
  'Não afirme que pdays = -1 significa primeiro contato na campanha atual. ',
  'Se não houver evidência, diga que não é possível concluir.'
);

-- A busca usa só a pergunta; as instruções não alteram os trechos recuperados.
SET @embedding_pergunta_rag = sys.ML_EMBED_ROW(
  @pergunta_rag, JSON_OBJECT('model_id','multilingual-e5-small')
);

SET @opcoes_rag = JSON_OBJECT(
  'vector_store',JSON_ARRAY('lab_rag.guia_campanha_vetores'),
  'n_citations',3,
  'embed_model_id','multilingual-e5-small',
  'query_embedding',TO_BASE64(@embedding_pergunta_rag),
  'model_options',JSON_OBJECT('model_id','llama3.1-8b-instruct-v1','language','pt','temperature',0)
);

CALL sys.ML_RAG(
  CONCAT(@instrucoes_rag,CHAR(10),'Pergunta: ',@pergunta_rag),
  {output_variable}, @opcoes_rag
);"""


def main():
    entries = list(paragraphs())
    lines = [
        "-- LABORATÓRIO MYSQL HEATWAVE | extração do Word com orientações RAG atualizadas",
        "-- Execute os blocos na ordem, aguardando o término das cargas e do treino.",
        "-- Os comandos OCI CLI e os arquivos do Object Storage estão no README.",
        "-- Mantenha a mesma conexão para variáveis @ e relatórios da sessão.",
        "",
    ]
    section = ""
    for index, (style, value) in enumerate(entries):
        if style in {"Heading1", "Heading2"}:
            section = value
        if style != "LabCaption":
            continue
        code = []
        explanation = ""
        for next_style, next_value in entries[index + 1 :]:
            if next_style in {"LabCaption", "Heading1", "Heading2"}:
                break
            if next_style == "SQLCode" and set(next_value) != {"-"}:
                code.append(next_value)
            elif next_style == "LabGuide" and next_value.startswith("O que faz:"):
                explanation = short_explanation(next_value)
        if not code or value.lower().startswith("terminal"):
            continue
        if code[0].startswith(("oci ", "cd ")):
            continue
        if value.startswith("SQL RAG-08"):
            code = [rag_generation_sql("@rag_resposta") +
                    "\n\nSELECT JSON_PRETTY(@rag_resposta) AS resposta_e_fontes;"]
        elif value.startswith("SQL RAG-09"):
            code = [rag_generation_sql("@resposta_rag") +
                    "\n\nSELECT JSON_PRETTY(@resposta_rag) AS resultado;"]
        if section:
            lines.extend(["-- " + "=" * 72, "-- " + section, "-- " + "=" * 72, ""])
            section = ""
        lines.append("-- " + value)
        if explanation:
            lines.extend("-- " + part for part in wrap(explanation, 85))
        if any("CALL sys.VECTOR_STORE_LOAD(" in paragraph for paragraph in code):
            lines.extend([
                "-- Os dois roteiros usam a mesma tabela lab_rag.guia_campanha_vetores.",
                "-- Se ela já estiver pronta, pule RAG-02 e RAG-03 e siga em RAG-04.",
                "-- Se houver uma carga em andamento, acompanhe-a em RAG-03; não inicie outra.",
                "-- CREATE SCHEMA IF NOT EXISTS não torna a vetorização repetível.",
                "-- Para vetorizar de novo, planeje a recriação da tabela compartilhada;",
                "-- isso afeta os dois roteiros. Nenhuma exclusão RAG é automática.",
            ])
        reference_only = "não execute" in value.lower() or "somente referência" in value.lower()
        previous = ""
        for paragraph in code:
            if previous:
                lines.append("") if previous.rstrip().endswith(";") else None
            lines.append("\n".join("-- " + line for line in paragraph.splitlines()) if reference_only else paragraph)
            previous = paragraph
        lines.append("")
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")
    print(f"Criado {TARGET} com {len(lines)} linhas de blocos")


if __name__ == "__main__":
    main()
