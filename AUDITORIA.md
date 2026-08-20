# Registro de auditoria das fontes e dos exemplos

Este documento registra o processo de verificação aplicado ao trabalho, em coerência com a
orientação do enunciado de que o grupo deve revisar as respostas geradas por IA e corrigir
possíveis imprecisões — "assim como o DBA audita as consultas geradas pela IA no cenário proposto".

## 1. Fontes removidas por não terem sido consultadas diretamente

Foram retiradas da versão final todas as obras citadas apenas por reputação:

| Fonte | Motivo da remoção |
|---|---|
| Elmasri & Navathe | Não consultada; atribuições de capítulo não verificadas |
| C. J. Date | Citada por reputação, não consultada |
| Saltzer & Schroeder (1975) | Dados bibliográficos não conferidos na fonte |
| ABNT NBR ISO/IEC 27002:2022 | Existência da versão ABNT não confirmada |
| NIST AI RMF 1.0 | Não consultado |
| Caso Samsung (2023) | Sem documento primário; substituído por análise própria |
| Cafegeek, seções 4.1 e 6.4 | Páginas não abertas pelo grupo |

## 2. Correções bibliográficas

- Elmasri & Navathe: ano corrigido de 2019 para 2018 (dado CIP) antes da remoção
- Silberschatz: editora corrigida de "LTC/GEN" para "LTC"; acrescentados ISBNs
- ANPD: designação completa da Nota Técnica nº 12/2025/CON1/CGN/ANPD, com data e processo SEI

## 3. Erros técnicos encontrados na execução

Os dois erros abaixo não seriam detectáveis pela leitura do código — apareceram apenas ao rodar
os comandos em uma instância real de PostgreSQL 16.14.

### 3.1 Parâmetros de sessão não são herdados por papel de grupo

A versão inicial aplicava `statement_timeout`, `work_mem` e `default_transaction_read_only` ao papel
`papel_analista_comercial`, que é `NOLOGIN`. Comprovou-se que `ALTER ROLE ... SET` só produz efeito
quando o papel é o papel de login da sessão. Definindo `999s` no grupo e conectando com o usuário
membro, o valor efetivo permaneceu `45s`, do papel de login.

**Correção:** parâmetros movidos para os papéis de login.

### 3.2 Mensagem de erro incorreta e `GRANT` por coluna incompleto

Afirmava-se que o acesso negado retornaria `permission denied for table clientes`. O erro observado
foi `permission denied for schema vendas`, pois a verificação de esquema precede a de tabela. Além
disso, o `GRANT` em nível de coluna não funcionava sem `GRANT USAGE ON SCHEMA`.

**Correção:** ambas as mensagens documentadas na seção 2.1, e `GRANT USAGE` acrescentado ao exemplo.

## 4. Ajuste de leitura jurídica

O art. 38 da LGPD prevê que a ANPD **pode determinar** ao controlador a elaboração do relatório de
impacto — não se trata de obrigação automática. O texto foi reescrito para apresentar o RIPD como
recomendação do grupo, e não como exigência legal incondicionada.

## 5. Verificado e mantido

Slides oficiais do Capítulo 1 (lidos integralmente, com números de slide); páginas 64, 65, 67 e
69-70 de Paixão-Cortes; autoria e datas do material do curso; lista OWASP Top 10 for LLM
Applications 2025 v2.0; ANPD Radar Tecnológico nº 3; artigos da LGPD; comportamento de
`security_barrier`, `security_invoker`, `FORCE ROW LEVEL SECURITY` e `BYPASSRLS`.
