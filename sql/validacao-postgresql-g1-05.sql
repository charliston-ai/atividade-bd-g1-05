\set ON_ERROR_STOP on
CREATE DATABASE empresa;
\c empresa

CREATE SCHEMA vendas;
CREATE TABLE vendas.clientes (
    id_cliente             serial PRIMARY KEY,
    nome_fantasia          varchar(80) NOT NULL,
    cpf                    char(11)    NOT NULL,
    endereco               varchar(120),
    telefone               varchar(20),
    uf                     char(2),
    cidade                 varchar(60),
    segmento               varchar(40),
    data_cadastro          timestamp DEFAULT now(),
    ativo                  boolean DEFAULT true,
    consentimento_marketing boolean DEFAULT true,
    data_exclusao          date
);
CREATE TABLE vendas.pedidos (
    id_pedido   serial PRIMARY KEY,
    id_cliente  int REFERENCES vendas.clientes(id_cliente),
    data_pedido timestamp,
    valor_total numeric(12,2),
    situacao    varchar(20),
    uf          char(2)
);
CREATE TABLE vendas.itens (
    id_item   serial PRIMARY KEY,
    id_pedido int REFERENCES vendas.pedidos(id_pedido),
    valor     numeric(12,2)
);

INSERT INTO vendas.clientes (nome_fantasia, cpf, endereco, telefone, uf, cidade, segmento)
VALUES ('Padaria Aurora','12345678901','Rua A, 10','69900001','RO','Porto Velho','Varejo'),
       ('Mercado Norte','98765432100','Rua B, 20','69900002','RO','Ji-Paraná','Varejo');
INSERT INTO vendas.pedidos (id_cliente, data_pedido, valor_total, situacao, uf)
VALUES (1,'2026-06-10',1000.00,'CONCLUIDO','RO'),
       (1,'2026-07-15', 500.00,'CONCLUIDO','RO'),
       (2,'2026-07-20', 300.00,'CONCLUIDO','RO');
INSERT INTO vendas.itens (id_pedido, valor)
VALUES (1,600),(1,400),(2,500),(3,300);

-- ===== 1.4.1 Menor privilegio =====
REVOKE ALL   ON SCHEMA  public FROM PUBLIC;
REVOKE ALL   ON DATABASE empresa FROM PUBLIC;
ALTER DEFAULT PRIVILEGES IN SCHEMA vendas REVOKE ALL ON TABLES FROM PUBLIC;

-- ===== 1.4.2 Camada semantica =====
CREATE SCHEMA analitico;
CREATE OR REPLACE VIEW analitico.vw_clientes_visiveis
WITH (security_barrier = true) AS
SELECT c.id_cliente,
       c.nome_fantasia,
       regexp_replace(c.cpf, '^(\d{3})\d{6}(\d{2})$', '\1.***.***-\2') AS cpf_mascarado,
       c.uf, c.cidade, c.segmento,
       date_trunc('month', c.data_cadastro)::date AS mes_cadastro
FROM vendas.clientes AS c
WHERE c.ativo IS TRUE
  AND c.consentimento_marketing IS TRUE
  AND c.data_exclusao IS NULL;

COMMENT ON VIEW analitico.vw_clientes_visiveis IS 'Camada semantica de clientes.';

CREATE OR REPLACE VIEW analitico.vw_vendas_por_cliente_mes AS
SELECT p.id_cliente,
       date_trunc('month', p.data_pedido)::date AS mes,
       count(DISTINCT p.id_pedido) AS qtd_pedidos,
       sum(p.valor_total)          AS valor_total
FROM vendas.pedidos p
WHERE p.situacao = 'CONCLUIDO'
GROUP BY 1,2;

-- ===== 1.4.3 Roles =====
CREATE ROLE papel_analista_comercial NOLOGIN;
GRANT  USAGE  ON SCHEMA analitico TO papel_analista_comercial;
GRANT  SELECT ON analitico.vw_clientes_visiveis      TO papel_analista_comercial;
GRANT  SELECT ON analitico.vw_vendas_por_cliente_mes TO papel_analista_comercial;
GRANT  SELECT (id_cliente, cidade, uf, segmento) ON vendas.clientes TO papel_analista_comercial;
REVOKE CREATE ON SCHEMA public FROM papel_analista_comercial;

CREATE ROLE joao_pereira LOGIN CONNECTION LIMIT 3 VALID UNTIL '2026-12-31';
GRANT papel_analista_comercial TO joao_pereira;
GRANT CONNECT ON DATABASE empresa TO joao_pereira;

-- ===== 1.4.4 Limites no papel de LOGIN =====
ALTER ROLE joao_pereira SET statement_timeout               = '45s';
ALTER ROLE joao_pereira SET idle_in_transaction_session_timeout = '60s';
ALTER ROLE joao_pereira SET lock_timeout                    = '5s';
ALTER ROLE joao_pereira SET work_mem                        = '32MB';
ALTER ROLE joao_pereira SET default_transaction_read_only   = on;
ALTER ROLE joao_pereira SET search_path                     = 'analitico';

-- ===== RLS =====
ALTER TABLE vendas.pedidos ENABLE ROW LEVEL SECURITY;
ALTER TABLE vendas.pedidos FORCE  ROW LEVEL SECURITY;
CREATE POLICY politica_regional ON vendas.pedidos
    FOR SELECT TO papel_analista_comercial
    USING (uf = current_setting('app.uf_do_usuario', true));

-- ===== Auditoria de permissoes (1.5.b) =====
\echo '--- TESTE A: grants diretos em tabelas-base ---'
SELECT grantee, table_schema, table_name, privilege_type
FROM   information_schema.role_table_grants
WHERE  table_schema = 'vendas' AND grantee NOT IN ('postgres')
ORDER BY grantee, table_name;

\echo '--- TESTE B: papeis com atributos perigosos ---'
SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolbypassrls
FROM   pg_roles WHERE rolsuper OR rolcreaterole OR rolbypassrls;

\echo '--- TESTE C: parametros efetivamente gravados (pg_db_role_setting) ---'
SELECT r.rolname, s.setconfig
FROM pg_db_role_setting s JOIN pg_roles r ON r.oid = s.setrole;
\echo '=== TESTE 1: SELECT * na tabela-base (deve FALHAR) ==='
SELECT * FROM vendas.clientes;
\echo '=== TESTE 2: parametros de sessao herdados do papel de LOGIN ==='
SHOW statement_timeout;
SHOW default_transaction_read_only;
SHOW search_path;

\echo '=== TESTE 3: consulta autorizada via camada semantica ==='
SELECT c.nome_fantasia, c.uf, v.mes, v.qtd_pedidos, v.valor_total
FROM   vw_vendas_por_cliente_mes v
JOIN   vw_clientes_visiveis      c USING (id_cliente)
ORDER  BY v.valor_total DESC
LIMIT  100;

\echo '=== TESTE 4: CPF mascarado ==='
SELECT nome_fantasia, cpf_mascarado FROM vw_clientes_visiveis;

\echo '=== TESTE 5: escrita bloqueada por default_transaction_read_only ==='
INSERT INTO vendas.clientes (nome_fantasia, cpf) VALUES ('Teste','11111111111');

\echo '=== TESTE 6: GRANT em nivel de coluna ==='
SELECT id_cliente, cidade, uf FROM vendas.clientes;
\echo '=== TESTE 7: com USAGE no schema, GRANT por COLUNA funciona ==='
SELECT id_cliente, cidade, uf FROM vendas.clientes;

\echo '=== TESTE 8: SELECT * na mesma tabela (colunas nao concedidas) ==='
SELECT * FROM vendas.clientes;

\echo '=== TESTE 9: coluna sensivel especifica ==='
SELECT cpf FROM vendas.clientes;

\echo '=== TESTE 10: parametro definido no papel de GRUPO e herdado? ==='
SHOW statement_timeout;
\echo '=== TESTE 11: FAN-OUT - valor correto (sem juncao com itens) ==='
SELECT sum(valor_total) AS correto FROM vendas.pedidos WHERE situacao='CONCLUIDO';

\echo '=== TESTE 12: FAN-OUT - o erro que a IA comete ==='
SELECT sum(p.valor_total) AS inflado
FROM vendas.pedidos p JOIN vendas.itens i ON i.id_pedido = p.id_pedido
WHERE p.situacao='CONCLUIDO';

\echo '=== TESTE 13: semantica de NULL - <> exclui NULL silenciosamente ==='
INSERT INTO vendas.pedidos (id_cliente,data_pedido,valor_total,situacao,uf)
VALUES (2,'2026-07-25',777.00,NULL,'RO');
SELECT count(*) AS total_linhas FROM vendas.pedidos;
SELECT count(*) AS "com_status_<>_CANCELADO" FROM vendas.pedidos WHERE situacao <> 'CANCELADO';

\echo '=== TESTE 14: statement_timeout aborta consulta longa ==='
SET statement_timeout = '2s';
SELECT pg_sleep(10);
\echo '=== TESTE 15: RLS sem variavel definida (nenhuma linha visivel) ==='
SET ROLE joao_pereira;
GRANT SELECT ON vendas.pedidos TO papel_analista_comercial;
RESET ROLE;
GRANT SELECT ON vendas.pedidos TO papel_analista_comercial;
SET ROLE joao_pereira;
SELECT count(*) AS visiveis_sem_contexto FROM vendas.pedidos;

\echo '=== TESTE 16: RLS com contexto RO ==='
SET app.uf_do_usuario = 'RO';
SELECT count(*) AS visiveis_RO FROM vendas.pedidos;

\echo '=== TESTE 17: RLS com contexto SP ==='
SET app.uf_do_usuario = 'SP';
SELECT count(*) AS visiveis_SP FROM vendas.pedidos;
RESET ROLE;

\echo '=== TESTE 18: superusuario ignora RLS sem FORCE? (FORCE ativo) ==='
SELECT count(*) AS visiveis_superuser FROM vendas.pedidos;
