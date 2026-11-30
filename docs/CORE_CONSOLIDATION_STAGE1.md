# Core Consolidation — etapa 1

Base operacional: HANDOFF `5a25c03390282e7d18f9a03cbfd82fe8c16125c5`.
Seu ancestral `e280fa4f096ff7aa4d6d190d678982d3ea26fe49` contém o núcleo
integrado. Último journal de referência: staging 90/true. Esta etapa
exercita somente componentes locais.

| Componente | Evidência e lacuna |
| --- | --- |
| Developer Preview (`reivro`, `scop_preview.py`) | Executa o ciclo em Git e SQLite, com decisão manual disponível. O comando `demo` roteiriza papéis e decisões. |
| Agent Integration | Valida contrato de submissão v1. Rótulo do agente é declaração; proveniência de uma sessão real requer registro separado. |
| VERIFY / Rework Firewall | `inspect` resolve BASE/HEAD e lê blobs Git. `scop_task_policy` normaliza o achado e avalia o predicado. |
| Cloud Memory / Control Plane | As RPCs 001–003 persistem claim, resultado, confirmação, política e atores. O caminho de tarefa precisava ligar o snapshot retornado por claim à avaliação Git. |
| Secure Runner | A compilação sintática isolada continua no fluxo legado e na suíte correspondente. A tarefa estática só lê objetos Git e dispensa compilação ou execução. |

## Evidência reproduzível

No checkout confiável, com Python, pytest e a imagem PostgreSQL 17 já
disponível localmente:

```bash
PYTEST_ADDOPTS=-s PYTHON=python3 bash scripts/test-firewall-staging.sh --core-consolidation
```

Um novo repositório Git e o PostgreSQL descartável sem rede recebem duas
revisões distintas. O teste valida as submissões pelo formato Agent
Integration e usa identidades SQL sintéticas. O fluxo é:

1. O Reviewer da fixture aprova a primeira tarefa. O Worker obtém claim e
   persiste resultado INCOMPLETE baseado na ausência de `guide.md` no HEAD.
2. O harness verifica que Agent e Worker não podem aprovar a política e
   que Agent não pode confirmar o achado. A identidade Reviewer confirma
   e aprova o predicado reaproveitado.
3. O predicado em JSONB fica no Control Plane com origem e digest, e seus
   bytes são commitados em `.reivro/protections/<uuid>.json`. A segunda
   tarefa tem seu próprio BASE e critério, que passa.
4. O Worker avalia a proteção do snapshot e observa a mesma falha no HEAD
   novo. O resultado persistido é POLICY_VIOLATION, com o mesmo identificador
   de falha da origem. O teste exige ator correto, confirmação, vínculo da
   origem, digest do manifesto em BASE e igualdade do resultado lido.

`LOCAL_REHEARSAL` registra HEADs, commit do manifesto e hashes das evidências.
Os commits e IDs mudam a cada execução. O seed é código de teste, as decisões
são roteirizadas e o banco é local. Isso comprova a ligação de componentes,
sem equivaler a uma demonstração com um cliente Codex e um humano independentes.

Na execução registrada de 30/11/2026, o primeiro HEAD foi
`d7ee2fd3961a1c49ab4667d95a3ce2e82eecd6c5`, o commit da política
`09522dddad5d9238b81ae375f1a49b8eecb71b86` e o segundo HEAD
`a9c38a284ad119ce878e5225474ef2818cc1050e`. Digest da política:
`ee1f115d751492674ec527830a204d1b165e5c09f9bcf00491ed83fb3ccbccf1`.
Hashes da evidência persistida, na mesma ordem:
`f5a96462a0b094f2df65e3e2f22e84efaec43681e262e63c8f8dbd8d2e48ae51`
e `59e5f35c141fd400b4fcae85caa2221938eb924001dda6252fde5dd592fddd20`.
O harness PostgreSQL completo passou (44 testes). O lote Python de
Developer Preview, Agent Integration, Task Verification e Task Firewall
passou (41 testes, dois opt-ins não executados).

A ponte `scop_task_cloud_verify.build_result` é usada pelo harness, sem
cliente remoto novo. Aceita contrato de tarefa estático completo e apenas
políticas `exists`. HEAD incompatível, política desconhecida, digest ou
manifesto indisponível interrompem antes de produzir um resultado para
finish. O contrato continua vinculado à resposta confiável de claim e o
backend preserva lease, attempt, fence e snapshot. Nenhuma mudança de
schema, rede, execução arbitrária ou publicação de Checks é necessária.

## Próximo passo mínimo

No ambiente local descartável, seguir o [protocolo Codex real](alpha/README.md#real-codex-protocol)
com o agente já autorizado e um Reviewer humano independente: duas entregas
Git reais, uma confirmação explícita entre elas e comparação da evidência
de reincidência. Guardar os SHAs, eventos, decisão humana e digest do
manifesto. Quando a verificação local passar, reconciliar esse resultado
com o roteiro operacional 6.5.1. O uso hospedado exige a qualificação das
sessões reais e autorização própria para os eventos 91 e 92. Private Alpha
continua bloqueada.

## Auditoria de encerramento — 30/11/2026

**Aceite técnico local:** `06c3431b34f7ad4936da33d14859bfb0fe17caa8`.
Handoff 5a25c03 e núcleo e280fa4 são ancestrais. Git fsck passou e as
migrations 001–003 são byte a byte iguais às do núcleo. O incremento
reaproveita Agent Integration, VERIFY Git, predicados do Firewall e as
RPCs existentes do Control Plane. O Secure Runner foi coberto na suíte
legada. Nenhuma conexão com staging foi necessária para esta auditoria,
e 90/true segue como baseline registrada.

- **Evidência:** execução de auditoria confirmou o digest PostgreSQL
  `ee1f115d751492674ec527830a204d1b165e5c09f9bcf00491ed83fb3ccbccf1`
  no manifesto versionado em BASE. O resultado produzido pelo Worker
  coincide com a leitura persistida, com HEADs distintos e a mesma
  chave de falha. Uma sondagem com commits Git descartáveis recompôs
  o SHA-256 da evidência independentemente e repetiu a avaliação com
  resultado idêntico.
- **Falhas fechadas:** na sondagem, um byte adicional no manifesto e
  a ausência do manifesto em BASE foram rejeitados antes de gerar
  resultado de finish. O harness também rejeita digest do snapshot
  adulterado e associação incorreta de HEAD. O erro da ponte ainda
  depende de tratamento pelo chamador. A ponte não coordena retry
  nem certifica a veracidade de um Worker comprometido.
- **Autorização e revogação:** regressões locais negaram aprovação por
  Agent/Worker, preservaram o ator Reviewer, negaram finish após perda
  de membership do Worker e produziram INCONCLUSIVE quando o snapshot
  mudou por revogação antes do finish. Sem mudanças nas RPCs ou RLS.
- **Testes reexecutados no commit:** harness PostgreSQL, **44 passed**.
  Developer Preview, Agent Integration, VERIFY e Task Firewall,
  **41 passed, 2 skipped**. Os skips são benchmarks parametrizados por
  `REIVRO_TASK_BENCHMARK_OUTPUT` e `REIVRO_TASK_FIREWALL_OUTPUT`. Esses
  destinos não foram definidos porque o aceite é funcional, não uma
  coleta de medições. Os dois lotes emitiram um aviso de depreciação
  do plugin AnyIO para pytest, sem falha.

**Publicação preparada, pendente de verificação externa.** A branch
`feat/core-consolidation-stage-1` ainda não existia no remoto na revisão.
O workflow do commit reage a PR para main ou execução manual, sem
trigger push. Os dois `vercel.json` versionados desativam deploy Git,
mas o conector confirmou um projeto Vercel vinculado ao repositório e
não expôs a raiz e as regras efetivas de preview. Antes do push,
confirmar nas configurações efetivas que esta ref não dispara preview,
build ou workflow cobrável em integrações conectadas. Após a confirmação,
a ref preparada é `git push origin HEAD:refs/heads/feat/core-consolidation-stage-1`,
executado nesta branch com o commit documental revisado. Nenhum PR,
deploy, merge ou push foi executado na auditoria.
