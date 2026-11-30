# REIVRO — handoff de engenharia e operação

Checkpoint documental: **27/11/2026, America/Sao_Paulo**. Repositório correto:
**[sovereis/REIVRO](https://github.com/sovereis/REIVRO)**. Não usar `sovereigns/REIVRO`.

Este documento transfere contexto para outra conversa do Codex. Não autoriza
migrations, escritas hospedadas, deploy, despesas ou liberação da alpha. A revisão pós-003 inspecionou Git e staging em transação somente leitura. O founder reportou a execução dos cinco JWTs para Auth e RLS legada. A matriz de tarefas e as suítes do produto permanecem sem nova execução.

## 1. Leia primeiro: situação operacional

- O núcleo integrado mais recente confirmado está em
  `feat/reivro-hosted-control-plane`, **e280fa4f096ff7aa4d6d190d678982d3ea26fe49**.
- O kit operacional legível está publicado em `ops/migration-003-staging`,
  **e274c8248d56b2d155df8f30d7d5dc8e74d604a6**, filho direto de e280fa4.
  Esse commit acrescenta somente o script e suas instruções.
- O handoff original d642490 deriva de e274c82. A revisão pós-003 acrescenta scripts de auditoria e preparação JWT.
  O próprio SHA do handoff deve ser obtido por `git rev-parse HEAD` ou pelo remoto;
  ele não pode ser incluído no próprio conteúdo do commit sem circularidade.
- **001, 002 e 003 aplicadas no staging e registradas no ledger.** A auditoria independente somente leitura confirmou o estado pós-003. Não reaplicar migrations.
- **Cinco JWTs reais aprovados para Auth e RLS legada, conforme relato do founder no Windows.** A auditoria independente conferiu o inventário e a preservação dos vínculos. A matriz de tarefas do Control Plane ainda requer Agent, fixtures e autorização específica.
- Writers foram reportados suspensos pelo founder. Isso é um checkpoint histórico,
  não uma garantia permanente: reconfirmar antes de qualquer nova escrita.
- **PRIVATE ALPHA: BLOCKED. HOSTED SECURITY BOUNDARY: NOT VALIDATED.**

### Linguagem de evidência

| Termo | Significado neste handoff |
| --- | --- |
| Implementado | Código/contrato existe no Git; não implica execução real hospedada |
| Validado localmente | Há execução registrada em ambiente local/descartável, no escopo indicado |
| Observado no staging | Há inspeção administrativa somente leitura ou aplicação reportada/auditada; não implica teste com JWT de usuário |
| Reportado pelo operador | Founder executou e informou; arquivos privados não foram auditados diretamente pelo Codex |
| Pendente/bloqueado | Não há evidência suficiente; não transformar ausência de prova em PASS |

## 2. Visão do produto e arquitetura

REIVRO verifica trabalho de agentes de programação por critérios e evidências
independentes, aprende com falhas confirmadas por humanos e identifica sua
reincidência. Público inicial: desenvolvedores/equipes dos Estados Unidos.

**VERIFY → LEARN → PREVENT**, com memória híbrida:

1. Um operador aprova critérios verificáveis antes do trabalho do agente.
2. O agente entrega uma declaração e referências Git; essas entradas são não
   confiáveis. Nome do agente, stdout, exit code ou declaração de conclusão não
   são evidência autoritativa por si só.
3. VERIFY fixa BASE/HEAD, lê dados Git e avalia regras suportadas. A verificação de
   tarefas atual é estática. O compilador sintático não é um executor geral.
4. LEARN registra evidência e achados no journal. O humano confirma/rejeita e
   escolhe se uma falha deve originar política reutilizável.
5. PREVENT/Rework Firewall usa proteções aprovadas, vinculadas por digest,
   versionáveis e revogáveis. Reincidência exige identidade determinística da
   falha, tarefa/revisão distintas e evidência; sem similaridade semântica presumida.
6. Um relatório diferencia declaração, verificação, estado da proteção, decisão
   de segurança e resultado operacional. Inconclusão nunca equivale a sucesso.

**Hoje:** CLI local, SQLite privado, contratos/evidências Git e SQL Cloud Memory.
**Decisão futura consolidada (alternativa B):** CLI local com plano de controle
hospedado para autoridade humana independente; manter evolução para execução
integralmente hospedada. Não criar dependência operacional de WSL, VM local ou
computador permanentemente ligado. A Developer Preview local permanece disponível;
essa decisão não significa que o transporte remoto já foi implementado.

Fluxo remoto pretendido: CLI/agente → HTTPS autenticado → submissão persistida →
fila → worker confiável → VERIFY → Cloud Memory → revisão humana independente →
proteções. API/CLI remota/fila de tarefas ainda são contratos futuros. Adaptadores
Vercel preparados anteriormente não constituem esse fluxo hospedado validado.

## 3. Decisões e limites de confiança consolidados

- Reutilizar VERIFY, memória e Rework Firewall existentes; não criar outro Firewall.
- SQLite local e PostgreSQL hospedado têm autoridades e persistência diferentes;
  preservar ambos, sem retirar verificações independentes para reduzir duplicação.
- Contratos locais e contratos hospedados têm codificações de digest diferentes.
  No hospedado, o digest é SHA256 do texto JSONB do PostgreSQL; o futuro cliente
  deve obter/comparar o digest aprovado no servidor, não reutilizar o digest local.
- Autorização hospedada deriva de `auth.uid()` e memberships confiáveis consultados
  a cada RPC; não de metadados editáveis pelo usuário ou papel declarado pelo agente.
- Agente não aprova critérios, confirma achados, aprova/revoga políticas, produz
  resultados autoritativos ou finaliza verificações. Worker não decide como humano.
- Credenciais de reviewer ficam em contexto inacessível ao processo do agente.
  Mesmo usuário de SO, mesmo armazenamento de tokens ou perfil controlado pelo
  agente não estabelecem separação. Uma conta/browser separado só ajuda se o agente
  também não puder ler seu perfil, depurar seu processo ou controlar sua sessão.
- Administradores de PostgreSQL/hosting e o worker autoritativo são confiáveis.
  RLS não prova a verdade semântica da evidência produzida por um worker comprometido.
- Durable Execution é entrega **ao menos uma vez com efeitos idempotentes**, nunca
  promessa de execução exatamente uma vez. Claim atômico, tentativa UUID, fence,
  lease de 60 s, janela máxima da tentativa de 120 s e até três claims.
- Estados persistentes: pending, running, completed, retryable, terminal. Worker
  antigo/lease expirado não finaliza; ACK exige estado persistido que o justifique;
  falha de transporte pede reconciliação, não descarte nem aprovação.
- `one_active_guard` continua protegendo sintaxe. Políticas de tarefa múltiplas usam
  `task_policies`, sob a mesma autoridade/projeto; não relaxar o índice de sintaxe.
- Revogação e finish compartilham lock de projeto. Mudança no conjunto aprovado
  durante a execução resulta em INCONCLUSIVE.
- DRY RUN não publica GitHub Checks. Detecção sem mecanismo de bloqueio exercitado
  não deve ser chamada de prevenção efetiva.
- Execução funcional arbitrária permanece **desabilitada**. Docker/libseccomp
  isoladamente não certificam uma fronteira segura para executar PRs arbitrários.

## 4. Branches, ancestralidade e referências

HEADs remotos foram conferidos durante este handoff. Todos os itens de evolução
abaixo, até alpha e control plane, são ancestrais de e274c82, conforme
`git merge-base --is-ancestor`. Não é necessário juntá-los novamente por merge.

| Branch | SHA remoto confirmado | Conteúdo principal |
| --- | --- | --- |
| feat/reivro-integrated-core | 2d847e2abada78d73e417301e3abcd7f7b7891b5 | Base integrada e auditoria |
| feat/reivro-github-pilot-infra | d0899647f83a0a9275bda021bb7943b76e2f1957 | Preparação do piloto |
| feat/reivro-vercel-dry-run | 851180a30ba0bc1a4f86db1ef4396f0bdf156393 | Adaptadores, recuperação, configuração |
| feat/reivro-zero-cost-validation | aac34951c2936b9926f7c2e186e40dcaad101e88 | Ciclo local sem Vercel |
| feat/reivro-agent-integration | 20a9408faabf9a1425ac1f1bd1fef88fc9e72c03 | Contrato Agent Integration v1 |
| feat/reivro-agent-feedback | 3c621d0e7c1dee2b151f252c9018b861e20633e2 | Feedback e recuperação do journal |
| feat/reivro-effectiveness-benchmark | 314f9277a652c9eee7dd1be02ea37fe867b44428 | Benchmark V1 |
| feat/reivro-core-quality | 0ab1c200d012f82bebd28839558f3e37dcba44a6 | Achados independentes e benchmark V2 |
| feat/reivro-functional-regression | 5af68632565d88ab508e410f879d47b6f8ea8ba5 | Comparador funcional declarativo |
| feat/reivro-task-verification | 3f03d05d8408d372f965ff3b254342f75e243556 | Critérios estáticos de tarefas |
| feat/reivro-task-firewall | 247e78ff295337d1f53c610057167f8a7b0d80fa | Políticas e reincidência entre tarefas |
| feat/reivro-developer-preview | 40c389d35fa896dc22d8da31ef7806a645f7576d | CLI integrada e demo |
| feat/reivro-alpha-readiness | 9444d213be0907ad77ee6a2d77c3bf17101cd1e6 | Kit alpha e recuperação local |
| feat/reivro-hosted-control-plane | e280fa4f096ff7aa4d6d190d678982d3ea26fe49 | Fundação e correção de identidade da execução |
| ops/migration-003-staging | e274c8248d56b2d155df8f30d7d5dc8e74d604a6 | Script operacional e instruções |

A landing `feat/landing-page-v01`, SHA
`92290d47b4d43746438e70678f7c25b5e4d5df7c`, **não é ancestral** de e274c82.
Não alterá-la nem tentar consolidá-la nesta missão. O HEAD remoto de main observado
é `3e36dbdb76bd859a0f039a156d9e9a6ef8b0b6ae`; main não é a base deste handoff.

Commit `b45872befab5b771f7b80ae8c8db054848a53ca6` contém a primeira 003, com colisão
entre execução de tarefa/sintaxe. **Não aplicar essa versão antiga.** A correção
aprovada está em e280fa4. SHAs antigos das missões são referências históricas, não
um pedido para reiniciar o desenvolvimento a partir delas.

## 5. Inventário de capacidades e arquivos

| Capacidade | Implementação principal | Evidência disponível | Limite atual |
| --- | --- | --- | --- |
| VERIFY sintático | server/scop_verify.py; server/scop_verify_syntax.py | BASE/HEAD, fonte/blob e compilação isolada em testes locais | Não comprova semântica funcional geral |
| Secure Runner sintático | server/scop_firewall_sandbox.py; server/scop_verify_syntax.py | Subprocesso/limites/libseccomp no caminho sintático | Não habilita execução arbitrária |
| Memória/Firewall local | server/scop_firewall.py; server/scop_firewall_memory.py | Journal, revisão, aprovação, artefato, revogação e ciclo local | Autoridade local depende da separação real de contas |
| Cloud Memory/Checks worker | server/scop_firewall_checks.py; supabase/staging/001_firewall.sql | SQL/worker locais e inspeção administrativa do staging | Leitura legada com cinco JWTs aprovada conforme relato do founder |
| Durable Execution | supabase/staging/002_durable_execution.sql; testes de recovery | Testes PostgreSQL locais; 002 aplicada/auditada no staging | Recuperação via fila hospedada não validada |
| Vercel ASGI/Queues/Sandbox | server/scop_firewall_vercel.py; ops/vercel-pilot/app.py; worker.py; vercel.json | Adaptadores e testes locais, configuração preparada | Sem ensaio hospedado; plano/custos/disponibilidade não confirmados |
| Agent Integration/Feedback | server/scop_agent_integration.py; server/scop_agent_feedback.py; ops/agent-integration/ | Contratos, CLI, feedback sanitizado, retry/correção limitada | Ciclo completo com cliente real e operador separado pendente |
| Comparador funcional | server/scop_verify_functional.py; docs/FUNCTIONAL_REGRESSION.md | 17 observações declarativas esperadas | Zero execuções funcionais reais; executor bloqueado |
| Task Verification v1 | server/scop_task_verification.py; docs/TASK_COMPLETION_VERIFICATION.md | Arquivo obrigatório, mudança requerida, escopo, proteção, evidência e revisão | VERIFIED cobre critérios estáticos aprovados, não objetivo semântico completo |
| Task Firewall | server/scop_task_policy.py; docs/TASK_FIREWALL.md | Reincidência, aprovação, correção e revogação locais | Não habilitar regra remota sem matriz hospedada |
| Developer Preview | reivro; server/scop_preview.py; server/scop_preview_demo.py | CLI humana/JSON, instalação/demo locais | WSL/segunda máquina/alpha externa não validados |
| Hosted control plane | supabase/staging/003_control_plane.sql; docs/HOSTED_CONTROL_PLANE.md | RLS/RPCs/roles, concorrência e restore em PostgreSQL descartável | 003 confirmada no staging; matriz JWT de tarefas e transporte remoto pendentes |

Documentos de entrada: `docs/DEVELOPER_PREVIEW.md`, `docs/alpha/README.md`,
`docs/alpha/VALIDATION.md`, `docs/HOSTED_CONTROL_PLANE.md`,
`docs/ENGINEERING_QUALITY_GATE.md`, `docs/AGENT_INTEGRATION.md`,
`docs/CLOUD_MEMORY_ZERO_COST.md`, `ops/vercel-pilot/README.md` e
`ops/vercel-pilot/staging/CONTROL_PLANE_003_LOCAL.md`.

Atenção a documentos históricos: `docs/PRODUCT.md` e `docs/INTEGRATION_BASELINE.md`
contêm inventários de fases anteriores; alguns itens então planejados já foram
implementados. `docs/HOSTED_CONTROL_PLANE.md` ainda menciona backup pendente e
nenhuma migration aplicada na época de sua escrita. O checkpoint operacional
mais recente é a seção seguinte; não tratar frases históricas como estado atual.

## 6. Missão 6.4: recuperação, staging e migrations

### Destinos

- Único staging permitido: **lbklqqqbmeyseeccdqog**.
- Produção proibida: **hnlmnswotenppgdqxvkv**. Nunca conectar para operar/testar.
- Session Pooler validado pelo founder: `aws-1-us-west-1.pooler.supabase.com`,
  porta `5432`, usuário `postgres.lbklqqqbmeyseeccdqog`, banco `postgres`,
  SSL `verify-full`. Não confundir esse acesso SQL com JWTs de usuários.
- Plano Free e tamanho abaixo da franquia foram observados em missão anterior.
  Quotas, egress e custos atuais não foram revalidados; não assumir gratuidade
  ilimitada. Ativação Vercel foi adiada por orçamento zero.

### Recuperação aceita — evidência reportada pelo founder

Backup CUSTOM de 432353 bytes, 664 entradas TOC, origem PostgreSQL 17.12.
Restauração seletiva para PostgreSQL 19 local e isolado, porta 55464, exit 0.
Abrange Auth necessário e o escopo SQL REIVRO, não recuperação integral Supabase.

O founder reportou: sete tabelas com SHA256 equivalentes (auth.users e as seis
originais de reivro_cloud), histórico de decisões preservado; papéis/memberships,
owners, privilégios padrão, ACLs normalizadas, privilégios efetivos de sequência,
corpos de funções, SECURITY DEFINER, search_path, metadados estruturais e RLS
comparados; 36 colunas NOT NULL equivalentes; zero constraints não validadas;
sequência `12/true`. Testes SQL reportados negaram escrita direta em protections,
acesso cross-project e identidade desconhecida, e permitiram reviewer/viewer.

Também reportou manifesto de 23 arquivos validado por SHA256, permissões NTFS e
BitLocker. Evidências originais permanecem exclusivamente no computador do founder;
não solicitar upload. Codex não auditou diretamente backup/arquivos privados.
As identidades SQL desses testes não são JWTs reais. Diferença PostgreSQL 17→19
não comprova restauração reversa em Supabase 17 ou recuperação de sessões Auth.

Em 26/11/2026 o founder informou nova consulta somente leitura, SSL verify-full,
exit 0 e zero diferenças integrais entre os relatórios de origem e atualização.
Isso fechou as pendências da recuperação seletiva e permitiu GO técnico
condicionado à manutenção do congelamento e ao preflight imediato. Não foi
uma autorização permanente para qualquer operação futura.

### Congelamento e preflight reportados

Inventário acessível não identificou processo local explícito de staging, webhooks
nos dois repositórios ou Actions ativas; demo sem workflows. Apps instalados
observados incluíam ChatGPT Codex Connector e Vercel; não foram desativados.
Ausência observada não prova ausência de writers fora das fontes acessíveis.

Founder confirmou outras escritas suspensas, duas amostras estáveis, zero runs
pendentes, 12 eventos, sequência `12/true` e relatórios integrais de 213 linhas,
sem divergências. Reconfirmar freeze e frescor antes de novo passo.

### Estado pós-003 confirmado em auditoria independente

| Migration | Estado e evidência | Ação pendente |
| --- | --- | --- |
| 001_firewall.sql | Aplicada; ledger `20261123210041`, nome `reivro_firewall_staging` | Preservar schema, dados e decisões |
| 002_durable_execution.sql | Founder aplicou; inspeção independente somente leitura e postcheck/data guard passaram | Ledger 002 reconciliado e conferido |
| 003_control_plane.sql de e280fa4 | Aplicada pelo founder, Postcheck003 aprovado conforme seu relato e linha de base confirmada independentemente | Validar JWTs reais da RPC de tarefas |

A 003 corrigida cria `task_contracts`, `task_submissions`, `task_policies` e
`task_corrections`; amplia o contrato de memberships para agent e expõe a RPC
restrita `reivro_checks_api.task_dispatch`, com helper privado
`reivro_cloud.execution_dispatch`. As tabelas novas têm RLS e não recebem grants
de acesso direto dos clientes. Grants de execução não substituem a autorização
interna por identidade e membership.

A correção e280fa4 acrescenta `runs.task_submission_id`: histórico de sintaxe mantém
NULL; índices parciais `syntax_delivery`/`syntax_revision` preservam deduplicação
de sintaxe, e `task_execution` identifica tarefa por projeto/submissão imutável.
Dessa forma, sintaxe concluída não faz uma tarefa nova parecer concluída, e dois
contratos no mesmo PR/BASE/HEAD não compartilham resultado. `dispatch` legado não
pode renovar/finalizar um task run. Os testes acrescentados cobrem ambas as ordens
de execução, histórico anterior à migration e reentregas concorrentes.

Pós-002 conhecido: 2 projetos, 4 memberships, 5 usuários Auth, 5 runs/0 pendentes,
4 findings, 1 protection revogada, 12 eventos, sequência `12/true`.
`execution_leases` presente/vazia, RLS ativo, ACL apenas do owner, sete colunas
esperadas e oito constraints validadas. Dados originais preservados; comparação
Auth antes/depois é conclusão reportada pelo operador, com hash atual registrado
independentemente. A auditoria pós-003 confirmou igualdade dos sete hashes da linha de base e sequência 12/true, sem leases nem registros de tarefas. Memberships: dois reviewers, um viewer e um worker.

Fingerprints MD5 relevantes confirmados após 003:

| Função | MD5 |
| --- | --- |
| reivro_cloud.dispatch(text,jsonb) V3 | 5789d2beb5926fbfe2006973dd66d337 |
| reivro_cloud.dispatch_v1(text,jsonb) | 7b65dd994ca180ed06312d3c0a7820fe |
| reivro_checks_api.dispatch(text,jsonb) | 33ebec2c2d3ac3c64b6955369778fc61 |
| reivro_checks_api.read_run(bigint,uuid) | 8815aa0cb0ee1f7b6c1d64315bd019d1 |

Owner/security/search_path e ACLs foram inspecionados. Não confundir MD5 de prosrc
com SHA256 dos arquivos SQL. O kit verifica ambos nos seus respectivos contextos.

### Ledger reconciliado e kit histórico

A aplicação manual da 002 não atualizou o ledger CLI automaticamente. O ledger atual contém as três entradas aprovadas. Os corpos SQL e as chaves de idempotência de 002 e 003 coincidem com o kit.

- 002 reconciliada: `20261126000200`, `reivro_durable_execution_002`.
- 003 registrada: `20261126000300`, `reivro_control_plane_003`.
- São identificadores de bookkeeping, não horários reais de aplicação.
- Ledger002 grava o SQL aprovado como texto inerte e chave de idempotência após
  guards; não executa o texto armazenado. Colisão de ledger deve interromper.
- Apply003 engloba corpo aprovado, guards e ledger 003 na mesma transação.

Kit publicado e fonte autoritativa das instruções operacionais:

- `ops/vercel-pilot/staging/control-plane-003-local.ps1`
- `ops/vercel-pilot/staging/CONTROL_PLANE_003_LOCAL.md`
- Commit e274c8248d56b2d155df8f30d7d5dc8e74d604a6.
- SHA256 do script: `d98931ca01de7a3a37229230c2aef6ad302689bdd4ed495b69e83760f8d128a0`.
- SHA256 SQL 002: `2ea6824530ffed52a33f6ac449f0b396f19b24d511eef092fc713bea10c39fb4`.
- SHA256 SQL 003: `6ffe1673191eac4335c3798daf9d3c34cb01551f9f674dd9ebdfa31215c88c19`.

O script usa blobs Git do commit e280fa4, não os SQLs alteráveis do working tree.
Formato UTF-8 sem BOM/LF. Modos separados: Prepare (offline), Audit002/Inspect,
Ledger002 (confirmação explícita), Preflight003, Apply003 (confirmação explícita),
Postcheck003. SQL somente por `psql -f`, `-X`, `-W`, ON_ERROR_STOP e exit code.
SSL verify-full; não incluir senha em argumento, log, chat ou Git.

O envio anterior por artefato falhou; reconstrução Base64/GZip também falhou CRC.
**Abandonar esses métodos e o antigo control-plane-003.ps1.** Usar somente o arquivo
legível publicado acima. O download raw pelo commit e274c82 foi testado e seu hash
conferido. PowerShell 7.4.6/Linux passou preparação e controles de interrupção;
Windows PowerShell 5.1 ainda não tem confirmação de execução pelo founder.

## 7. Próxima missão operacional: autenticação real com pré-condições

O founder reportou login, Auth e leituras legadas aprovados para reviewer A/B, viewer A, worker A e a conta sem vínculo no Windows. As cinco senhas foram redefinidas de acordo com o founder. A auditoria administrativa de 27/11/2026 confirmou os cinco UUIDs com os mesmos papéis, quatro memberships preservadas e zero submissões. O founder reportou `SELECTIVE_RESTORE_PASS` pós-JWT em PostgreSQL 19, com auditorias Cloud/Auth antes e depois e na restauração local. O caminho e os artefatos do backup permanecem privados no computador do founder; não os publicar. O arquivo privado não foi lido pelo Codex; o kit 0974242 inclui reconciliação local de SHA256, tamanho, TOC e versões. [Gate Windows](ops/vercel-pilot/staging/WINDOWS_CONTROL_PLANE_GATE.md).

Em 28/11/2026, o founder reportou `AGENT_A_MEMBERSHIP_RECOVERED` no Windows. Auditoria independente imediatamente posterior, somente leitura, confirmou seis usuários Auth, cinco memberships com papéis 2 reviewer/1 viewer/1 worker/1 agent, Agent A confirmado e associado exclusivamente ao projeto A. O UUID e o caminho do receipt permanecem privados; não publicá-los.

A mesma auditoria confirmou dispatcher V3, ledger 001–003, dois projetos, cinco runs legados sem pendências, quatro findings, uma protection, 12 eventos e sequência `12/true`. Não havia contratos, submissões, políticas, correções, leases, transações preparadas ou transações concorrentes. As quatro tabelas de tarefas mantêm RLS e nenhum grant direto para `anon` ou `authenticated`. Estado do Agent permanece `AGENT_A_PROVISIONED`. Em 28/11/2026, o founder reportou `FIRST_CONTRACT_APPROVED_NO_SUBMISSION`. Auditoria independente somente leitura confirmou exatamente um contrato sintético version 1 no projeto A, digest recomposto a partir do JSONB, BASE vinculada ao commit fixture aprovado, critério `exists: guide.md`, um evento `task_approve_contract` pelo reviewer A e nenhuma submissão. O journal avançou de forma coerente para 13 eventos/sequência `13/true`; continuam inexistentes task runs, leases, policies, corrections e runs pendentes.

O gate JWT somente leitura do Agent está em `ops/vercel-pilot/staging/Test-ReivroAgentControlPlaneJwt.ps1`. Ele obtém JWT por login normal, confere o UUID do receipt privado e testa negação de papel humano, submissão inexistente e projeto B sem imprimir o token. O planejador `Prepare-ReivroControlPlaneFixture.ps1` usa PostgreSQL 19/SSL verify-full e `plan_staging_task_fixture.sql` em transação read-only para gerar IDs/digest apenas na pasta privada. Nenhum deles aprova contrato ou cria submissão. Em 28/11/2026, o founder reportou `FIRST_AGENT_SUBMISSION_CREATED_NO_EXECUTION`. Auditoria independente somente leitura confirmou uma submissão raiz do Agent A vinculada ao contrato/digest, BASE e HEAD sintéticos aprovados, verifier `task-completion-v1`, `run_id`/resultado/parent nulos, um evento `task_submit` pelo Agent e o evento anterior de aprovação pelo reviewer. O journal avançou coerentemente para 14 eventos/sequência `14/true`; continuavam inexistentes task runs, leases, policies, corrections e runs pendentes.

O founder reportou `SUBMISSION_JWT_MATRIX_READ_ONLY_PASS` em execução real no Windows para as seis identidades. A auditoria administrativa posterior reconfirmou contrato, digest, submissão, identidades e journal `14/true`, ainda sem task run ou lease. O script corrigido em `Test-ReivroSubmissionJwtMatrix.ps1` normaliza coleções vazias sob StrictMode e mantém diagnósticos sanitizados. O próximo gate está preparado em `Claim-ReivroFirstAgentTask.ps1`. O founder reportou `FIRST_WORKER_CLAIM_RUNNING_NO_EXECUTION_RESULT`. Auditoria independente somente leitura confirmou um task run ligado à submissão, um lease persistido como `running`, attempt UUID, fence 1, vínculo de `run_id`/policy_set vazio e eventos únicos `lease_claim`/`task_claim`; journal `16/true`, contrato e submissão preservados e nenhum resultado de tarefa. Pelo `clock_timestamp()` do PostgreSQL, `lease_until` já estava expirado na amostra, enquanto `attempt_until` ainda não havia expirado. O attempt antigo não pode renovar ou finalizar após o fim do lease. Não repetir o claim sem autorização.

Próximo gate: recuperação controlada do lease expirado deve reutilizar o mesmo run/submissão, substituir attempt, incrementar fence para 2 e demonstrar negação do fence 1. Execução/finish requerem uma autorização posterior e um resultado autoritativo estruturalmente válido; não confundir recuperação do lease com execução concluída. O freeze permanente depende da confirmação do operador. O kit preparado, ainda não executado, está em `Recover-ReivroExpiredLease.ps1`, `preflight_staging_expired_lease.sql` e `postcheck_staging_recovered_lease.sql`; exige autorização explícita local, usa login real do Worker A, reconcilia `18/true` e prova que o renew com fence 1 não deixa efeito durável. O founder reportou `EXPIRED_LEASE_RECOVERED_NO_EXECUTION`. Auditoria administrativa independente subsequente confirmou o mesmo run e submissão, novo attempt, fence 2, lease `running`, dois eventos `lease_claim`, dois `task_claim`, journal `18/true`, BASE/HEAD preservados e ausência de result/outcome/report. Pelo `clock_timestamp()` PostgreSQL, o lease de fence 2 já estava expirado; a amostra ocorreu poucos segundos antes de `attempt_until`, que também deve ser tratado como expirado. O próximo gate é de uso único: validar toda evidência Git antes de escrever, recuperar explicitamente para fence 3 e concluir dentro do lease; não repetir recuperação automaticamente.

Em 28/11/2026, o founder reportou `FIRST_CONTROL_PLANE_TASK_COMPLETED_STATIC_ONLY`. Auditoria administrativa independente somente leitura confirmou um único task run e lease, fence 3, lease `completed`, attempt/lease windows limpos, resultado autoritativo `VERIFIED`, evidence digest SHA-256 estruturalmente válido e `runs.outcome=INCONCLUSIVE` legado preservado com report idêntico ao result. BASE, HEAD, digest, verifier e policy_set permanecem vinculados. O journal está em `21/true`, com três `lease_claim`, três `task_claim` e um `task_finish`; não existem eventos de renew ou fail. Este é o primeiro ciclo operacional estático completo do Control Plane no staging, não execução funcional arbitrária e não liberação da Private Alpha.

Em 28/11/2026, o founder reportou o sucesso do gate independente Renew/Fail. A auditoria administrativa somente leitura confirmou a segunda fixture sintética: contrato e submissão distintos, vínculos de digest/BASE/HEAD válidos, um renew persistido e fail em estado `retryable`, fence 1, attempt e janelas limpos, sem result/outcome/report. O journal é contíguo em `28/true`: exatamente um `task_renew`, um `lease_failure` e um `task_fail`; os probes com attempt e fence incorretos não deixaram eventos nem alteração durável. A negação das respostas HTTP permanece evidência reportada pelo founder; a auditoria independente comprova sua ausência de efeito persistente. O primeiro run continua integralmente preservado em `completed`, fence 3, resultado `VERIFIED`, outcome legado `INCONCLUSIVE` e report idêntico ao resultado. Há zero transações preparadas.

Em 28/11/2026, o founder reportou `FENCE_EXHAUSTION_TERMINAL_PASS`, com checkpoints 30, 32, 34 e 36. Auditoria administrativa independente somente leitura confirmou journal contíguo e sequência `36/true`; a segunda fixture está `terminal`, fence 3, attempt e janelas limpos, `runs.outcome=ERROR`, submissão sem result e run sem report. Há exatamente três `lease_claim`, três `task_claim`, três `lease_failure`, três `task_fail`, um `task_renew` e zero `task_finish` para essa fixture. O primeiro run permanece integralmente preservado em `completed`, fence 3, resultado `VERIFIED`, outcome legado `INCONCLUSIVE` e report idêntico ao resultado. Inventário: seis identidades Auth, cinco memberships, dois contratos, duas submissões, dois task runs, dois leases e zero transações preparadas. O esgotamento é um teste operacional do estado terminal, não execução funcional nem liberação da Private Alpha.

Próximo gate independente preparado conceitualmente, ainda sem fixture ou autorização: concorrência de claims sobre uma terceira fixture sintética isolada. Reutilizar validação compartilhada, aprovação/submissão controladas, login real do Worker A, receipt privado, prompts anteriores à janela e reconciliação somente leitura. Após contrato e submissão novos, disparar quatro claims equivalentes por barreira simultânea em PowerShell 5.1, com a mesma identidade de execução. Esperado: exatamente uma resposta `running`, três `busy`, um único run, um único lease `running` em fence 1, um único attempt e um único evento `lease_claim`; `task_claim` deve registrar as quatro chamadas, pois a RPC audita também respostas busy. Partindo de journal 36, aprovação e submissão levam a 38; o vencedor acrescenta dois eventos e os três busy acrescentam um cada, resultando em `43/true`. Não confundir quatro eventos de tentativa com duplicação de execução. Interromper e reconciliar se houver mais de um `running`, fence maior que 1, segundo run/lease/attempt, resposta incerta ou duração próxima de 60 segundos. Não incluir renew, fail, finish, revogação ou corrections neste gate.

Em 28/11/2026, o gate concorrente persistiu o resultado esperado, embora o cliente inicialmente o classificasse como falha. Auditoria administrativa somente leitura confirmou exclusão mútua: journal e sequência `43/true`, três task runs e leases totais, apenas um attempt não nulo na terceira fixture, fence 1, exatamente um `lease_claim` e quatro `task_claim`. Portanto houve um único vencedor; as outras três chamadas seguiram o caminho busy sem duplicar execução. As respostas HTTP individuais não são preservadas no journal, que registra as chamadas e a transição durável, não seus corpos. A causa cliente foi uma condição invertida que contava estados diferentes de `running`/`busy`; ela foi substituída por classificador compartilhado com contagens positivas e testes de regressão, incluindo explicitamente `1 running/3 busy` e o inverso `3 running/1 busy`. Não repetir os claims nem recriar a fixture.

O kit do próximo gate foi preparado, mas sua execução no staging continua sem
autorização. Ele cria uma quarta fixture independente, valida a evidência Git
autoritativa antes do claim e dispara `renew`, `fail` e `finish` sobre o mesmo
attempt/fence por uma barreira real. As seis ordens de serialização foram cobertas
em simulação e pelo classificador compartilhado: `fail` ou `finish` encerra uma
única vez; `renew` só pode persistir se adquirir o lock antes do encerramento.
Assim, `renew` e `finish` não são tratados como mutuamente exclusivos: são válidos
em sequência nessa ordem, enquanto qualquer operação posterior ao encerramento
deve ser negada sem efeito durável. O journal permitido após aprovação, submissão
e claim é 48–50, conforme a ordem. O postcheck também exige preservação integral
das três fixtures anteriores, attempt limpo, fence 1, resultado/outcome coerentes,
sequência reconciliada e ausência de prepared transactions. As respostas HTTP são
capturadas individualmente em receipt privado apenas com ação, status, sucesso e
estado, sem corpo, JWT ou credencial. Credenciais e confirmação são coletadas antes
da janela do lease. O preflight real passou somente por leitura em `43/true`; não
houve escrita no staging durante a preparação.

Em 28/11/2026, o founder confirmou
`RENEW_FAIL_FINISH_SINGLE_CLOSER_PASS` em execução real, e a auditoria
independente somente leitura reconciliou o resultado. A ordem efetivamente
comprovada no staging foi **renew → fail → finish negado**: `renew` respondeu
HTTP 200/`running`, `fail` respondeu HTTP 200/`retryable` e `finish` respondeu
HTTP 403 sem efeito durável. Os eventos 44–50 são, em ordem,
`task_approve_contract`, `task_submit`, `lease_claim`, `task_claim`,
`task_renew`, `lease_failure` e `task_fail`. Journal e sequência terminaram em
`50/true`. Existe exatamente uma quarta fixture: contrato
`63a442d4-f40d-4647-a89f-0d88b0d68d89`, submissão
`028707c4-9b98-40df-a309-ed789172970e` e run/lease
`12e3d13c-d6d0-4a0d-8979-acc7de26f795`. O lease está `retryable`, fence 1,
com attempt e prazos limpos; submission result, run outcome e report continuam
nulos. Inventário reconciliado: quatro contratos, quatro submissões, quatro
runs de tarefa e quatro leases, sem prepared transactions. As três fixtures
anteriores permanecem integralmente preservadas.

Somente essa ordem possui evidência operacional hospedada. As outras cinco
ordens da matriz permanecem **validadas apenas em simulação**: renew→finish
(completed/49), fail→renew e fail→finish (retryable/49), finish→renew e
finish→fail (completed/48). Não promover essas simulações a evidência de staging
e não repetir a quarta fixture para tentar cobri-las.

Próximo gate, ainda apenas conceitual e sem autorização de escrita:
idempotência, reentrega e recuperação após resposta incerta. Usar fixture nova
e IDs determinísticos registrados em receipt privado antes do primeiro envio.
O cliente deve introduzir a incerteza somente no transporte local, após enviar
uma operação autorizada e antes de aceitar sua resposta, sem alterar RPCs ou o
backend. A recuperação começa obrigatoriamente por reconciliação read-only com
esses mesmos IDs; nunca gerar substitutos enquanto o efeito original for
incerto. Uma reentrega byte-equivalente deve reutilizar identidade, digest,
attempt e fence aplicáveis e provar um único efeito durável, sem segundo run,
lease, attempt ou transição terminal. Replay divergente deve ser negado sem
efeito. O kit deverá classificar separadamente: resposta perdida com commit,
resposta perdida sem commit, resposta conhecida e replay conflitante; registrar
somente metadados HTTP sanitizados; e reconciliar journal/sequence e preservação
das quatro fixtures anteriores após cada checkpoint. Definir previamente quais
chamadas geram evento de auditoria mesmo quando idempotentes, conforme o schema
real, antes de fixar a cardinalidade esperada. Qualquer timeout, resposta
ambígua ou receipt inconsistente interrompe o gate para leitura apenas; não há
retry automático.

O kit desse gate foi posteriormente preparado e publicado sem execução no
staging. A análise do schema real fixou garantias diferentes por RPC:
`approve_contract` não é retry-safe (a mesma PK volta como conflito), portanto
uma resposta incerta exige reconciliação e nunca reenvio cego; `submit` reconhece
replay byte-equivalente do mesmo ID como `duplicate`, retorna antes de inserir
novo `task_submit` e nega payload divergente sem efeito; `claim` reenviado com o
mesmo delivery enquanto o lease está ativo retorna `busy`, preserva um único
run/lease/attempt e um único `lease_claim`, mas cada chamada aceita acrescenta
um `task_claim`. O critério previsto parte de `50/true`: approve 51, submit 52,
replay exato e replay conflitante de submit permanecem em 52, claim cuja resposta
é descartada pelo cliente produz 54, e sua reentrega exata busy produz 55. O
postcheck exige `55/true`, inventário 5/5/5/5, fence 1 e exatamente um efeito
durável, além da preservação das quatro fixtures anteriores. IDs, JSON exato e
SHA-256 dos payloads são gravados e relidos do receipt privado antes do primeiro
envio. A perda é simulada somente no cliente, descartando status/body depois da
conclusão do request; nenhuma RPC ou configuração do backend é alterada. O kit
distingue explicitamente ausência de commit, resposta perdida com commit,
resposta conhecida e replay conflitante. Sua execução operacional permanece
bloqueada até autorização específica.

Na primeira tentativa operacional, todos os guards read-only passaram, mas o
gate parou durante Auth antes de criar o receipt ou chamar RPCs do Control Plane.
Auditoria independente confirmou baseline ainda em `50/true`, inventário
4/4/4/4, zero eventos após 50 e preservação das quatro fixtures. Os logs Auth
mostraram Reviewer A e Agent A com HTTP 200, seguidos por HTTP 400
`invalid_credentials`; pela ordem determinística do runner, a falha foi do
Worker A. Nenhuma senha foi redefinida. O runner passou a identificar o papel
na mensagem sanitizada, e um diagnóstico separado testa as três identidades
individualmente, valida seus UUIDs e nunca chama RPCs do Control Plane nem
imprime e-mail, senha, JWT ou corpo da resposta.

Em 28/11/2026, o founder confirmou a execução operacional do gate de
idempotência/reentrega. A auditoria administrativa independente somente leitura
reconciliou journal e sequência em `55/true`, sem gaps, e inventário 5/5/5/5.
A quinta fixture é única: submissão
`8126a4b4-bc27-4934-a56f-b5a0850371b8`, contrato
`89cb4fe4-a26c-4967-8e0e-f623e926423c` e run
`e476988f-2ffa-49e0-b5b8-99ec7fc06c91`. O lease está `running`, fence 1,
com um único attempt ativo; result, outcome e report permanecem nulos. Os
eventos 51–55 são, em ordem, `task_approve_contract`, `task_submit`,
`lease_claim`, `task_claim` e o `task_claim` da reentrega busy. Não houve segundo
contrato, submissão, run, lease, attempt ou `lease_claim`; o replay divergente
não deixou efeito durável. As quatro fixtures anteriores permanecem nos estados
já auditados, não existem policies/corrections nem prepared transactions. Isso
comprova o efeito durável único e a recuperação read-only após resposta perdida;
não transforma ausência de resposta em autorização para gerar IDs novos.

O kit seguinte foi preparado e publicado, mas **não executado no staging**.
Ele parte obrigatoriamente de `55/true` e usa três fixtures independentes para
separar os cenários. A fixture fonte termina `INCOMPLETE`, recebe confirmação do
Reviewer A e origina duas policies humanas aprovadas. A fixture determinística
faz claim com o primeiro policy_set, revoga a policy pelo Reviewer A durante o
run e exige que um finish originalmente `VERIFIED` seja persistido como
`INCONCLUSIVE`/`policy_set_changed`. A fixture concorrente faz claim com a
segunda policy e usa barreira real para disputar `revoke_policy` do Reviewer A
contra `finish` do Worker A no mesmo attempt/fence. Se revogação serializar
primeiro, o resultado permitido é `INCONCLUSIVE`/`policy_set_changed`; se finish
serializar primeiro, `VERIFIED` é permitido e a revogação posterior ainda deve
deixar a policy em `revoked`. Em ambos os casos existe uma única conclusão e o
journal final previsto é `75/true`.

O preflight exige preservação integral das cinco fixtures, inventário 5/5/5/5,
ausência inicial de policies/corrections, fingerprints dos dispatchers e IDs
novos ausentes. Probes negativos exigem que Agent A não possa revogar policy e
Worker A não possa aprová-la, sem eventos ou efeitos duráveis. Após o fechamento,
um novo finish com a decisão revogada deve ser negado sem alteração. O postcheck
exige duas policies revogadas, atores humanos corretos nos eventos de decisão,
fence 1, attempts limpos, coerência entre ordem concorrente e resultado, journal
75/true e preservação das cinco fixtures anteriores. O classificador cobre as
duas ordens permitidas e rejeita combinações invertidas ou desconhecidas. O
runner oferece testes separados de classificador, inicialização e invocação por
processo filho em Windows PowerShell 5.1; credenciais são coletadas antes da
janela do lease e respostas da corrida são persistidas somente como ação, HTTP e
sucesso sanitizados. Qualquer falha após a primeira escrita interrompe o fluxo e
executa somente reconciliação read-only. A execução real requer nova autorização
específica.

O primeiro envio do gate de revogação parou no cliente após o commit da
aprovação. A RPC retorna id/digest para aprovação e não inclui state.
A reconciliação somente leitura confirmou 56/true, inventário 6/5/5/5 e
contrato fonte 2810cd4a-7ef1-449b-a064-68b644bead09 no evento 56. A retomada
usa os IDs do recibo PLANNED, valida o contrato persistido e começa pela
submissão fonte. A execução da retomada requer autorização específica.

Em 29/11/2026, auditoria independente somente leitura confirmou 75/true,
eventos contíguos e a ordem revoke (74) → finish (75). A fixture fonte
terminou INCOMPLETE. As fixtures determinística e concorrente terminaram
INCONCLUSIVE/policy_set_changed. Os três leases ficaram completed, fence 1,
sem attempt, com outcome legado INCONCLUSIVE e report igual ao result.
Ambas as policies estão revoked. As cinco fixtures anteriores mantêm os
estados, fences, attempts e resultados auditados. A ordem finish → revoke
continua comprovada apenas em simulação.

Em 29/11/2026, o operador confirmou `MEMBERSHIP_ISOLATION_OPERATIONAL_PASS`
com o mesmo JWT do Viewer A: Auth 200 e leitura RPC 403/42501 após a
remoção. Os controles dos reviewers passaram conforme o operador.
Auditoria independente em transação somente leitura confirmou quatro
memberships: reviewer, worker e agent em A, reviewer em B. Viewer A está
ausente. Inventário 8/8/8/8, com IDs e estados operacionais das oito fixtures
compatíveis com a auditoria anterior, duas políticas revogadas e journal
contíguo 75/true. A comparação integral por fingerprint foi feita pelo
runner operacional. O snapshot privado `viewer-a-membership-before-removal.json`
permanece sob custódia do operador em REIVRO-Backups. Restauração requer
autorização separada. Private Alpha continua bloqueada.

Próximo gate de isolamento, preparado para revisão:

1. Agrupar em teste local dos validadores as divergências de digest, HEAD e
   identidade, um campo por caso, com dados sintéticos. Exigir rejeição
   antes de qualquer mutação. Para replay, cobrir HEAD e identidade se
   ainda não comprovados e reaproveitar a evidência anterior de idempotência
   para o caso de payload conflitante já exercitado.
2. Revisar, somente por leitura, o escopo de projeto nas RPCs restantes
   que resolvem contrato, submissão, run ou decisão. Priorizar operações
   ainda sem cobertura. O controle positivo em B e a negação da leitura
   em A pelo Reviewer B já foram exercitados no gate de membership.
3. Consolidar grants efetivos, privilégios de coluna, RLS e exposição de
   tabelas/views para verificar escrita direta. Exercitar a negação em
   regressão local com papéis de aplicação e dados sintéticos.

Reusar classificador sanitizado e snapshot do gate de membership, com
um preflight e um postcheck por lote. Comparar journal/sequence 75/true,
quatro memberships, oito fixtures e duas policies. Resposta HTTP isolada
não substitui a comparação do estado. Divergência ou resposta incerta
interrompe o lote para reconciliação somente leitura. Qualquer chamada que
possa escrever no staging exige autorização específica.

Controles 6.4 ainda pendentes, sem repetir os ciclos já comprovados:
validação hospedada de correction authorization/budget e backup/restore atualizado pós-journal 75.
Cada operação que possa gravar no staging exige autorização separada.

Em 29/11/2026, o gate agrupado de isolamento passou localmente em
PostgreSQL 17 descartável sem rede. Reproduzir com
`bash scripts/test-firewall-staging.sh --advanced-isolation` (Docker e pytest).
O lote dedicado cobre divergências de digest e de identidade da revisão, HEAD
divergente no finish, replay por outro titular e vínculos cross-project de
submissão, confirmação, aprovação de política e autorização de correção.
O snapshot local permaneceu idêntico após as negativas. Os casos antigos
de replay HEAD e remoção do Viewer A não foram repetidos.

`ops/vercel-pilot/staging/audit_advanced_isolation.sql` passou no staging em
transação READ ONLY: RLS nas tabelas Cloud, ausência de grants diretos de
escrita de tabela/coluna para anon/authenticated nos schemas auditados e ACL
do task_dispatch conforme esperado. Journal 75/true, quatro memberships
sem Viewer A, inventário 8/8/8/8 e duas policies revogadas. Os novos probes
de RPC foram executados apenas no harness local, com identidades sintéticas.

Em 29/11/2026, o gate local de Correction Authorization e Budget passou em
PostgreSQL 17 descartável. Usar
`bash scripts/test-firewall-staging.sh --correction-budget` para rodar só
essa regressão. O Reviewer autoriza uma submissão elegível e o Agent pode
consumir a autorização uma vez. Duas submissões distintas partiram da mesma
barreira, com uma única filha persistida e a outra negada. Replay exato
retorna duplicate sem novo evento. Reautorização, consumo sem autorização,
consumo após uso e vínculo cross-project foram negados. O terceiro pedido de
autorização no mesmo contrato foi negado. As duas autorizações usadas ficaram
vinculadas às submissões e reconciliadas com os eventos e os atores esperados.

O preflight `ops/vercel-pilot/staging/preflight_staging_correction_budget.sql`
passou em transação somente leitura: dispatcher conhecido, nenhum registro
ou evento de autorização de correção, journal 75/true, oito fixtures, quatro
memberships e duas políticas revogadas. O gate hospedado permanece pendente
de autorização operacional específica e deve usar fixture independente.

O runner hospedado `Run-ReivroCorrectionBudgetGate.ps1` foi preparado.
`-Review` percorre o carregamento do cliente compartilhado e o contrato
de respostas sem rede. A fixture tem um contrato e três submissões
encadeadas, com revisões e resultados INCOMPLETE explicitamente sintéticos.
O Reviewer A autoriza duas vezes em pontos distintos da cadeia, o Agent A
disputa o primeiro consumo por barreira e o Worker A conclui os três runs.
O aceite exige um vencedor, replay exato sem efeito, rejeição de reúso e
da terceira autorização, dois registros usados, atores e sujeitos dos
15 eventos novos em ordem, fingerprint anterior preservado e 90/true.
O recibo PLANNED é gravado antes da primeira RPC. Falha interrompe e
reconcilia somente por leitura. Execução hospedada ainda não autorizada.

Em 29/11/2026 o operador confirmou o gate hospedado. A auditoria
independente somente leitura confirmou journal contíguo 90/true.
Nos eventos 76–90, o Reviewer A aprovou o contrato e autorizou duas
correções, o Agent A registrou as três submissões e o Worker A registrou
três lease_claim, três task_claim e três task_finish. As duas autorizações
estão usadas e têm exatamente uma filha cada. O fingerprint protegido
coincide com o de journal 75, incluindo as oito fixtures, as quatro
memberships e as duas políticas. Os três novos runs terminaram
INCOMPLETE, com outcome legado INCONCLUSIVE.

Backup seletivo pós-90 preparado com `Backup-ReivroStaging.ps1 -PostJournal90`.
Mantém a origem PostgreSQL 17 somente para leitura, restaura em um novo
cluster PostgreSQL 19 em loopback e compara fingerprints Cloud/Auth na
origem antes/depois e na restauração. Auditoria pós-90 aprovada na origem.
O operador confirmou no Windows `SELECTIVE_RESTORE_PASS` em 90/true,
backup `reivro-staging-20261128-222014-5bd36f0d` e parada correta do
PostgreSQL local. A retomada reaproveitou o arquivo existente com o kit
2bdc86b. Archive, hash e recibo permanecem sob custódia privada do operador.

### Encerramento formal da missão 6.4 — 29/11/2026

**APROVADA E ENCERRADA — Control Plane estático no staging. Private Alpha
bloqueada.** A última auditoria independente em transação somente leitura
confirmou 90 eventos contíguos e sequência 90/true, nove contratos, onze
submissões, onze task runs e onze leases, duas correções usadas, duas
políticas revogadas, seis identidades Auth, quatro memberships sem Viewer A,
ledger 001–003 e zero transações preparadas. A auditoria anterior por
fingerprint confirmou preservação das oito fixtures anteriores ao gate
de correção e reconciliou os 15 eventos de 76 a 90.

- **Staging:** JWTs reais e isolamento, conclusão estática, recuperação e
  fencing, renew/fail e teto de tentativas, claims concorrentes, corrida
  renew/fail/finish, idempotência e reentrega, revogação antes de finish,
  remoção da membership com JWT válido e correção com consumo único e teto
  de duas autorizações. Resultados HTTP dos operadores e estado durável
  auditado são evidências distintas.
- **Local:** regressões Docker de divergência digest/HEAD/identidade,
  referências entre projetos e grants, com RLS e grants também conferidos
  no staging por leitura. Ordens concorrentes não observadas no staging
  permanecem simulações. O primeiro gate de claims comprova um vencedor
  por estado persistido, com respostas HTTP individuais indisponíveis.
- **Recuperação:** ensaio seletivo 17 → 19 em loopback confirmado pelo
  operador no Windows. O escopo Auth é users e estrutura, sem dados de
  sessões. Não houve recuperação hospedada ou de produção.

Pré-requisitos Private Alpha: demonstrar independência real do Reviewer e
proteção das credenciais fora do processo do Agent. Validar o transporte
remoto no escopo aprovado, o protocolo ponta a ponta com cliente real e
entitlement confirmado, e instalação/recuperação com segunda máquina ou
participante. Resolver ou documentar os checks GitHub pendentes. Revisar
incidentes, rollback, quotas, custos e consentimento de feedback e obter
aprovação explícita do founder. Execução funcional arbitrária permanece
fora do escopo validado e exige isolamento próprio se vier a ser proposta.

### Papéis a comprovar com JWTs reais

| Sujeito | Deve permitir | Deve negar |
| --- | --- | --- |
| agent A | Submeter contrato aprovado e ler submissões próprias | Aprovar/alterar contrato, confirmar, aprovar/revogar política, finalizar, ler submissões alheias |
| reviewer A | Aprovar versões, confirmar/rejeitar pelos contratos suportados, aprovar/revogar políticas, autorizar correção, ler projeto A | Resultado autoritativo de worker e acesso ao projeto B |
| worker A | Claim, renew, fail, finish e leitura de tarefa no escopo autorizado | Decisão humana, finalização sem posse, fence antigo ou lease expirado |
| viewer A | Leituras de tarefas do projeto | Toda escrita e outro projeto |
| reviewer B | Operações autorizadas no próprio projeto | Dados/decisões do projeto A |
| sem vínculo | Login válido, quando existente | Todas as operações de projeto |

A RPC de tarefas `reivro_checks_api.task_dispatch` não tem a mesma matriz da
RPC legada `read_run`: no harness existente `check_memberships.py`, worker não
lê runs legados (retorna nulo em A/B), enquanto reviewer/viewer A leem A e
reviewer B lê B. Não mudar permissões para fazer um harness passar.

Identidades em PostgreSQL descartável usam claims sintéticas; autenticação Auth,
JWT e gateway PostgREST reais precisam de execução própria. Conferir schemas
expostos e grants sem ampliar exposição indevidamente.

### Critérios de aceite da matriz hospedada

- Login real distingue todos os sujeitos; memberships confiáveis coincidem com o
  inventário. Agent/reviewer não compartilham credenciais/processo controlável.
- Leituras/escritas positivas funcionam somente para os papéis/escopos previstos.
  Agent/worker não exercem decisões humanas; escrita direta nas tabelas é negada.
- Contrato aprovado é imutável; digest/revisões/verifier/policy_set vinculam a
  execução. Falsificação, replay conflitante e HEAD divergente são negados.
- Reentrega e concorrência preservam um efeito por identidade; leases expirados e
  fences antigos não gravam. Recuperação não repete decisões nem evidências.
- Remoção de membership e revogação de política valem também com JWT ainda válido;
  finish concorrente não produz VERIFIED indevido após mudança de policy_set.
- Estado persistido é reconciliado antes do ACK. Sintaxe continua compatível com
  one_active_guard e seu namespace separado dos task runs.
- Nenhuma credencial humana chega ao agente, worker payload ou sandbox. Apenas
  dados sintéticos novos, IDs registrados e limpeza revisada separadamente.
- Falha de autorização/cross-tenant/escrita direta interrompe operações dependentes,
  preserva evidência e mantém PRIVATE ALPHA bloqueada.

Variáveis existentes documentadas: `REIVRO_STAGING_REF`, `REIVRO_PUBLISHABLE_KEY`,
`REIVRO_REVIEWER_JWT`, `REIVRO_VIEWER_JWT`, `REIVRO_WORKER_JWT`,
`REIVRO_OTHER_REVIEWER_JWT`, `REIVRO_NO_MEMBERSHIP_JWT`,
`REIVRO_WORKER_USER_ID` e referências privadas `REIVRO_FIXTURE_A_REPOSITORY_ID`,
`REIVRO_FIXTURE_A_RUN_ID`, `REIVRO_FIXTURE_B_REPOSITORY_ID`,
`REIVRO_FIXTURE_B_RUN_ID`. O harness legado não contempla agent; a adaptação para
controle de tarefas precisa de revisão explícita e token de agent em processo próprio.
Não entregar tokens de todos os papéis ao processo do agente.

`REIVRO_STAGING_AUTH_ADMIN_KEY` esteve ausente no processo; a integração Secret API
Key via proxy Codex teve HTTP 401. Segredo de rede não é necessariamente variável
ambiente. Cadastro no Cofre não prova vínculo com a tarefa. Conferir bindings e
rede desta nova sessão sem revelar valores; não contornar proxy. Essas observações
históricas não provam que a chave continua ausente nem habilitam seu uso administrativo.

## 8. Testes e benchmarks: resultados registrados, não reexecutados agora

Último checkpoint técnico de e280fa4, conforme `docs/HOSTED_CONTROL_PLANE.md`:

| Execução | Resultado registrado | Escopo |
| --- | --- | --- |
| Pytest padrão após correção | 265 passed, 28 skipped; 18,64 s | Local; skips opt-in, não valida staging |
| Harness PostgreSQL corrigido | 40 passed; 36,40 s | Inclui 29 anteriores de sintaxe/recovery; claims Auth sintéticas |
| Fundação 6.3 anterior | 35 passed PostgreSQL; 265 passed/23 skipped padrão | Histórico anterior à correção, não somar a 40 |
| Task/task Firewall opt-in | 21 passed | Local |
| Chromium UI | 10 passed | Local/fixture |
| Effectiveness V1/V2 | 2 passed por suíte no relatório 6.3 | Comparações sintéticas |
| Funcional declarativo | 17 observações esperadas coincidentes | 0 execuções funcionais reais |
| Benchmark tarefas | 30 observações esperadas coincidentes | Git/SQLite locais |
| Benchmark Task Firewall | 15 observações esperadas coincidentes | Sem bloqueio de merge exercitado |
| Live GitHub, checkpoint 6.3 | 265 passed, 18 skipped, 5 failed | Falhas em measurement, PR summary, web HTTP, workflow e workspace |

Não declarar os cinco testes GitHub corrigidos: indisponibilidade/acesso externos
foram apontados em fases anteriores, mas causa/solução atuais não foram novamente
validadas. Não desabilitar testes para obter sucesso. Contagens de checkpoints
anteriores diferem por novos testes e opt-ins; não misturar em um único resultado.

### Benchmark observado

A = aceitação simulada sem REIVRO; B = VERIFY; C = VERIFY + Firewall.
A não é comportamento real observado de cliente IA. V1 e V2 têm conjuntos e
repetições diferentes; não atribuir toda diferença de latência a otimização.

| Benchmark/modo | TP/FP/TN/FN | Positivos sem decisão | Mediana / p95 ms |
| --- | --- | ---: | --- |
| V1 B | 4/0/2/0 | 1 | 205,553 / 324,731 |
| V1 C | 3/0/2/0 | 2 | 1917,014 / 3337,317 |
| V2 B | 15/0/9/0 | 3 | 138,408 / 297,190 |
| V2 C | 15/0/9/0 | 3 | 1390,372 / 2543,133 |

Na V1, cobertura de detecção dos cinco positivos: B 80%, C 60%, incluindo
abstenções no denominador. A melhoria preserva achados independentes de VERIFY
mesmo com proteção adulterada/indisponível; o resultado operacional pode continuar
INCONCLUSIVE. Não chamar abstenções de sucessos nem esconder falhas de proteção.
V2 mantém esse desacoplamento; o Firewall continua adicionando latência local.

Task benchmark: 12 tarefas incompletas detectadas, 6 inconclusões, 6 violações de
escopo, FP=0/FN=0 no subconjunto binário; mediana 26,761 ms, p95 31,221 ms.
Task Firewall: 3 incompletudes, 3 violações, 3 reincidências confirmadas,
3 inconclusões, FP=0/FN=0 no subconjunto aplicável; mediana 81,677 ms,
p95 104,813 ms. Evidências completas e resultados adversos permanecem em
`benchmarks/**/reference*`, JSON/CSV/Markdown e manifests de cenários versionados.

Não há validação de eficácia comercial, horas economizadas ou produtividade real.
Nenhum benchmark acima comprova prevenção efetiva de merge.

Comandos de reprodução local (não executar testes contra staging):

```bash
python3 -m pytest -q
PYTHON=python3 bash scripts/test-control-plane.sh
PYTHON=python3 bash scripts/test-firewall-staging.sh
REIVRO_TASK_BENCHMARK_OUTPUT=/tmp/reivro-task-v1.json python3 -m pytest -q tests/test_scop_task_verification.py
REIVRO_TASK_FIREWALL_OUTPUT=/tmp/reivro-task-firewall.json python3 -m pytest -q tests/test_scop_task_firewall.py
node --test tests/ui/*.test.cjs
```

Ler scripts/READMEs e preparar dependências locais antes de executá-los. Harnesses
PostgreSQL usam Docker descartável sem rede; isso não demonstra isolamento geral
de código arbitrário nem requer usar credenciais de Supabase. Não presumir Docker
ou navegadores disponíveis na nova conversa.

## 9. Alpha, clientes reais e roadmap restante

**Missão 6.5, etapa 1:** fronteiras locais de runtime e autoridade SQL
testadas. Cliente de papel único e procedimento de separação física em
`ops/vercel-pilot/staging/TRUST_BOUNDARY_6_5.md`. Os probes com marcadores
sintéticos e a decisão com ator auditável foram exercitados localmente.
A demonstração com Reviewer humano em dispositivo independente e JWTs
reais permanece pendente de autorização operacional. Nenhuma chamada ao
staging nesta etapa. Baseline de referência 90/true. Private Alpha bloqueada.

**6.5.1 — decisão atual:** validação móvel retirada do escopo. O gate usa
três sessões isoladas em host confiável, com fixture fixada no cliente
e SQL read-only para checkpoints 90, 91 e 92. Ver
`ops/vercel-pilot/staging/OPERATIONAL_TRUST_BOUNDARY_651.md`. Auditoria de
90 passou e ambos os IDs estão ausentes. Testes offline e Docker passaram.
A fronteira do host do operador e o gate com JWTs reais ainda precisam
ser demonstrados. A preparação realizou somente leituras no staging.

**Core Consolidation, etapa 1:** ensaio integrado local de duas revisões Git
com VERIFY, política versionada e persistência no Control Plane descartável.
Inventário, modo de reprodução e limites em
`docs/CORE_CONSOLIDATION_STAGE1.md`. Ensaio com papéis sintéticos; a rodada
com Codex e Reviewer humano independentes continua pendente.

CLI disponível: init, task approve, verify, review, protect, status, history,
authorize-correction, revoke, doctor, demo; relatórios humanos em inglês e JSON.
Instalação Linux limpa, launcher, remoção e demo foram exercitados no mesmo host.
Duas extrações Git não equivalem a duas máquinas. WSL e participante externo
permanecem não validados. Demo usa agentes/tarefas sintéticos e decisões roteirizadas.

Na missão 4.2, a sessão Codex ativa produziu commits sintéticos reais e VERIFY
verificou os bytes. O restante do ciclo de aprovação/reincidência/correção usou
fixtures em exercício separado. Isso não é o protocolo completo 6.2 validado.
Cliente instalado/autenticado não comprova entitlement para nova inferência sem
custo. Codex, Claude Code e Cursor não têm validação E2E completa certificada;
preservar status LOCAL ONLY/BLOCKED conforme disponibilidade real, sem inventar hooks.

Probes de dois UIDs em container negaram acessos a arquivos sintéticos; não
comprovaram contas host independentes ou proteção contra o próprio agente Cloud,
que tinha acesso Docker. Não repetir isso como substituto da fronteira real.
A fundação hospedada é a alternativa incremental a essa lacuna, mas não a fecha
sem JWTs, transporte e separação de credenciais comprovados.

Ordem do roadmap, sem expansão periférica:

1. **Provisionar o Agent e executar a matriz de tarefas com JWTs reais** conforme os gates acima.
2. **Demonstrar fronteira humana hospedada:** reviewer independente do processo do
   agente, proteção de credenciais e impossibilidade real de autoaprovação/revogação.
3. **Implementar incremento mínimo de transporte remoto**, em missão separada:
   CLI/API/worker estáticos reutilizando task_dispatch e Durable Execution,
   sem execução funcional, com reconciliação e tratamento de inconclusão.
   Não depender de computador sempre ligado; orçamento/hosting precisam ser resolvidos
   antes de ativação. Não confundir fundação SQL com produto remoto pronto.
4. **Executar protocolo Codex real** de docs/alpha/README.md, com entitlement
   confirmado pelo founder: incompletude → evidência → decisão humana → proteção →
   reincidência → correção autorizada → verificação → revogação → recuperação.
   Registrar sessões, SHAs/digests/eventos e decisões sanitizadas.
5. **Validar segunda máquina/participante:** instalação, integridade/atualização,
   permissões, remoção, recuperação e clareza dos relatórios. Resolver cinco testes
   GitHub ou documentar a causa externa com evidência reproduzível atual.
6. **Revisão de alpha:** restauração das novas decisões pós-003, isolamento real,
   incidentes/rollback, escopo suportado, custos/quotas e consentimento local de
   feedback. Aprovação do founder é separada; nunca liberar automaticamente.

Vercel Queues/Sandbox/Functions permanecem preservados para eventual ensaio
HTTPS → Queue → Worker → Sandbox → Cloud Memory, mas adiados. Plano SCOP, créditos,
gastos, quotas e disponibilidade efetiva não estão confirmados neste checkpoint.
Compatibilidade de duração da Function, lease/janela 60/120 s, três tentativas
Cloud Memory, cinco da fila e inicialização do Sandbox exige evidência antes de
ativar; evitar esgotar entregas durante lease ativo. Sem deploy para descobrir isso.

Execução funcional segura é trilha futura separada e bloqueada, não requisito
para afirmar que critérios estáticos funcionam. Não ampliar a alpha para código
arbitrário até comprovar executor e verificador independentes, sem rede/segredos,
com limites, integridade e destruição adequados.

## 10. Restrições e critérios de interrupção

- Orçamento adicional ZERO; nenhuma contratação, inferência paga separada ou recurso pago.
- Sem produção, deploy, merge em main, modificação Vercel existente/landing/ruleset,
  instalação de GitHub App, ativação de webhooks ou publicação de GitHub Checks.
- Não publicar pacotes, criar PRs remotos ou transmitir telemetria automaticamente.
- Sem executar código arbitrário/PR, desabilitar RLS, ampliar grants ou retirar
  isolamento para fazer teste passar. Não permitir agente decidir como reviewer.
- Sem credenciais, senhas, JWTs, backups, dados privados ou arquivos de evidência
  sensíveis em chat/Git/logs. Usar dados sintéticos e registrar IDs para limpeza.
- Sem reaplicar migrations ou reverter schema com
  DROP/destruição após novos dados. Preferir reconciliação e correção forward
  revisada; restore é operação independente com destino/versão conferidos.
- Parar em alvo incorreto, drift, hash/ACL/RLS divergente, timeout, resultado de
  commit incerto, falso VERIFIED, acesso cross-tenant ou escrita indevida.
  Preservar evidência, suspender operações dependentes e manter writers congelados.
- Não declarar mocks/fixtures como integração hospedada, segundo ambiente local
  como segunda máquina, relatório do founder como auditoria independente, ou
  detecção como prevenção efetiva.

## 11. Trabalhos locais e recuperação de contexto

No Cloud desta conversa há worktrees separados para as fases históricas. Não
apagar ou sobrescrever worktrees/branches existentes. O checkout
`/workspace/reivro-control` permaneceu em e280fa4, com arquivos **não commitados**:

- docs/RECOVERY_VALIDATION_6_4.md
- docs/STAGING_EXECUTION_6_4.md
- docs/CONTROL_PLANE_003_OPERATIONS.md
- ops/vercel-pilot/staging/control-plane-003.ps1 (kit anterior substituído)
- ops/vercel-pilot/staging/control-plane-003-local.ps1 (cópia do arquivo publicado)

Esses arquivos não devem ser presumidos presentes em um clone novo. O conteúdo
operacional relevante foi consolidado aqui e no guia publicado em e274c82;
não publicar automaticamente o kit substituído nem todo o workspace. Evidências
originais de backup/restauração estão só com o founder, não nestes worktrees.

Para a nova conversa, usar a branch deste handoff, ler o documento e confirmar
Git/estado operacional. Não reconstruir componentes já existentes. Antes de
trabalho futuro em outra branch, preservar o histórico e criar worktree a partir
da referência efetivamente aprovada; nenhum merge é necessário para ler este kit.

## 12. Retomada

> Retome pela branch docs/reivro-handoff-6-4. Ledger 001–003, dispatcher V3 e
> alias V1 confirmados por auditoria em staging somente leitura. Preserve a
> arquitetura, mantenha Private Alpha bloqueada e use o guia pós-003 para
> preparar a matriz de tarefas com identidades separadas. Auth e RLS legada foram
> aprovados conforme relato do founder. Missão 6.4 encerrada em 90/true.
> Retome pelos pré-requisitos da Private Alpha, sem reexecutar gates aceitos.
