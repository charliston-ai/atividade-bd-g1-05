# Atividade Teórica: Usuários Especialistas, IA e Distribuição Segura de Dados

**Aluno(s):** Charliston Alves de Amorim
**Grupo:** G1-05
**Turma:** Banco de Dados 2026
**Data:** 19/08/2026
**Repositório Git:** https://github.com/SEU-USUARIO/atividade-bd-g1-05 `[INSERIR URL REAL DO REPOSITÓRIO]`

---

## Resumo Executivo

Este trabalho analisa o cenário em que usuários especialistas de uma organização passam a
construir consultas SQL complexas sobre um SGBD PostgreSQL com auxílio de ferramentas de
Inteligência Artificial generativa, sem a mediação de programadores de aplicação. O ponto
central da análise é que a IA **não cria uma nova categoria de risco de banco de dados**:
ela **amplifica dramaticamente riscos que já existiam** no acesso *ad hoc* ao SGBD, porque
dissocia a *capacidade de escrever SQL* da *compreensão do que aquele SQL faz*. Um usuário
que antes escrevia consultas simples — limitado pelo próprio conhecimento — passa a executar,
em segundos, junções múltiplas, subconsultas correlacionadas e agregações sobre tabelas que
contêm dados pessoais, sem necessariamente entender o plano de execução, a cardinalidade do
resultado ou a sensibilidade das colunas retornadas.

A **posição do grupo** é a seguinte: *a segurança do dado deve ser aplicada no servidor de
banco de dados, e não no prompt*. Restrições implementadas na camada do modelo de linguagem
(instruções do tipo "não retorne CPF") são **probabilísticas e contornáveis**; restrições
implementadas por meio de `GRANT`/`REVOKE`, *views*, *Row Level Security* (RLS), `statement_timeout`
e auditoria com `pgAudit` são **determinísticas e verificáveis**. Defendemos, portanto, um
modelo de **defesa em profundidade com "confiança zero" sobre a consulta gerada por IA**,
estruturado em seis camadas: (1) identidade individual e menor privilégio; (2) camada semântica
de *views* e RLS como única superfície de acesso; (3) réplica somente-leitura dedicada à analítica;
(4) controle de recursos e concorrência; (5) auditoria imutável e rastreável; e (6) governança
de privacidade, incluindo o controle sobre *qual* ferramenta de IA recebe o prompt.

Nesse arranjo, o DBA deixa de ser um mero "guardião do portão" (*gatekeeper*) que aprova
consultas caso a caso — papel inviável na velocidade da IA — e passa a atuar como **engenheiro
de governança de dados**: alguém que projeta o ambiente de tal forma que *a consulta perigosa
simplesmente não pode ser executada com sucesso*, independentemente de quem — ou de qual modelo —
a escreveu.

---

## 1. Desenvolvimento Teórico

### 1.1 O que é o DBA e quais suas funções?

#### 1.1.1 Definição

O **Administrador de Banco de Dados (DBA — *Database Administrator*)** é a pessoa (ou equipe) que
detém o **controle central sobre os dados e sobre os programas que os acessam**
(SILBERSCHATZ; KORTH; SUDARSHAN, 2020). Convém distinguir o DBA de dois papéis frequentemente
confundidos com ele:

| Papel | Foco | Pergunta típica |
|---|---|---|
| **Administrador de Dados (DA)** | Governança, semântica e políticas corporativas do dado | *"O que é um cliente para a organização? Esse dado pode ser usado para isso?"* |
| **Projetista de Banco de Dados** | Modelagem conceitual, lógica e física | *"Como represento cliente, venda e operação em relações normalizadas?"* |
| **DBA** | Operação, desempenho, disponibilidade e **segurança** do SGBD | *"Quem pode ler o quê, quando, quanto e com qual custo — e como eu provo isso depois?"* |

O material da disciplina (YERCO, 2026) sintetiza o mesmo conceito ao definir o DBA como o
profissional responsável pelo **controle centralizado dos dados e dos programas que os acessam**,
com a missão de garantir funcionamento seguro, eficiente e consistente do sistema — formulação
diretamente derivada de Silberschatz, Korth e Sudarshan.

> **Nota terminológica.** O material do curso emprega, na definição citada, a expressão
> "Administrador de Dados (DBA)", reproduzindo a formulação original da literatura. A tabela acima
> explicita a separação **DA / DBA** por rigor conceitual, mas o grupo registra que, em organizações
> de médio porte, os dois papéis frequentemente recaem sobre a mesma pessoa — e é exatamente esse
> acúmulo que, no cenário de IA, sobrecarrega o profissional com decisões de **governança de
> privacidade** que extrapolam a administração técnica do SGBD. Na prática de mercado há ainda a
> subdivisão entre *DBA de infraestrutura* (instalação, replicação, *backup*, *tuning* de servidor)
> e *DBA de dados* (modelagem, índices, revisão de SQL, permissões). No cenário desta atividade,
> ambos são convocados, mas o eixo dominante é o do **DBA de dados atuando como agente de segurança
> e governança**.

#### 1.1.2 Funções principais, relacionadas ao cenário de uso de IA

O material da disciplina (YERCO, 2026) e o enunciado desta atividade organizam as atribuições do
DBA em **quatro funções críticas** — definição do esquema, estrutura de dados e acesso, autorização
de acesso e regras de integridade —, que correspondem às funções descritas por Silberschatz, Korth
e Sudarshan (2020). O grupo acrescenta, como item **(e)**, a **manutenção de rotina**, também
elencada pelos mesmos autores e indispensável ao cenário proposto (item 5 das questões-chave, que
menciona explicitamente *backups*, índices e performance).

No material didático oficial da 7ª edição (SILBERSCHATZ; KORTH; SUDARSHAN, 2020, slide 1.33), os
autores definem o DBA como a pessoa que detém **controle central sobre o sistema** e enumeram suas
funções: definição do esquema; definição da estrutura de armazenamento e do método de acesso;
modificação do esquema e da organização física; concessão de autorização para acesso aos dados; e
manutenção de rotina. Cabe registrar que a **especificação de restrições de integridade**, listada
de forma autônoma no material didático de edições anteriores da obra e adotada pelo enunciado desta
atividade, não aparece como item isolado nessa enumeração da 7ª edição. A leitura do grupo — e aqui
trata-se de interpretação, não de afirmação dos autores — é que a função permanece, absorvida pelo
escopo da definição do esquema e do dicionário de dados, que os mesmos autores descrevem como
depositário de metadados de esquema, restrições de integridade e **autorização (quem pode acessar
o quê)** (slide 1.17). O grupo mantém a integridade como função destacada, seguindo o enunciado e a
tradição da disciplina.

**a) Definição do esquema (*schema definition*)**
O DBA cria o esquema original por meio de comandos DDL, define tabelas, tipos, domínios e
relacionamentos, e o mantém ao longo do tempo (*schema and physical organization modification*).

> **No cenário de IA:** o esquema deixa de ser um artefato puramente técnico e passa a ser
> **insumo direto de qualidade da IA**. Uma ferramenta generativa produz SQL a partir do
> catálogo que enxerga; se as tabelas se chamam `tb001`, `tb002` e as colunas `dt1`, `vl2`,
> o modelo *alucinará* semântica. Inversamente, um esquema bem nomeado e documentado com
> `COMMENT ON COLUMN` reduz drasticamente a taxa de consultas semanticamente erradas. Ou seja:
> **documentar o esquema virou controle de qualidade e, indiretamente, controle de segurança** —
> pois o DBA decide *qual recorte do esquema* (as *views*, e não as tabelas-base) será exposto
> ao usuário e à IA.
>
> Há aqui um ponto que merece destaque. Paixão-Cortes (2021, p. 65) observa que a condução do
> projeto de banco de dados, do conceitual ao físico, é responsabilidade do DBA, e que cabe a ele
> **interagir com os usuários** para compreender quais dados precisam ser armazenados e **de que
> forma serão utilizados**. Ora: no cenário analisado, o "de que forma serão utilizados" deixou de
> ser previsível. Antes, o uso era mediado por aplicações conhecidas e por um repertório limitado
> de consultas; agora, qualquer usuário pode gerar, a qualquer momento, um padrão de acesso que o
> DBA jamais antecipou. A consequência prática é que **essa interação deixa de ser uma etapa do
> projeto e passa a ser um processo permanente** — o que reforça a tese, desenvolvida na seção 1.6,
> de que o DBA migra de projetista pontual para curador contínuo do ambiente analítico.

**b) Definição da estrutura de dados e do método de acesso (*storage structure and access method definition*)**
Escolha de estruturas físicas: *tablespaces*, particionamento, tipos de índice (B-tree, GIN,
BRIN, *hash*), estatísticas do otimizador. Paixão-Cortes (2021, p. 69-70) descreve essa atribuição
com precisão: cabe ao DBA elaborar os modelos **de acordo com o fluxo de utilização das tabelas**,
e é no modelo físico que se criam as **estruturas auxiliares de dados — os índices —** responsáveis
por acelerar as operações de recuperação.

> **No cenário de IA:** justamente o "fluxo de utilização das tabelas" é o que se tornou
> **imprevisível**. A IA gera consultas com predicados que ninguém antecipou — filtros por colunas
> jamais indexadas, funções aplicadas sobre colunas (`WHERE upper(nome) = ...`, que inviabiliza
> índice comum e exige índice funcional), `LIKE '%texto%'` (que demanda `pg_trgm`), agregações
> sobre a tabela inteira. O DBA precisa observar o **padrão emergente de consultas** e reagir com
> índices, *materialized views* e particionamento — uma postura **reativa e contínua**, não um
> projeto físico definido uma única vez.

**c) Concessão de autorização de acesso (*granting of authorization for data access*)**
Definição de quem acessa o quê: usuários, papéis (*roles*), privilégios sobre objetos, políticas
de linha.

> **No cenário de IA:** esta é a **função crítica** do cenário. Como o usuário especialista deixou
> de passar pela aplicação, a aplicação não é mais o ponto de controle. Todo o controle de acesso
> que antes estava distribuído entre o código da aplicação (`if usuario.perfil == 'gerente'`) e o
> banco **precisa migrar integralmente para o banco**. Este é o argumento técnico central do trabalho.

**d) Especificação de regras de integridade (*integrity-constraint specification*)**
Restrições de chave primária, chave estrangeira, `CHECK`, `NOT NULL`, `UNIQUE`, `EXCLUDE`,
domínios e gatilhos de consistência.

> **No cenário de IA:** as *constraints* são a **última linha de defesa determinística contra um
> `UPDATE` ou `INSERT` gerado incorretamente**. Se uma IA sugere `UPDATE vendas SET valor = valor * 1.1`
> sem `WHERE`, apenas uma restrição bem colocada (ou, preferencialmente, a ausência do privilégio
> `UPDATE`) evita o dano. Vale registrar que a integridade **não** deve depender da revisão humana
> do texto do SQL: depender da leitura atenta de uma consulta de 60 linhas gerada por IA é um
> controle frágil.

**e) Manutenção de rotina (*routine maintenance*)**
*Backups* periódicos e testados, garantia de espaço em disco, monitoramento de desempenho,
atualização de versões e correções de segurança. Entre as tarefas de rotina, Silberschatz, Korth e
Sudarshan (2020, slide 1.33) incluem explicitamente o acompanhamento das cargas em execução, para
assegurar que o desempenho não seja degradado por "*very expensive tasks submitted by some users*"
(tarefas muito caras submetidas por alguns usuários).

> **No cenário de IA:** essa atribuição — redigida muito antes da popularização da IA generativa —
> descreve com precisão notável o **Risco 3** deste trabalho. O que mudou não foi a natureza da
> função, mas sua **escala**: as "tarefas muito caras submetidas por alguns usuários" deixaram de
> ser eventos ocasionais, produzidos por quem ao menos entendia o próprio SQL, e passaram a ser
> geradas em volume, em segundos, por quem não consegue avaliar o custo do que executa. A rotina do
> DBA ganha, assim, um componente novo: o **monitoramento do comportamento analítico**. Além de
> *backup* e espaço em disco, o DBA passa a vigiar consumo de CPU e I/O por sessão, consultas de
> longa duração, uso de arquivos temporários e picos de concorrência.

#### 1.1.3 Conceitos fundamentais mobilizados neste trabalho

Como as funções do DBA se apoiam em conceitos estruturais da disciplina, o grupo os define
previamente, para evitar ambiguidade no restante do texto. As definições de relação, atributo,
tupla, domínio e chaves seguem Paixão-Cortes (2021, p. 64 e 67), no capítulo *Projeto de BD:
criando BD* da bibliografia da disciplina, onde se registra que as entidades do modelo conceitual
tornam-se **tabelas** — na terminologia formal do modelo relacional, **relações** —, os atributos
tornam-se **colunas** e as linhas que armazenam os dados são as **tuplas**, cujos valores admissíveis
são delimitados por um **domínio**.

| Conceito | Definição | Papel no cenário de IA |
|---|---|---|
| **Relação (tabela)** | Conjunto de tuplas (linhas) sobre um mesmo esquema de atributos (colunas), sem ordem definida e sem duplicatas quando há chave. | É o objeto que **não deve** ser exposto diretamente ao usuário especialista; o acesso ocorre pela *view*. |
| **Chave primária (PK)** | Atributo ou conjunto mínimo de atributos que identifica unicamente cada tupla; implica `NOT NULL` e `UNIQUE`. | Garante **integridade de entidade**: sem ela, um `UPDATE` gerado por IA não consegue atingir uma única linha de forma determinística. |
| **Chave estrangeira (FK)** | Coluna resultante da **migração da chave primária** de uma tabela para outra, permitindo correlacionar linhas de tabelas distintas (PAIXÃO-CORTES, 2021, p. 64). | Garante **integridade referencial**: impede que um `DELETE` sugerido pela IA deixe pedidos órfãos de cliente. |
| **Relacionamento e cardinalidade** | Associação entre relações, com cardinalidade 1:1, 1:N ou N:M. | Compreender a cardinalidade é o que evita o **fan-out** descrito no Risco 1 — a junção 1:N que multiplica linhas e infla somatórios. |
| **Restrições de integridade** | Regras declarativas que o SGBD faz cumprir: de **entidade** (PK), **referencial** (FK), **de domínio** (tipo, `CHECK`, `NOT NULL`) e **semântica** (regras de negócio, via `CHECK` ou gatilhos). | Última linha de defesa **determinística** contra DML incorreto gerado por IA. |
| **Transação** | Unidade lógica de trabalho, atômica e indivisível, que leva o banco de um estado consistente a outro, obedecendo às propriedades **ACID** (Atomicidade, Consistência, Isolamento, Durabilidade). | Uma transação aberta e esquecida (`idle in transaction`) **bloqueia o `autovacuum`** e retém *locks*, degradando o sistema inteiro — daí o `idle_in_transaction_session_timeout`. |
| **Visão (*view*)** | Relação derivada, definida por uma consulta e computada logicamente no momento do acesso. | **Camada semântica** e mecanismo de autorização: expõe recorte de colunas e linhas sem conceder acesso à tabela-base. |
| **Papel (*role*)** | Entidade que agrupa privilégios e/ou permite login; no PostgreSQL unifica os conceitos de usuário e grupo. | Unidade de aplicação do **menor privilégio** e da identidade individual auditável. |
| **Privilégio** | Autorização nominal para executar uma operação (`SELECT`, `INSERT`, `UPDATE`, `DELETE`, `USAGE`, `EXECUTE`) sobre um objeto. | Controle **determinístico**, verificável no catálogo — em oposição a instruções em linguagem natural dirigidas ao modelo. |
| **Auditoria** | Registro íntegro e verificável de quem executou o quê, quando e sobre qual objeto. | Único controle **detectivo** do arranjo; sustenta a prestação de contas exigida pela LGPD. |

> **Distinção que costuma ser confundida:** *restrição de integridade* atua sobre **o conteúdo** do
> dado (o valor é válido?), enquanto *privilégio* atua sobre **o sujeito** (esta pessoa pode ver
> ou alterar isto?). São mecanismos ortogonais: uma consulta pode ser perfeitamente íntegra e ainda
> assim constituir violação de privacidade — e é exatamente esse o caso do `SELECT *` gerado por IA
> sobre a tabela de clientes.

---

### 1.2 Perfis de usuários de banco de dados

Os autores da obra de referência (SILBERSCHATZ; KORTH; SUDARSHAN, 2020, slide 1.32) distinguem os
usuários pelo **modo de interação** com o SGBD:

#### a) Usuários navegantes (ingênuos / paramétricos — *naive users*)

Interagem com o banco **exclusivamente por meio de interfaces prontas**, invocando transações
pré-definidas (*canned transactions*) construídas por programadores: telas de caixa, aplicativos
de consulta de saldo, formulários web.

- **Vantagens:** risco quase nulo de SQL malformado; toda validação está encapsulada na aplicação;
  privilégios podem ser mínimos e mediados por um usuário de aplicação.
- **Limitações:** não conseguem responder a nenhuma pergunta que não tenha sido antecipada pelo
  desenvolvedor. Dependência total da fila de desenvolvimento.

#### b) Programadores de aplicações (*application programmers*)

Profissionais de TI que escrevem programas que acessam o banco por meio de SQL embutido, APIs
(JDBC, ODBC, psycopg) ou ORMs, entregando as interfaces usadas pelos navegantes.

- **Vantagens:** dominam ciclo de vida de software — versionamento, testes, *code review*,
  ambientes de homologação. O SQL passa por revisão antes de chegar à produção.
- **Limitações:** constituem um **gargalo organizacional**. É precisamente esse gargalo que a
  área de negócio buscou eliminar ao adotar IA generativa — e junto com o gargalo eliminou-se,
  sem intenção, a **camada de revisão**.

#### c) Usuários sofisticados (*sophisticated users*)

Analistas, cientistas de dados e engenheiros que **interagem com o sistema sem escrever programas**:
formulam suas requisições diretamente em SQL ou em ferramentas de análise e BI.

- **Vantagens:** autonomia analítica, velocidade de resposta a perguntas de negócio, exploração
  de hipóteses não previstas.
- **Limitações:** acessam o banco **fora da camada de validação da aplicação**; costumam ignorar
  custo computacional e o impacto de suas consultas sobre a carga transacional.

#### d) Usuários especialistas (especializados — *specialized users*)

O material da disciplina (YERCO, 2026) caracteriza os **usuários especialistas** como profissionais
que **criam aplicações especializadas**, desenvolvendo sistemas **não tradicionais de processamento
de dados** e atuando sobre requisitos específicos de negócio. A definição converge com a dos
autores da obra de referência: para Silberschatz, Korth e Sudarshan (2020, slide 1.32), os
*specialized users* escrevem aplicações de banco de dados especializadas que **não se enquadram no
framework tradicional de processamento de dados**, tendo como exemplos CAD, dados gráficos, áudio e
vídeo. Vale notar que os mesmos autores distinguem, na mesma passagem, exatamente **quatro tipos**
de usuários — *naive*, programadores de aplicação, sofisticados e especializados —, sendo os
sofisticados aqueles que interagem com o sistema **sem escrever programas**, por meio de linguagem
de consulta ou de ferramentas de análise de dados.

- **Vantagens:** maior profundidade técnica; capacidade de tratar dados e problemas fora do
  padrão relacional convencional; autonomia para construir soluções sob medida.
- **Limitações:** exigem privilégios mais amplos e frequentemente atuam sobre estruturas e
  ferramentas que escapam ao controle de acesso padronizado da aplicação corporativa.

> **Observação conceitual relevante (e deliberada).** Confrontando a definição acima com o cenário
> descrito no enunciado, o grupo identifica uma **convergência de perfis**. O enunciado descreve
> usuários que "criam consultas complexas e produzem relatórios sem a mediação de programadores" —
> comportamento que a taxonomia clássica atribuiria ao **usuário sofisticado**. Ocorre que a IA
> generativa está justamente **dissolvendo a fronteira entre os dois perfis**: ao gerar consultas,
> *scripts* e até pequenas aplicações analíticas sob demanda, ela permite que o usuário sofisticado
> passe a produzir os artefatos antes característicos do especialista — sem, contudo, possuir a
> formação em engenharia de software que historicamente acompanhava esse papel.
>
> É precisamente essa dissolução que torna o especialista o foco do cenário: **surge um perfil
> híbrido com o alcance técnico do especialista e o repertório de validação do usuário de negócio**.
> Nas seções seguintes, o grupo emprega o termo "usuário especialista" no sentido do enunciado
> (o profissional de alta proficiência que executa SQL arbitrário diretamente contra o SGBD),
> registrando aqui a distinção para preservar a precisão terminológica. Do ponto de vista de
> **segurança**, aliás, os dois sentidos convergem no mesmo ponto crítico: ambos descrevem alguém
> que **acessa o banco fora da camada de aplicação revisada**.

#### e) Por que o usuário especialista é o foco deste cenário?

Quatro razões técnicas convergem sobre esse perfil:

1. **Ele contorna a camada de aplicação.** Toda regra de negócio, mascaramento e *log* implementados
   no código da aplicação tornam-se inoperantes. O único ponto de controle restante é o próprio SGBD.
2. **Ele detém privilégios amplos.** Por conveniência histórica, esses usuários frequentemente
   recebem `SELECT` sobre todo o esquema — ou, em casos piores, papéis herdados de `postgres`
   ou de um usuário genérico compartilhado.
3. **A IA rompe o "freio natural" da competência.** Antes, a complexidade da consulta era limitada
   pelo conhecimento do usuário: quem não sabia escrever uma junção de sete tabelas com
   `LATERAL` e função de janela simplesmente não a executava. Esse acoplamento entre *capacidade*
   e *compreensão* foi rompido. Hoje o usuário executa o que **não é capaz de auditar**.
4. **A superfície de exposição extravasa o perímetro.** Ao colar esquema, amostras de dados ou
   mensagens de erro num chatbot externo, o usuário promove uma **transferência de dados para
   fora da organização** que nenhum controle interno do SGBD é capaz de interceptar. Trata-se de
   risco de governança, não de banco de dados — e ainda assim recai sobre a mesma pessoa.

---

### 1.3 Riscos do uso de IA por usuários especialistas

Apresentam-se oito riscos concretos. Os quatro primeiros correspondem aos exigidos no enunciado;
os demais completam a superfície de ataque observada na prática e no *OWASP Top 10 for LLM
Applications 2025* (OWASP, 2024).

#### Risco 1 — Consulta sintática ou semanticamente incorreta

O erro **sintático** é benigno: o PostgreSQL rejeita o comando e o usuário percebe. O perigo real
é o erro **semântico**: SQL que executa perfeitamente e devolve o número errado. Padrões típicos:

- **Fan-out em junções** — junção com tabela de relacionamento 1:N que duplica linhas e infla
  `SUM(valor)`, produzindo faturamento superestimado.
- **Granularidade equivocada** — agregar por `id_pedido` quando o negócio exige `id_cliente`.
- **Semântica de `NULL`** — `WHERE status <> 'CANCELADO'` **exclui silenciosamente** as linhas com
  `status IS NULL`, pois `NULL <> 'CANCELADO'` avalia como *unknown*, não como verdadeiro.
- **Fronteiras de data** — `BETWEEN '2026-01-01' AND '2026-01-31'` sobre coluna `timestamp`
  descarta todo o dia 31 após as 00:00:00.
- **`LEFT JOIN` neutralizado** — predicado da tabela à direita colocado no `WHERE` em vez do `ON`,
  convertendo o `LEFT JOIN` em `INNER JOIN`.

**Impacto na segurança e na integridade:** este é um ataque à **integridade semântica da informação**,
não à integridade referencial. O banco permanece íntegro; a *decisão empresarial* é que se corrompe.
E, por não haver erro visível, o defeito é descoberto tarde — às vezes após publicação externa do
número. Se o usuário possuir privilégio de DML, o mesmo erro migra da leitura para a escrita, com
`UPDATE` afetando um conjunto de linhas maior do que o pretendido. Corresponde a **LLM09:2025 —
*Misinformation*** no OWASP.

#### Risco 2 — Exposição de dados pessoais e sensíveis

A IA generativa tende a produzir `SELECT *` ou a incluir colunas identificadoras "para dar contexto",
trazendo CPF, endereço, telefone, e-mail e valores financeiros a uma análise que exigia apenas
métricas agregadas. O resultado é exportado para planilha, anexado a e-mail e replicado em
*shadow copies* fora de qualquer controle.

**Impacto:** violação direta dos princípios da **necessidade** e da **finalidade** (LGPD,
art. 6º, I e III) — o tratamento deve limitar-se ao mínimo necessário para a finalidade declarada.
Cada cópia não controlada aumenta a superfície de incidente e a eventual obrigação de comunicação
à ANPD e aos titulares (art. 48). Em contexto de saúde ou de dados de origem racial, convicção
religiosa, opinião política, saúde ou vida sexual, trata-se de **dado pessoal sensível**
(art. 5º, II), com regime jurídico ainda mais estrito. Corresponde a **LLM02:2025 — *Sensitive
Information Disclosure***.

#### Risco 3 — Degradação de desempenho e negação de serviço involuntária

Consultas geradas por IA são otimizadas para *parecer corretas*, não para *ser eficientes*. Casos
recorrentes:

- **Produto cartesiano** por omissão de condição de junção;
- **Subconsulta correlacionada** avaliada linha a linha, com custo O(n²);
- ausência de `LIMIT` em exploração inicial, retornando dezenas de milhões de linhas;
- **estouro de `work_mem`**, forçando ordenação em disco e saturando o I/O;
- **transações abertas e esquecidas** (`idle in transaction`), que **bloqueiam o `autovacuum`**,
  impedem a limpeza de tuplas mortas e provocam *bloat* progressivo das tabelas;
- **esgotamento do *pool* de conexões**, derrubando a aplicação transacional.

**Impacto:** indisponibilidade do sistema de produção — ou seja, uma **falha de segurança na dimensão
de disponibilidade** da tríade CID (confidencialidade, integridade, disponibilidade). O agravante
é a **assimetria de esforço**: o usuário leva cinco segundos para gerar uma consulta que ocupa o
servidor por quarenta minutos. Corresponde a **LLM10:2025 — *Unbounded Consumption***.

#### Risco 4 — Vazamento por prompts enviados a ferramentas externas

Para obter uma boa consulta, o usuário precisa fornecer contexto: DDL das tabelas, nomes de colunas,
amostras de linhas reais, mensagens de erro contendo valores. Esse conteúdo trafega para um serviço
de terceiros, podendo ser retido em *logs*, processado por sub-operadores e, conforme os termos de
uso, empregado em treinamento.

**Impacto:** caracteriza **compartilhamento de dados pessoais com operador** (LGPD, arts. 5º, VII
e 39) e, quando o provedor está sediado no exterior, **transferência internacional de dados**
(arts. 33 a 36), exigindo base legal e salvaguardas específicas. Como o tratamento ocorre sem
avaliação prévia, viola também os deveres de **segurança** e de **responsabilização e prestação de
contas** (art. 6º, VII e X). Do lado técnico, expõe-se o **modelo de dados** — informação que
serve de mapa a um atacante. A ANPD trata explicitamente do compartilhamento de dados pessoais em
sistemas de IA generativa no **Radar Tecnológico nº 3 — Inteligência Artificial Generativa**
(ANPD, 2024).

#### Risco 5 — Escalada de privilégios e uso do SGBD como vetor de execução

Diante de um erro de permissão, o usuário pede à IA "como resolver". O modelo, otimizando pela
resolução do problema imediato, sugere `GRANT ALL`, `ALTER ROLE ... SUPERUSER` ou conexão com o
superusuário `postgres`. Em PostgreSQL, o dano potencial vai além da leitura:

- `COPY ... FROM PROGRAM` executa comandos no **sistema operacional** com a identidade do processo
  do servidor (restrito ao papel `pg_execute_server_program`);
- `pg_read_server_files` permite leitura de arquivos arbitrários do host;
- funções `SECURITY DEFINER` mal escritas, sem `SET search_path`, permitem sequestro de esquema;
- `dblink`/`postgres_fdw` viabilizam exfiltração para servidores externos.

**Impacto:** transforma um incidente de confidencialidade em **comprometimento do servidor**.
Corresponde a **LLM06:2025 — *Excessive Agency***, especialmente quando a IA opera como *agente*
com credencial própria e permissão de execução automática.

#### Risco 6 — Injeção indireta de prompt via dados armazenados

Quando um assistente lê resultados do banco e os reinsere no contexto do modelo, um registro
contendo texto adversarial (por exemplo, um campo `observacao` com instruções em linguagem natural)
pode redirecionar o comportamento do agente — solicitando consultas adicionais ou exfiltração.

**Impacto:** o **próprio dado torna-se vetor de ataque**. É o risco **LLM01:2025 — *Prompt Injection***,
em sua modalidade indireta, e o mais difícil de mitigar, porque LLMs processam instruções e dados
pelo mesmo canal, sem separação estrutural entre eles.

#### Risco 7 — Reidentificação por inferência e cruzamento

Mesmo com colunas identificadoras removidas, a IA facilita cruzamentos que reidentificam titulares:
uma agregação com `GROUP BY cidade, profissão, faixa_etária, data_da_compra` pode gerar grupos de
**uma única pessoa**.

**Impacto:** o resultado, formalmente "anonimizado", volta a ser **dado pessoal**. A LGPD (art. 12)
considera anonimizado apenas o dado que **não permite reidentificação** com uso de meios técnicos
razoáveis; a pseudonimização não afasta a aplicação da lei. Mitigação exige supressão de células
com contagem mínima (*k*-anonimato) ou ruído estatístico.

#### Risco 8 — Perda de rastreabilidade e de responsabilização

Se todos se conectam por um usuário compartilhado (`analytics` / `bi_user`), os *logs* registram
consultas sem autoria. Diante de um incidente, é impossível responder *quem* consultou *o quê* e
*quando*.

**Impacto:** inviabiliza a **prestação de contas** (LGPD, art. 6º, X) e o **registro das operações
de tratamento** (art. 37), além de impedir a investigação forense. Sem identidade individual,
**nenhum dos demais controles é auditável** — razão pela qual este risco é tratado, na seção
seguinte, como **pré-requisito** e não como controle acessório.

---

### 1.4 Distribuição segura de dados

A arquitetura proposta organiza-se em camadas complementares. A representação abaixo resume o fluxo:

```mermaid
flowchart TD
    A["Usuário especialista + ferramenta de IA"] -->|SQL gerado| B["Camada de identidade<br/>login individual, sem credencial compartilhada"]
    B --> C["Réplica somente leitura<br/>default_transaction_read_only = on"]
    C --> D["Camada semântica<br/>VIEWS + RLS + mascaramento"]
    D --> E["Menor privilégio<br/>GRANT apenas em views, por role"]
    E --> F["Controle de recursos<br/>statement_timeout, work_mem, CONNECTION LIMIT"]
    F --> G["Tabelas-base<br/>inacessíveis diretamente"]
    B -.->|registro| H["Auditoria pgAudit<br/>armazenamento imutável"]
    D -.->|registro| H
    F -.->|registro| H
```

#### 1.4.1 Princípio do menor privilégio (*least privilege*)

**Conceito.** Todo sujeito deve receber **apenas os privilégios estritamente necessários** ao
desempenho de sua função, **pelo menor tempo necessário**. É um dos princípios mais consolidados da
segurança da informação e está na base dos mecanismos de autorização dos SGBDs relacionais.

**Por que é essencial neste cenário.** É o único controle que age **independentemente do conteúdo
da consulta**. Não importa quão criativa seja a IA: se o papel não tem `SELECT` sobre
`clientes.cpf`, nenhuma formulação de SQL recupera aquele valor. O controle é **determinístico**,
enquanto qualquer instrução no prompt é **probabilística**.

**Implementação em PostgreSQL.**

```sql
-- 1. Fechar as permissões implícitas (herança do padrão histórico do PostgreSQL)
REVOKE ALL   ON SCHEMA  public FROM PUBLIC;
REVOKE ALL   ON DATABASE empresa FROM PUBLIC;   -- CONNECT é concedido a PUBLIC por padrão
GRANT  USAGE ON SCHEMA  analitico TO papel_analista_comercial;

-- 2. Conceder somente sobre a camada semântica, nunca sobre as tabelas-base
GRANT SELECT ON analitico.vw_clientes_visiveis TO papel_analista_comercial;

-- 3. Quando o acesso à tabela for inevitável, restringir por COLUNA
--    ATENÇÃO: o GRANT por coluna só produz efeito se o papel também tiver USAGE no esquema.
--    Sem USAGE, a consulta falha antes, com "permission denied for schema".
GRANT USAGE ON SCHEMA vendas TO papel_analista_comercial;
GRANT SELECT (id_cliente, cidade, uf, segmento)
  ON  vendas.clientes
  TO  papel_analista_comercial;

-- 4. Impedir que o próprio usuário crie objetos e contorne a política
REVOKE CREATE ON SCHEMA public FROM papel_analista_comercial;

-- 5. Garantir que objetos futuros já nasçam fechados
ALTER DEFAULT PRIVILEGES IN SCHEMA vendas REVOKE ALL ON TABLES FROM PUBLIC;
```

> **Detalhe importante:** desde a versão 15, o PostgreSQL deixou de conceder `CREATE` no esquema
> `public` a `PUBLIC` por padrão — mas bancos migrados de versões anteriores **mantêm a permissão
> antiga**. Verificar isso é tarefa do DBA no *hardening* inicial.

#### 1.4.2 *Views* para limitar colunas e linhas

**Conceito.** Uma *view* é uma **relação derivada**, definida por uma consulta e materializada apenas
logicamente. A *view* é simultaneamente um recurso de **abstração** (simplifica o modelo apresentado)
e um **mecanismo de autorização**. O usuário recebe `SELECT` sobre a *view* e **nenhum privilégio**
sobre as tabelas-base. Por padrão, a *view* é executada com os privilégios do **seu proprietário**,
não do invocador — é justamente esse comportamento que permite ao usuário enxergar um recorte de uma
tabela à qual ele não tem acesso algum.

**Por que é essencial neste cenário.** A *view* é a **superfície de contrato** entre o banco e a IA.
Ela cumpre três funções ao mesmo tempo: (i) **minimiza dados** por projeção e seleção, atendendo ao
art. 6º, III da LGPD; (ii) **simplifica o modelo** apresentado à IA, elevando a taxa de consultas
corretas — a IA erra menos porque tem menos opções erradas disponíveis; e (iii) **desacopla** o
consumidor do modelo físico, permitindo que o DBA refatore as tabelas sem quebrar as análises.

```sql
CREATE OR REPLACE VIEW analitico.vw_clientes_visiveis
WITH (security_barrier = true) AS
SELECT
    c.id_cliente,
    c.nome_fantasia,
    -- Mascaramento parcial: preserva utilidade analítica, elimina o identificador
    regexp_replace(c.cpf, '^(\d{3})\d{6}(\d{2})$', '\1.***.***-\2') AS cpf_mascarado,
    c.uf,
    c.cidade,
    c.segmento,
    date_trunc('month', c.data_cadastro)::date AS mes_cadastro
FROM vendas.clientes AS c
WHERE c.ativo IS TRUE
  AND c.consentimento_marketing IS TRUE   -- filtro de linha por base legal
  AND c.data_exclusao IS NULL;            -- respeita o direito de eliminação (art. 18, VI)

COMMENT ON VIEW analitico.vw_clientes_visiveis IS
  'Camada semântica de clientes. CPF mascarado; exclui inativos e titulares sem consentimento.
   Única interface autorizada para consultas analíticas e assistidas por IA.';
```

> **Por que `security_barrier`?** Sem essa marcação, o otimizador pode antecipar a avaliação de
> funções definidas pelo usuário (com custo artificialmente baixo) **antes** dos filtros da *view*,
> permitindo que essas funções "vejam" linhas que deveriam estar ocultas — o chamado problema das
> *leaky views*. Com `security_barrier = true`, os predicados da *view* são avaliados primeiro,
> com custo de desempenho, mas com garantia de confidencialidade. Desde a versão 15 existe também
> a opção `security_invoker = true`, que faz a *view* executar com os privilégios de quem a chama —
> útil justamente quando se quer combiná-la com RLS.

**Complemento: *Row Level Security* (RLS).** Enquanto a *view* filtra linhas de forma estática, o RLS
aplica políticas **dinâmicas por usuário** diretamente na tabela, sendo eficaz mesmo se o usuário
alcançar a tabela-base por outro caminho:

```sql
ALTER TABLE vendas.pedidos ENABLE ROW LEVEL SECURITY;
ALTER TABLE vendas.pedidos FORCE  ROW LEVEL SECURITY;  -- aplica inclusive ao dono da tabela

CREATE POLICY politica_regional ON vendas.pedidos
    FOR SELECT
    TO papel_analista_comercial
    USING (uf = current_setting('app.uf_do_usuario', true));
```

> **Atenção:** superusuários e papéis com atributo `BYPASSRLS` **ignoram** as políticas de linha —
> mais um motivo para que nenhum usuário analítico seja superusuário.

#### 1.4.3 *Roles* customizadas por perfil

**Conceito.** No PostgreSQL, usuários e grupos são unificados no conceito de **`ROLE`**. O material
da disciplina (YERCO, 2026) distingue três perfis de acesso no SGBD — **usuário padrão** (permissões
básicas de leitura e escrita), **superusuário** (privilégios administrativos completos) e **roles
customizadas**, criadas pelo DBA para agrupar permissões conforme o perfil de uso. É sobre esta
terceira categoria que se apoia toda a arquitetura proposta: **nenhum usuário analítico deve operar
como superusuário, e nenhum deve receber o "usuário padrão" genérico**. A boa prática é organizar
uma hierarquia em dois níveis: **papéis de grupo** (`NOLOGIN`), que carregam os privilégios, e
**papéis de login** (as pessoas), que apenas herdam deles.

> **Alerta operacional.** O material do curso observa corretamente que o gerenciamento de roles no
> pgAdmin se dá em *Login/Group Roles*, mediante conexão com conta administrativa — usualmente o
> superusuário `postgres`. Cabe reforçar a ressalva já feita ali: essa conta serve **exclusivamente
> à administração**. Conectar uma ferramenta de IA, um cliente de BI ou um usuário especialista
> como `postgres` anula, de uma só vez, **todos** os controles descritos neste trabalho — inclusive
> o RLS, que é ignorado por superusuários.

**Por que é essencial neste cenário.** Esta camada resolve o **Risco 8**: sem identidade individual,
toda auditoria é inútil e nenhuma sanção ou correção é possível. Além disso, o modelo por papéis
torna a política **legível e revisável** — é possível responder "o que um analista comercial pode
ver?" consultando um único objeto, em vez de reconstruir a resposta a partir de dezenas de
concessões avulsas.

```sql
-- Papéis de grupo: carregam privilégios, não permitem login
CREATE ROLE papel_analista_comercial NOLOGIN;
CREATE ROLE papel_analista_financeiro NOLOGIN;
CREATE ROLE papel_auditoria           NOLOGIN;

-- Papéis de login: pessoas reais, com identidade individual
CREATE ROLE maria.silva LOGIN
    PASSWORD NULL                  -- autenticação delegada ao LDAP/SCRAM externo
    CONNECTION LIMIT 3
    VALID UNTIL '2026-12-31';      -- reavaliação periódica obrigatória

GRANT papel_analista_comercial TO maria.silva;

-- Parâmetros de sessão vinculados ao papel de login
ALTER ROLE maria.silva SET statement_timeout = '45s';
ALTER ROLE maria.silva SET default_transaction_read_only = on;
ALTER ROLE maria.silva SET search_path = 'analitico';
```

> **Segregação de funções:** o `papel_auditoria` deve ler os *logs* **sem** poder alterá-los, e a
> equipe que audita não deve ser a mesma que concede privilégios. Concentrar concessão e auditoria
> na mesma pessoa anula o valor probatório do registro.

#### 1.4.4 Controle de tempo de execução e de concorrência

**Conceito.** Limitar o consumo de recursos de cada sessão, de modo que uma consulta malformada
seja **abortada pelo servidor** antes de comprometer o ambiente. O tema conecta-se ao **controle de
concorrência**: o PostgreSQL implementa o modelo **MVCC** (*Multiversion Concurrency Control*), no
qual leitores não bloqueiam escritores e vice-versa. Isso gera uma falsa sensação de segurança
— "consultas de leitura não travam nada" —, mas o MVCC tem um custo: **cada versão antiga de tupla
precisa permanecer viva enquanto houver uma transação capaz de enxergá-la**. Uma sessão analítica
esquecida em aberto impede o `autovacuum` de recolher essas versões, provocando *bloat* e
degradação progressiva de toda a base.

**Por que é essencial neste cenário.** Trata-se do **antídoto direto ao Risco 3**. É a aplicação do
princípio de *fail fast*: melhor uma consulta cancelada em 45 segundos, com mensagem clara, do que
um servidor saturado por quarenta minutos. Do ponto de vista pedagógico, o *timeout* também
**educa**: ele devolve ao usuário um sinal imediato de que a consulta gerada pela IA era inviável.

```sql
-- ATENÇÃO: parâmetros definidos com ALTER ROLE ... SET aplicam-se APENAS quando aquele papel
-- é o papel de LOGIN da sessão. Eles NÃO são herdados por meio de pertencimento a grupo.
-- Portanto, os limites devem ser aplicados aos papéis de login (as pessoas), não ao papel
-- de grupo que carrega os privilégios.

ALTER ROLE maria.silva  SET statement_timeout                   = '45s';
ALTER ROLE maria.silva  SET idle_in_transaction_session_timeout = '60s';
ALTER ROLE maria.silva  SET lock_timeout                        = '5s';
ALTER ROLE maria.silva  SET work_mem                            = '32MB';

-- Limite de conexões simultâneas (atributo do papel, também por usuário)
ALTER ROLE maria.silva CONNECTION LIMIT 3;

-- Alternativa para aplicar a TODOS os usuários de um banco, sem depender de papel:
ALTER DATABASE analitico_replica SET statement_timeout = '45s';
```

> **Nota técnica relevante.** Esta é uma armadilha frequente: como os privilégios (`GRANT`) **são**
> herdados pelo pertencimento ao grupo, é intuitivo supor que os parâmetros de sessão também sejam.
> Não são. Um `ALTER ROLE papel_analista_comercial SET statement_timeout` sobre um papel `NOLOGIN`
> não produz efeito algum, e o administrador fica com a falsa impressão de ter aplicado o controle.
> A verificação correta é consultar `pg_db_role_setting` ou executar `SHOW statement_timeout` já
> conectado com o usuário final.

Controles complementares:

- **Réplica somente leitura (*hot standby*)** dedicada à carga analítica, separando fisicamente
  o ambiente de exploração do ambiente transacional. É o controle de maior impacto e menor
  fricção: o pior cenário passa a ser degradar a réplica, não a produção.
- **`temp_file_limit`**, definido pelo DBA, para abortar consultas que estourem o uso de arquivos
  temporários em disco.
- ***Connection pooling*** com **PgBouncer**, evitando esgotamento de conexões.
- ***Materialized views*** com atualização programada para as agregações recorrentes e pesadas,
  transformando consultas caras em leituras baratas.

#### 1.4.5 Auditoria e rastreamento de operações por usuário

**Conceito.** **Auditoria** é o registro fidedigno, íntegro e verificável de *quem* executou *o quê*,
*quando* e *com qual resultado*. Distingue-se do simples **log de erros**: a auditoria existe para
**prestar contas**, e não para depurar.

**Por que é essencial neste cenário.** É o único controle **detectivo** do conjunto — os demais são
preventivos. Nenhuma barreira preventiva é perfeita; a auditoria é o que permite **descobrir a
falha, dimensionar o incidente e corrigi-lo**. Juridicamente, materializa o **registro das operações
de tratamento** (LGPD, art. 37) e sustenta o princípio da **responsabilização e prestação de contas**
(art. 6º, X): não basta ser seguro, é preciso **demonstrar** que se é.

```sql
-- Extensão pgAudit: auditoria por sessão e por objeto
-- postgresql.conf:
--   shared_preload_libraries = 'pgaudit'
--   pgaudit.log = 'read, write, ddl, role'
--   pgaudit.log_parameter = on
--   pgaudit.log_relation  = on
--   log_min_duration_statement = 3000   -- registra consultas acima de 3 s
--   log_connections = on
--   log_disconnections = on
--   log_line_prefix = '%m [%p] user=%u db=%d app=%a host=%h '

-- Auditoria dirigida a objetos sensíveis
CREATE ROLE auditor_pii NOLOGIN;
GRANT SELECT (cpf, endereco, telefone) ON vendas.clientes TO auditor_pii;
-- postgresql.conf: pgaudit.role = 'auditor_pii'
--   => qualquer leitura dessas colunas é registrada, por qualquer usuário
```

Boas práticas associadas:

- **Exportar os *logs* para fora do servidor** (SIEM ou armazenamento *append-only*), impedindo
  que quem cometeu o desvio apague o rastro;
- Registrar `application_name`, de modo a **distinguir a origem** da consulta (`psql`, ferramenta
  de BI, agente de IA);
- Definir **retenção compatível** com a política de privacidade — lembrando que o próprio *log*,
  se registra parâmetros, **contém dados pessoais** e precisa ser protegido com o mesmo rigor;
- Complementar com `pg_stat_statements` (padrões agregados de consulta) e `auto_explain` (planos de
  execução das consultas lentas), que respondem a perguntas de desempenho, não de conformidade.

#### 1.4.6 Conformidade com regras de privacidade (LGPD)

A **Lei nº 13.709/2018** incide diretamente sobre o cenário. Mapeamento entre princípios legais e
controles técnicos:

| Princípio / dispositivo (LGPD) | Controle técnico correspondente |
|---|---|
| **Finalidade** (art. 6º, I) | *Views* por finalidade declarada; catálogo de dados documentado |
| **Adequação** (art. 6º, II) | Aprovação prévia do caso de uso analítico pelo DA/Encarregado |
| **Necessidade / minimização** (art. 6º, III) | Projeção de colunas; `GRANT` em nível de coluna; mascaramento |
| **Livre acesso e transparência** (art. 6º, IV e VI) | Documentação pública da política de acesso |
| **Segurança e prevenção** (art. 6º, VII e VIII; art. 46) | Menor privilégio, RLS, criptografia em trânsito (TLS) e em repouso |
| **Não discriminação** (art. 6º, IX) | Revisão de vieses em análises que subsidiem decisões automatizadas |
| **Responsabilização e prestação de contas** (art. 6º, X; art. 37) | `pgAudit`, identidade individual, retenção e integridade dos *logs* |
| **Anonimização** (arts. 5º, XI e 12) | Agregação com contagem mínima; supressão de células; ruído estatístico |
| **Operador e transferência internacional** (arts. 5º, VII; 33 a 39) | Contrato com o fornecedor de IA; cláusula de não uso para treinamento; preferência por modelo autohospedado |
| **Relatório de impacto — RIPD** (art. 38) | A ANPD pode determinar ao controlador a elaboração do relatório; como boa prática, o grupo recomenda antecipá-lo ao habilitar acesso assistido por IA a dados pessoais |
| **Encarregado / DPO** (art. 41) | Aprovação formal do caso de uso; canal de comunicação com titulares e ANPD |

A ANPD, no **Radar Tecnológico nº 3 — Inteligência Artificial Generativa** (2024), analisa
expressamente riscos de raspagem de dados, geração de conteúdo sintético e **compartilhamento de
dados pessoais em sistemas de IA generativa** à luz dos princípios da transparência e da
necessidade. Em 2025, a **Nota Técnica nº 12/2025/CON1/CGN/ANPD** consolidou as contribuições da Tomada de
Subsídios sobre Inteligência Artificial e Revisão de Decisões Automatizadas — cujo foco central é a
regulamentação do art. 20 da LGPD, mas que também reuniu manifestações sobre transparência
algorítmica, governança de IA e uso de dados pessoais em sistemas automatizados. Trata-se, portanto,
de um ambiente regulatório em consolidação, no qual a documentação prévia dos controles é o que
confere segurança jurídica à organização.

---

### 1.5 Atuação do DBA no cenário de IA

A tese desta seção é que o papel do DBA **se desloca**, mas não perde relevância — ao contrário,
torna-se mais estratégico. Ele deixa de ser o *executor de consultas sob demanda* e passa a ser o
**arquiteto do ambiente em que a IA opera com segurança**.

#### a) Definir e manter esquemas — agora também como insumo para a IA

Além do papel tradicional, o DBA passa a manter um **dicionário de dados vivo**, com
`COMMENT ON TABLE` e `COMMENT ON COLUMN` preenchidos, classificação de sensibilidade por coluna
(público / interno / restrito / pessoal / pessoal sensível) e *views* de negócio nomeadas em
linguagem compreensível. **Um esquema bem documentado é, simultaneamente, um controle de qualidade
e um controle de segurança**: reduz a alucinação da IA e delimita o que ela pode sequer imaginar
consultar.

```sql
COMMENT ON COLUMN vendas.clientes.cpf IS
  'DADO PESSOAL — acesso restrito ao papel_compliance. Uso analítico apenas via
   analitico.vw_clientes_visiveis (mascarado). Auditado por pgaudit.role = auditor_pii.';
```

#### b) Redesenhar políticas de acesso

Tarefa contínua, não pontual: mapear os acessos existentes, revogar privilégios herdados
historicamente, migrar concessões diretas para papéis, implantar *views* e RLS e realizar
**recertificação periódica de acessos** (revisão trimestral, com `VALID UNTIL` forçando reavaliação).
O DBA deve executar auditorias regulares de permissão:

```sql
-- Quem tem acesso direto às tabelas-base (deveria ser conjunto vazio para analistas)?
SELECT grantee, table_schema, table_name, privilege_type
FROM   information_schema.role_table_grants
WHERE  table_schema = 'vendas'
  AND  grantee NOT IN ('postgres', 'papel_aplicacao')
ORDER  BY grantee, table_name;

-- Existe algum papel de negócio com atributos perigosos?
SELECT rolname, rolsuper, rolcreatedb, rolcreaterole, rolbypassrls
FROM   pg_roles
WHERE  rolsuper OR rolcreaterole OR rolbypassrls;
```

#### c) Monitorar consultas geradas por IA e detectar abusos

O DBA passa a operar um **observatório de carga analítica**:

```sql
-- Consultas em execução há mais de 2 minutos
SELECT pid, usename, application_name, state,
       now() - query_start AS duracao,
       left(query, 120) AS consulta
FROM   pg_stat_activity
WHERE  state = 'active'
  AND  now() - query_start > interval '2 minutes'
ORDER  BY duracao DESC;

-- Maiores consumidoras acumuladas de tempo
SELECT userid::regrole AS usuario, calls, round(total_exec_time) AS ms_total,
       round(mean_exec_time) AS ms_medio, rows,
       left(query, 100) AS consulta
FROM   pg_stat_statements
ORDER  BY total_exec_time DESC
LIMIT  20;

-- Encerramento controlado (cancelar antes de terminar)
SELECT pg_cancel_backend(pid);      -- aborta a consulta, mantém a conexão
SELECT pg_terminate_backend(pid);   -- derruba a sessão
```

Complementarmente, o DBA define **alertas automáticos**: sessões `idle in transaction` acima do
limite, crescimento anômalo de arquivos temporários, picos de leitura sobre objetos classificados
como sensíveis e volume atípico de linhas retornadas por usuário.

#### d) Orientar o uso responsável da IA

Função **educativa e normativa**, frequentemente subestimada. Cabe ao DBA, em conjunto com o
Encarregado e a área de segurança:

- publicar uma **política de uso de IA sobre dados corporativos**, definindo quais ferramentas são
  autorizadas e o que **nunca** pode ser colado em prompt (dados reais, credenciais, DDL completo
  de tabelas sensíveis);
- disponibilizar um **esquema sintético/mascarado** que o usuário possa compartilhar livremente com
  a IA para obter a consulta, executando-a depois no ambiente real;
- treinar os usuários em leitura de `EXPLAIN (ANALYZE, BUFFERS)`, para que saibam avaliar o custo
  antes de executar;
- estabelecer o hábito de validação: `LIMIT 100` na exploração, conferência de contagens contra uma
  fonte conhecida, verificação de duplicidade após junções;
- exigir **revisão humana obrigatória** para qualquer DDL ou DML gerado por IA.

#### e) Manter *backups*, índices e desempenho

A base do ofício permanece:

- ***backups* com PITR** (arquivamento de WAL, `pgBackRest` ou `barman`) e **testes periódicos de
  restauração** — *backup* não testado não é *backup*;
- **índices ajustados** ao padrão de consulta emergente, incluindo índices funcionais, parciais e,
  quando cabível, `pg_trgm` para buscas textuais;
- gestão de **`autovacuum`**, *bloat* e estatísticas do otimizador (`ANALYZE`);
- **capacidade e replicação**, com dimensionamento da réplica analítica;
- **atualização de versões**, aplicando correções de segurança do PostgreSQL.

---

### 1.6 Análise crítica: qual a melhor abordagem?

#### O que **não** funciona

**(i) Proibir a IA.** Ineficaz e contraproducente. A proibição gera *shadow IT*: o usuário usa a
ferramenta no celular, fora de qualquer registro. Além disso, descarta ganho real de produtividade
analítica.

**(ii) Confiar em instruções dentro do prompt.** Escrever "não retorne CPF" no *system prompt* é um
controle **probabilístico**. LLMs processam instruções e dados pelo mesmo canal, sem separação
estrutural — o que torna a injeção de prompt (LLM01:2025) estruturalmente difícil de eliminar.
Nenhum controle cuja eficácia dependa de o modelo "decidir obedecer" pode ser classificado como
controle de segurança.

**(iii) Reintroduzir o DBA como aprovador de cada consulta.** Recria o gargalo que se pretendia
eliminar e, pior, **não escala**: revisar manualmente cinquenta consultas de sessenta linhas por dia
gera fadiga e aprovação automática — o pior dos dois mundos.

**(iv) Apostar apenas em mascaramento na saída.** Filtrar a resposta *depois* de o dado ter sido
lido significa que ele **já saiu do banco**. O controle precisa estar no acesso, não na apresentação.

#### A abordagem defendida pelo grupo

**Defesa em profundidade com confiança zero sobre a consulta gerada por IA, aplicando a segurança
no servidor de banco de dados e não no prompt.** Sete decisões arquiteturais, em ordem de
implantação recomendada:

1. **Identidade individual, sempre.** Nenhuma credencial compartilhada. Sem isso, nenhum outro
   controle é auditável. *Primeiro passo, inegociável.*
2. **Réplica somente leitura para toda a carga analítica**, com
   `default_transaction_read_only = on`. Elimina de uma só vez os riscos de DML destrutivo e de
   impacto sobre a produção. *Maior retorno pelo menor esforço.*
3. **Camada semântica como única superfície de acesso.** Analistas recebem `USAGE` no esquema
   `analitico` e `SELECT` apenas em *views*; **zero** privilégio sobre tabelas-base. A IA "vê"
   somente o que a organização decidiu expor.
4. **RLS nas tabelas que contenham recorte por titular, região ou unidade**, como rede de segurança
   caso alguma tabela seja alcançada por outro caminho.
5. **Limites de recursos por papel** (`statement_timeout`, `work_mem`, `CONNECTION LIMIT`,
   `idle_in_transaction_session_timeout`), transformando falha catastrófica em erro recuperável.
6. **Auditoria com `pgAudit`, exportada para armazenamento imutável**, com segregação entre quem
   concede e quem audita.
7. **Governança da ferramenta de IA.** Preferência por **modelo autohospedado** dentro do perímetro
   (eliminando integralmente o Risco 4) ou, quando isso for inviável, contrato com cláusula
   expressa de não retenção e não uso para treinamento, precedido de **relatório de impacto à
   proteção de dados pessoais** — instrumento previsto no art. 38 da LGPD, cuja elaboração o grupo
   recomenda como boa prática — e de aprovação do Encarregado.

#### Justificativa

O argumento decisivo é de **natureza do controle**. Comparem-se duas frases:

> *"Instruímos a IA a não expor CPF."*
> *"O papel `papel_analista_comercial` não possui privilégio `SELECT` sobre a coluna `clientes.cpf`."*

A primeira é uma **expectativa comportamental** sobre um sistema estatístico; a segunda é uma
**propriedade verificável do sistema**, demonstrável por uma consulta ao catálogo e reproduzível
em auditoria. Somente a segunda é oponível a um auditor, à ANPD ou a um titular de dados.

Há ainda um argumento de **eficiência organizacional**: controles bem projetados **liberam**, em vez
de restringir. Quando o analista tem à disposição uma camada semântica limpa, com nomes claros e
dados já mascarados, ele obtém mais autonomia e menos atrito do que teria pedindo consultas ao DBA —
e a IA produz consultas melhores, porque o modelo apresentado a ela é menor, mais simples e
semanticamente coerente. **Segurança e produtividade, aqui, não são antagônicas: derivam do mesmo
investimento.**

Por fim, uma **analogia** que resume a posição do grupo: no trânsito, não se depende da promessa de
que todo motorista dirigirá com prudência. Projetam-se **guard-rails, redutores de velocidade e
limitadores** — controles que atuam independentemente da intenção e da perícia do condutor. A IA
generativa é um condutor rápido, confiante e ocasionalmente distraído. O papel do DBA não é sentar
no banco do carona corrigindo o volante a cada curva: é **projetar a via**.

---

## 2. Exemplos e Casos

### 2.1 Exemplo completo em PostgreSQL — do risco ao controle

#### Situação de risco (o que a IA tende a gerar)

```sql
-- Solicitação do usuário: "quero as vendas do último trimestre por cliente"
SELECT *
FROM   vendas.clientes  c
JOIN   vendas.pedidos   p ON p.id_cliente = c.id_cliente
JOIN   vendas.itens     i ON i.id_pedido  = p.id_pedido
WHERE  p.data_pedido >= '2026-04-01';
```

Três defeitos simultâneos: **(1)** `SELECT *` traz CPF, endereço, telefone e e-mail — dados
desnecessários à pergunta; **(2)** a junção com `itens` **multiplica as linhas** de pedido, de modo
que qualquer `SUM` posterior sobre valores do pedido ficará inflado; **(3)** sem `LIMIT` e sem
recorte superior de data, a consulta varre integralmente as três tabelas.

#### Controle aplicado — camada semântica

```sql
CREATE SCHEMA IF NOT EXISTS analitico;

CREATE OR REPLACE VIEW analitico.vw_clientes_visiveis
WITH (security_barrier = true) AS
SELECT c.id_cliente,
       c.nome_fantasia,
       regexp_replace(c.cpf, '^(\d{3})\d{6}(\d{2})$', '\1.***.***-\2') AS cpf_mascarado,
       c.uf,
       c.cidade,
       c.segmento
FROM   vendas.clientes c
WHERE  c.ativo IS TRUE
  AND  c.data_exclusao IS NULL;

-- View de fatos já na granularidade correta: evita o fan-out por construção
CREATE OR REPLACE VIEW analitico.vw_vendas_por_cliente_mes AS
SELECT p.id_cliente,
       date_trunc('month', p.data_pedido)::date AS mes,
       count(DISTINCT p.id_pedido)              AS qtd_pedidos,
       sum(p.valor_total)                       AS valor_total
FROM   vendas.pedidos p
WHERE  p.situacao = 'CONCLUIDO'
GROUP  BY 1, 2;
```

#### Controle aplicado — papéis e permissões

```sql
CREATE ROLE papel_analista_comercial NOLOGIN;

REVOKE ALL   ON SCHEMA vendas    FROM papel_analista_comercial;
GRANT  USAGE ON SCHEMA analitico TO   papel_analista_comercial;
GRANT  SELECT ON analitico.vw_clientes_visiveis        TO papel_analista_comercial;
GRANT  SELECT ON analitico.vw_vendas_por_cliente_mes   TO papel_analista_comercial;

CREATE ROLE joao.pereira LOGIN CONNECTION LIMIT 3 VALID UNTIL '2026-12-31';
GRANT papel_analista_comercial TO joao.pereira;

-- Parâmetros de sessão: aplicados ao papel de LOGIN (não são herdados do grupo)
ALTER ROLE joao.pereira SET statement_timeout             = '45s';
ALTER ROLE joao.pereira SET default_transaction_read_only = on;
ALTER ROLE joao.pereira SET search_path                   = 'analitico';
```

#### Resultado

A mesma pergunta de negócio passa a ser respondida assim:

```sql
SELECT c.nome_fantasia, c.uf, v.mes, v.qtd_pedidos, v.valor_total
FROM   vw_vendas_por_cliente_mes v
JOIN   vw_clientes_visiveis      c USING (id_cliente)
WHERE  v.mes >= date_trunc('month', current_date - interval '3 months')
ORDER  BY v.valor_total DESC
LIMIT  100;
```

Consulta **mais simples de gerar corretamente pela IA**, **sem exposição de dado pessoal**,
**sem risco de fan-out**, com **teto de tempo de execução** e **rastro de auditoria individual**.
A tentativa de `SELECT * FROM vendas.clientes` é rejeitada pelo servidor — resposta determinística,
independente da formulação do prompt. A mensagem varia conforme a configuração, e a distinção é
instrutiva:

- se o papel **não tem `USAGE`** no esquema `vendas`, o erro é `permission denied for schema vendas`,
  pois a verificação de esquema precede a de tabela;
- se o papel tem `USAGE` no esquema mas não possui privilégio sobre as colunas solicitadas, o erro é
  `permission denied for table clientes`.

Em ambos os casos o dado não sai. A diferença importa para o DBA porque revela **em qual camada o
bloqueio ocorreu** — informação útil ao diagnosticar se a política de acesso está completa.

### 2.2 Caso aplicado: clínica médica (dados pessoais sensíveis)

Uma clínica com prontuário eletrônico em PostgreSQL autoriza o setor de faturamento a produzir
relatórios com auxílio de IA. O risco é qualitativamente superior: **diagnóstico e histórico clínico
são dados pessoais sensíveis** (LGPD, art. 5º, II), com hipóteses legais restritas (art. 11).

**Solução adotada:**

```sql
-- Faturamento acessa procedimento e valor, jamais diagnóstico
CREATE OR REPLACE VIEW analitico.vw_faturamento
WITH (security_barrier = true) AS
SELECT a.id_atendimento,
       a.data_atendimento,
       a.id_convenio,
       p.codigo_tuss,
       p.valor_procedimento,
       md5(a.id_paciente::text || current_setting('app.salt')) AS paciente_pseudonimo
FROM   clinica.atendimentos a
JOIN   clinica.procedimentos p USING (id_atendimento);
-- Note: a coluna diagnostico_cid não é projetada — logo, é inalcançável pelo papel

-- Corpo clínico: acesso restrito aos próprios pacientes, via RLS
ALTER TABLE clinica.prontuarios ENABLE ROW LEVEL SECURITY;
ALTER TABLE clinica.prontuarios FORCE  ROW LEVEL SECURITY;

CREATE POLICY politica_medico_responsavel ON clinica.prontuarios
    FOR SELECT TO papel_corpo_clinico
    USING (id_medico_responsavel = current_setting('app.id_medico')::int);
```

Observe-se que a pseudonimização por *hash* com *salt* **não** torna o dado anônimo na acepção do
art. 12 da LGPD — permanece dado pessoal, sujeito à lei —, mas reduz a exposição no ambiente
analítico e permite ligação entre atendimentos sem revelar identidade.

### 2.3 O limite do controle técnico: o vazamento que o SGBD não alcança

Os dois casos anteriores têm em comum o fato de serem inteiramente solucionáveis dentro do banco de
dados. O **Risco 4** — vazamento por prompt — não é.

Considere a sequência: o analista tem acesso apenas a `vw_clientes_visiveis`, com CPF mascarado, sob
`statement_timeout` e auditado por `pgAudit`. Todos os controles funcionam. Para escrever a consulta,
porém, ele precisa explicar à ferramenta de IA o que quer, e para isso cola no prompt a estrutura das
*views*, os nomes das colunas e algumas linhas de resultado para ilustrar o formato desejado. Nesse
instante, dados que o SGBD protegeu com rigor **saem da organização por um canal sobre o qual o SGBD
não tem qualquer jurisdição**.

**Lição:** nenhum `GRANT`, `REVOKE` ou política RLS impede esse vazamento. É um problema de
**governança**, que exige política escrita de uso de IA, definição de ferramentas autorizadas,
disponibilização de esquema sintético para uso em prompts e, idealmente, **modelo executado dentro
do perímetro organizacional**. Esse é exatamente o ponto em que a atuação do DBA precisa se articular
com a do Encarregado de Dados e da segurança da informação: **a fronteira técnica do SGBD não
coincide com a fronteira do risco**. Reconhecer esse limite é parte da competência técnica — o DBA
que acredita ter resolvido o problema apenas com privilégios protegeu o banco e deixou o dado sair
pela porta ao lado.

---

### 2.4 Validação empírica dos exemplos

Todos os comandos apresentados neste trabalho foram executados em uma instância **PostgreSQL 16.14**
sobre Ubuntu 24.04, com base de teste contendo clientes, pedidos e itens. Os resultados abaixo foram
observados diretamente, e não apenas presumidos.

| # | O que foi testado | Resultado observado |
|---|---|---|
| 1 | `SELECT *` na tabela-base, papel sem `USAGE` no esquema | `ERROR: permission denied for schema vendas` |
| 2 | `SELECT *` na tabela-base, papel com `USAGE` e `GRANT` por coluna | `ERROR: permission denied for table clientes` |
| 3 | `SELECT cpf` (coluna não concedida) | `ERROR: permission denied for table clientes` |
| 4 | `SELECT id_cliente, cidade, uf` (colunas concedidas) | 2 linhas retornadas |
| 5 | Consulta via camada semântica (junção das duas *views*) | 3 linhas, sem qualquer dado pessoal |
| 6 | Mascaramento de CPF na *view* | `12345678901` → `123.***.***-01` |
| 7 | `INSERT` com `default_transaction_read_only = on` | Bloqueado |
| 8 | Herança de parâmetros: papel de grupo com `statement_timeout = 999s` | **Não herdado** — prevaleceu `45s` do papel de login |
| 9 | `SHOW statement_timeout` no papel de login | `45s`, conforme `ALTER ROLE` |
| 10 | `SET statement_timeout='2s'` + `pg_sleep(10)` | `ERROR: canceling statement due to statement timeout` |
| 11 | RLS sem `app.uf_do_usuario` definido | 0 linhas visíveis |
| 12 | RLS com contexto `'RO'` | 4 linhas visíveis |
| 13 | RLS com contexto `'SP'` | 0 linhas visíveis |
| 14 | Mesma consulta como superusuário, com `FORCE ROW LEVEL SECURITY` | 4 linhas — **superusuário ignora RLS** |

**Dois achados merecem destaque, pois só apareceram na execução:**

**(a) Parâmetros de sessão não são herdados por papel de grupo.** O teste 8 é decisivo. Definiu-se
`statement_timeout = 999s` no papel `papel_analista_comercial` (`NOLOGIN`) e, ao conectar com o
usuário membro daquele grupo, o valor efetivo continuou sendo `45s`, definido no papel de login. Ou
seja: enquanto os **privilégios** (`GRANT`) são herdados pelo pertencimento ao grupo, os
**parâmetros de configuração não são**. Aplicar `statement_timeout` a um papel de grupo produz a
ilusão de controle sem controle algum. A verificação correta é consultar `pg_db_role_setting` ou
executar `SHOW` já conectado como o usuário final.

**(b) O `FORCE ROW LEVEL SECURITY` não alcança o superusuário.** O teste 14 confirma que a política
de linha, ainda que forçada, é ignorada por quem detém o atributo `SUPERUSER` (ou `BYPASSRLS`). Isso
reforça, na prática, a recomendação da seção 1.4.3: **nenhum usuário analítico, nenhuma ferramenta de
BI e nenhum agente de IA devem se conectar como superusuário** — fazê-lo anula toda a arquitetura de
segurança em uma única linha de configuração.

**Demonstração numérica do Risco 1 (fan-out).** Com três pedidos concluídos somando **R$ 1.800,00**,
a junção indevida com a tabela de itens — padrão frequente em SQL gerado por IA — produziu
**R$ 2.800,00**, uma superestimativa de **55,6%**. Nenhum erro foi exibido: a consulta executou com
sucesso e devolveu o número errado.

**Demonstração da semântica de `NULL`.** Com 4 pedidos na base, sendo um com `situacao IS NULL`, o
filtro `WHERE situacao <> 'CANCELADO'` retornou apenas **3 linhas**, descartando silenciosamente a
quarta — pois `NULL <> 'CANCELADO'` avalia como *unknown*, e não como verdadeiro.

---

## 3. Referências

*Nota do grupo: esta lista contém apenas fontes efetivamente consultadas e verificadas pelos
autores. Obras conhecidas da área que não foram acessadas diretamente durante a elaboração deste
trabalho foram deliberadamente omitidas, em vez de citadas por reputação.*

**Obra de referência da disciplina**

- SILBERSCHATZ, Abraham; KORTH, Henry F.; SUDARSHAN, S. **Database System Concepts**. 7. ed.
  McGraw-Hill, 2019. *Chapter 1: Introduction* — slides oficiais em PDF disponibilizados pelos
  autores. Slides 1.17 (*Data Definition Language* / dicionário de dados), 1.32 (*Database Users*)
  e 1.33 (*Database Administrator*). Disponível em:
  https://www.db-book.com/slides-dir/PDF-dir/ch1.pdf. Acesso em: 19 ago. 2026.
- SILBERSCHATZ, Abraham; KORTH, Henry F.; SUDARSHAN, S. **Sistema de banco de dados**. 7. ed.
  Rio de Janeiro: LTC, 2020. ISBN 9788595157330 (impresso); 9788595157552 (e-book).
  Edição brasileira da obra acima. Estrutura de capítulos conferida no índice oficial da 7ª edição:
  Cap. 1 (Introdução), Cap. 4 (SQL intermediária — autorização e *views*), Cap. 17 (Transações).

**Bibliografia básica da disciplina**

- PAIXÃO-CORTES, Vanessa Stangherlin Machado. Projeto de BD: criando BD. In: PICHETTI, Roni
  Francisco; VIDA, Edinilson da Silva; PAIXÃO-CORTES, Vanessa Stangherlin Machado. **Banco de
  dados**. Porto Alegre: SAGAH, 2021. p. 61-72. E-book. ISBN 9786556900186.
  Trechos utilizados: p. 64 e 67 (relação, atributo, tupla, domínio, chave primária e estrangeira);
  p. 65 (responsabilidade do DBA na condução do projeto e interação com usuários); p. 69-70
  (elaboração dos modelos conforme o fluxo de utilização das tabelas; índices como estruturas
  auxiliares de recuperação).

**Material do curso**

- YERCO, Marco. **Perfis de Usuários de Banco de Dados**. Cafegeek — Curso de Banco de Dados,
  seção 1.7 (Conceitos Fundamentais), 27 jan. 2026. Disponível em:
  https://cafegeek.eti.br/curso/banco-de-dados/conceitos-fundamentais/usuarios-de-banco-de-dados/
  Acesso em: 19 ago. 2026.
- YERCO, Marco. **Regras das atividades teóricas**. Cafegeek — Curso de Banco de Dados, seção 8.6,
  10 ago. 2026. Disponível em:
  https://cafegeek.eti.br/curso/banco-de-dados/atividades/regras-das-atividades-teoricas/
  Acesso em: 19 ago. 2026.

**Documentação técnica**

- POSTGRESQL GLOBAL DEVELOPMENT GROUP. **PostgreSQL Documentation**. Disponível em:
  https://www.postgresql.org/docs/ — seções sobre papéis de banco de dados, privilégios, políticas
  de segurança em nível de linha, `CREATE VIEW`, `CREATE POLICY`, `GRANT` e parâmetros de
  configuração de sessão. Todos os comandos apresentados neste trabalho foram redigidos com base
  nessa documentação.

**Legislação e regulação**

- BRASIL. **Lei nº 13.709, de 14 de agosto de 2018** — Lei Geral de Proteção de Dados Pessoais
  (LGPD). Dispositivos referenciados: art. 5º (II, VII, XI), art. 6º (I a X), art. 11, art. 12,
  art. 18, arts. 33 a 39, art. 41, art. 46 e art. 48.
- AUTORIDADE NACIONAL DE PROTEÇÃO DE DADOS (ANPD). **Radar Tecnológico nº 3 — Inteligência
  Artificial Generativa**. Brasília: ANPD, nov. 2024. Estudo elaborado pela Coordenação-Geral de
  Tecnologia e Pesquisa (CGTP). Disponível em:
  https://www.gov.br/anpd/pt-br/centrais-de-conteudo/documentos-tecnicos-orientativos
- AUTORIDADE NACIONAL DE PROTEÇÃO DE DADOS (ANPD). **Nota Técnica nº 12/2025/CON1/CGN/ANPD** —
  Consolidação das contribuições recebidas na Tomada de Subsídios sobre Inteligência Artificial e
  Revisão de Decisões Automatizadas (contribuições recebidas entre 06/11/2024 e 24/01/2025;
  resultados apresentados em 15/05/2025). Processo SEI/ANPD nº 00261.006920/2024-46. Disponível em:
  https://www.gov.br/anpd/pt-br/acesso-a-informacao/participacao-social/outras-acoes/documentos/ts-06-2024-nt-12-2025-consolidacao-das-contribuicoes.pdf

**Segurança de aplicações de IA**

- OWASP GEN AI SECURITY PROJECT. **OWASP Top 10 for LLM Applications 2025 (v2.0)**. OWASP
  Foundation, publicado em 18 nov. 2024. Riscos referenciados: LLM01 — *Prompt Injection*;
  LLM02 — *Sensitive Information Disclosure*; LLM06 — *Excessive Agency*; LLM09 — *Misinformation*;
  LLM10 — *Unbounded Consumption*. Disponível em: https://genai.owasp.org/llm-top-10/
  Acesso em: 19 ago. 2026.

---

## 4. Conclusões

**1. A IA não inventou o problema — ela removeu o freio.** Todos os riscos analisados (SQL incorreto,
exposição de dado pessoal, consulta pesada, privilégio excessivo) já existiam no acesso direto ao
SGBD. O que mudou foi a **frequência, a velocidade e a complexidade** com que eles se manifestam,
porque a IA desacoplou a *capacidade de produzir SQL* da *compreensão do que aquele SQL faz*.

**2. Segurança de dados é propriedade do servidor, não do prompt.** O aprendizado conceitual mais
importante do trabalho é a distinção entre **controle determinístico** (`GRANT`, `REVOKE`, RLS,
`statement_timeout` — verificáveis, auditáveis, oponíveis a terceiros) e **controle probabilístico**
(instruções em linguagem natural dirigidas ao modelo). Apenas o primeiro constitui, tecnicamente,
um controle de segurança.

**3. A *view* é o instrumento mais eficiente do arsenal.** Ela reúne, em um único objeto, minimização
de dados (LGPD, art. 6º, III), simplificação do modelo apresentado à IA — o que **reduz erros
semânticos** — e desacoplamento entre consumo analítico e modelo físico. É o raro caso em que
segurança, conformidade, qualidade e desempenho apontam para a mesma decisão de projeto.

**4. Sem identidade individual, nada mais funciona.** Credenciais compartilhadas invalidam a
auditoria, e sem auditoria não há detecção, investigação nem prestação de contas. Este é o
**pré-requisito lógico** de todo o restante da arquitetura.

**5. O papel do DBA se eleva.** A hipótese ingênua de que a IA tornaria o DBA dispensável se inverte:
quanto mais consultas autônomas são geradas, **mais crítica** se torna a figura de quem projeta o
ambiente onde elas rodam. O DBA migra da função de *executor de consultas* para a de **engenheiro
de governança de dados** — projetando *views*, papéis, políticas de linha, limites de recurso e
trilhas de auditoria.

**6. A fronteira técnica do SGBD não coincide com a fronteira do risco.** O vazamento por prompt
(Risco 4) escapa integralmente ao alcance do PostgreSQL. Isso demonstra que a proteção de dados no
uso de IA é um problema **sociotécnico**, exigindo articulação entre DBA, Encarregado de Dados,
segurança da informação e as áreas de negócio — com política escrita, ferramenta autorizada e,
sempre que viável, **modelo executado dentro do perímetro organizacional**.

**7. Controles bem projetados ampliam a autonomia.** Contrariando a intuição, a camada semântica
oferece ao analista mais liberdade do que ele teria dependendo da fila do DBA — e faz a IA produzir
consultas melhores, porque o modelo exposto é menor e semanticamente coerente. **Segurança e
produtividade, neste cenário, são produto do mesmo investimento arquitetural.**

---

### Nota metodológica: o uso de IA nesta própria atividade

Coerentemente com o tema analisado e com as regras da disciplina — que **incentivam** o uso de IA
desde que o aluno demonstre compreensão, revise as respostas e corrija imprecisões —, o grupo
registra que empregou ferramenta de IA generativa como apoio à redação e à organização deste
trabalho, submetendo o resultado ao mesmo tipo de **auditoria** que aqui se defende para o DBA:

1. **Verificação de definições contra fonte primária.** As definições de DBA e de perfis de usuário
   foram conferidas nos **slides oficiais do Capítulo 1** disponibilizados pelos autores da obra de
   referência em `db-book.com`, e não aceitas pela plausibilidade da redação. A verificação confirmou
   a enumeração das funções do DBA (slide 1.33) e a existência de exatamente quatro tipos de
   usuários (slide 1.32). As definições de relação, tupla, atributo, domínio e chaves foram
   conferidas diretamente no capítulo *Projeto de BD: criando BD* (PAIXÃO-CORTES, 2021, p. 61-72),
   da bibliografia básica da disciplina, acessado pela biblioteca virtual da instituição.
2. **Correção de uma imprecisão relevante.** A primeira versão tratava "usuário especialista" e
   "usuário sofisticado" como sinônimos. A leitura do material da disciplina revelou que o termo
   *especialista* designa quem **cria aplicações especializadas** — o que levou à reescrita da
   seção 1.2 e à formulação da tese sobre a **convergência de perfis** provocada pela IA.
3. **Validação prática do SQL.** Todos os exemplos foram executados em instância PostgreSQL 16.14,
   com os resultados registrados na seção 2.4. A execução revelou **dois erros na primeira versão do
   texto**, ambos corrigidos: (i) parâmetros aplicados a papéis de grupo, que na prática não são
   herdados pelos membros; e (ii) a mensagem de erro esperada ao negar acesso à tabela-base, que
   varia conforme o papel possua ou não `USAGE` no esquema. Nenhum dos dois seria detectável apenas
   pela leitura do código.
4. **Conferência de referências.** As fontes foram acessadas diretamente; nenhuma citação foi
   incluída a partir de indicação da IA sem verificação da existência e do conteúdo do documento.

Este registro não é acessório: ele é a **aplicação reflexiva da tese central do trabalho**. Assim
como o DBA não confia na consulta gerada pela IA e a submete a controles verificáveis, o grupo não
confiou no texto gerado e o submeteu a checagem contra fontes. **Em ambos os casos, a IA amplia a
capacidade de produção, mas a responsabilidade pela correção permanece integralmente humana.**



https://github.com/SEU-USUARIO/atividade-bd-g1-05 `[INSERIR URL REAL DO REPOSITÓRIO]`
