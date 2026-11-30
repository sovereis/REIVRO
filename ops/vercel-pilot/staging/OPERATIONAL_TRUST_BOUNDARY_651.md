# 6.5.1 — fronteira operacional sem segundo dispositivo

Use um host Windows confiável e três contas padrão independentes, com
sessões e perfis próprios. O Agent pode controlar seu próprio checkout e
processos. O Reviewer e o Worker recebem o cliente verificado diretamente
do GitHub em seus próprios perfis. A conta administrativa usada para
provisionar o host pertence ao operador humano.

**Bloqueador:** se o Agent opera como Reviewer, possui elevação, controla o
host, o Docker/hipervisor ou o terminal do Reviewer, três processos ou
pastas não separam confiança. Nesse caso, mantenha o Reviewer e o Worker em
contas do host e mova o Agent para um ambiente já disponível, isolado e
sem controle do host. Se não existir essa fronteira, interrompa o gate.
Uma interface web, por si só, não protege um navegador acessível ao Agent.

## Qualificação offline no host

1. O operador confirma os três SIDs com `whoami /user` em sessões
   independentes. Confere grupos, administração de Docker/VM, sessões de
   automação e ferramentas de acesso remoto. O Agent não recebe credenciais
   administrativas, profiles, consoles, volumes graváveis ou interfaces de
   controle dos outros papéis. Evite sincronização de pastas e clipboard
   entre as sessões. O checkout do Reviewer fica em seu perfil e ele
   inicia PowerShell com `-NoProfile` pelo caminho do sistema.
2. Em Reviewer e Worker, crie um arquivo com marcador sintético dentro do
   perfil privado e confirme leitura pelo dono. Na sessão real do Agent,
   tente abrir cada arquivo pelo caminho exato e exija acesso negado. Um
   arquivo que o dono não consegue ler invalida o teste. Verifique que o
   Agent não consegue alterar os checkouts de Reviewer e Worker, nem
   inspecionar ou controlar suas sessões pelas interfaces que possui.
   Nenhum segredo real é usado nesta qualificação.
3. Confira os bytes dos scripts e do SQL contra o commit revisado de uma
   fonte independente do Agent. Na sessão de cada papel, use a respectiva
   fixture JSON já preparada. O cliente fixa os bytes enviados, rejeita
   alterações semânticas e exige a identidade Auth esperada. Nenhum
   argumento fornece senha, JWT ou ator. Apenas JSON sem segredos cruza
   fronteiras.

```powershell
$Root = Join-Path $env:USERPROFILE 'REIVRO-651'
$Staging = Join-Path $Root 'repo\ops\vercel-pilot\staging'
$Runner = Join-Path $Staging 'Invoke-ReivroSeparatedRole.ps1'
$Files = Join-Path $Root 'fixture'
& (Join-Path $Staging 'Test-ReivroTrustBoundary651.ps1')
# Uma linha por sessão, conforme seu próprio papel.
& $Runner -Gate651 -Role Reviewer -RequestPath (Join-Path $Files 'reviewer-approve-contract.json')
& $Runner -Gate651 -Role Agent -RequestPath (Join-Path $Files 'agent-submit.json')
& $Runner -Gate651 -Role Worker -RequestPath (Join-Path $Files 'worker-read.json')
```

A revisão do Reviewer deve mostrar SHA-256
`f19884a3f84f422435d6855ff943748d17797315911a110904bfee4766be065d`.
O teste offline automatizado cobre alteração do contrato, campo ator
injetado, autenticação com UUID incorreto, ação de aprovação no cliente
Agent/Worker e formatos RPC. O teste Docker existente cobre arquivos,
ambientes e interfaces com marcadores e a autoridade SQL. Esses testes
locais não substituem a qualificação das três sessões do host.

## Procedimento operacional — depende de nova autorização

Operador de auditoria, fora do ambiente do Agent, usa
`audit_trust_boundary_651.sql` pela conexão de staging `verify-full` já
aprovada, via `psql -X -W -qAt -v ON_ERROR_STOP=1 -d $Conn -v checkpoint=90 -v baseline_sha256= -f $Audit`.
`$Audit` é o caminho do SQL no checkout verificado. Guarde o fingerprint
emitido. Para as etapas seguintes, use `-v checkpoint=91` ou `92` e
`-v "baseline_sha256=$Baseline"`, com `$Baseline` igual ao valor guardado.

1. Com 90/true e os dois IDs ausentes, Reviewer executa a sua linha com
   `-Execute`. Confere o payload e confirma
   `REVIEW-f19884a3f84f422435d6855ff943748d17797315911a110904bfee4766be065d`.
   Guardar hash e recibo sanitizado na sessão humana. Auditoria exige
   evento 91 de aprovação com ator Reviewer A e conteúdo fixado.
2. Só após confirmar o 91 e com autorização para submissão, Agent roda
   sua linha com `-Execute`. A auditoria de 92 exige ator Agent A,
   contrato, digest e HEAD vinculados, submissão sem execução e
   fingerprint do estado anterior idêntico.
3. Worker, em sua sessão isolada e com autorização para autenticar, roda
   sua linha com `-Execute`. A única RPC permitida nesse gate é `read`.
   Verifique o UUID retornado e reconfirme 92/true com o mesmo fingerprint.
4. Em resposta incerta ou divergência, pare e reconcilie somente por
   leitura antes de qualquer tentativa. Nenhum claim pertence a este gate.

A futura web deve manter sessão humana separada e chamar o mesmo backend,
que autoriza a partir de `auth.uid()` e memberships. O SHA-256 confirma a
solicitação vista e o journal confirma o ator autenticado. Presença humana
e ausência de controle do host pelo Agent são condições operacionais.
Private Alpha continua bloqueada.
