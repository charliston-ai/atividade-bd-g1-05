# Atividade Teórica — Usuários Especialistas, IA e Distribuição Segura de Dados

Repositório da atividade teórica da disciplina **Banco de Dados 2026**.

- **Aluno(s):** Charliston Alves de Amorim
- **Grupo:** G1-05
- **Turma:** Banco de Dados 2026
- **Data:** 19/08/2026

## Conteúdo

| Arquivo | Descrição |
|---|---|
| [`ATIVIDADE-teorica-ia-dba-grupo-G1-05-amorim.md`](ATIVIDADE-teorica-ia-dba-grupo-G1-05-amorim.md) | Entrega principal da atividade |
| [`sql/validacao-postgresql-g1-05.sql`](sql/validacao-postgresql-g1-05.sql) | Script de validação executado em PostgreSQL 16.14 |
| [`AUDITORIA.md`](AUDITORIA.md) | Registro da verificação de fontes e da correção de erros encontrados |

## Tema

O trabalho analisa como garantir a distribuição segura de dados em um SGBD PostgreSQL quando
usuários especialistas passam a gerar consultas SQL com auxílio de Inteligência Artificial
generativa, sem a mediação de programadores.

**Tese central:** a segurança do dado deve ser aplicada no servidor de banco de dados, e não no
prompt. Restrições implementadas na camada do modelo de linguagem são probabilísticas e
contornáveis; restrições implementadas por `GRANT`/`REVOKE`, *views*, *Row Level Security*,
`statement_timeout` e auditoria são determinísticas e verificáveis.

## Reprodução dos exemplos

Os comandos SQL do trabalho foram executados e verificados. Para reproduzir:

```bash
# subir uma instância de teste
initdb -D /tmp/pgdata -A trust
pg_ctl -D /tmp/pgdata -o "-p 5433" start

# executar o script de validação
psql -p 5433 -d postgres -f sql/validacao-postgresql-g1-05.sql
```

Os resultados observados estão registrados na seção 2.4 do documento principal.

## Fontes

A seção 3 do documento lista apenas fontes efetivamente consultadas e verificadas. Obras conhecidas
da área que não foram acessadas diretamente durante a elaboração foram deliberadamente omitidas, em
vez de citadas por reputação.
