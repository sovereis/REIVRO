# Missão 6.5 — fronteira de confiança

O HANDOFF de 6.4 registra o baseline 90/true. Esta etapa usa apenas
probes locais e um cliente de operação única. O cliente fixado no staging
fica em revisão offline por padrão. `-Execute` depende de autorização
operacional específica.

## Configuração operacional

| Papel | Fronteira e autoridade |
| --- | --- |
| Reviewer | Dispositivo sob controle humano, sessão própria e checkout verificado independente. Senha digitada ali. Revisar o pedido serializado e confirmar seu SHA-256 antes de enviar. |
| Agent | Conta e runtime próprios, sem acesso administrativo ao dispositivo, disco, console, gerenciador de senhas, sessão ou controle remoto do Reviewer. Recebe apenas acesso Agent e dados da tarefa. |
| Worker | Runtime e credencial próprios. A saída de claim e o controle de attempt/fence permanecem nessa fronteira. |

Entre fronteiras passam apenas dados JSON sem segredos. O Reviewer abre a
cópia do pedido em checkout confiável. O Agent não controla o executável, o
terminal, os argumentos ou a automação de confirmação do Reviewer. Evitar
pastas graváveis compartilhadas, encaminhamento de agentes, clipboard
sincronizado, Docker socket e perfis de navegador compartilhados. Se o
Agent controla o host ou o daemon que hospeda o Reviewer, a configuração
falha no critério de separação.

`Invoke-ReivroSeparatedRole.ps1 -Role Reviewer -RequestPath <arquivo>`
mostra offline papel, ação, UUID e hash. O modo autorizado autentica apenas
o papel selecionado, verifica o UUID da sessão e envia uma RPC. O Reviewer
confirma `REVIEW-<sha256>` no terminal humano. Guardar na fronteira humana
o hash, a ação e o UUID e reconciliar o ator e o sujeito com o journal
existente. O journal do servidor autentica o ator, enquanto o hash local
vincula a confirmação ao pedido. O protocolo atual não atesta presença
humana criptograficamente.

## Evidência local

`bash scripts/test-trust-boundary.sh` exige Docker com imagem PostgreSQL
17 local e pytest. Compartimentos independentes usam rede desativada,
usuário sem privilégios, raiz somente leitura, capacidades removidas e
sem mounts do host. Marcadores sintéticos existem no arquivo privado e no
ambiente de processos do Reviewer e do Worker. O probe Agent verifica a
ausência dos marcadores, da interface do daemon e de rede externa.

O harness PostgreSQL executa à parte o controle de autoridade com
identidades sintéticas. Agent e Worker recebem negação para aprovação de
contrato, política, proteção legada e autorização de correção, sem
eventos novos. A decisão permitida do Reviewer registra o ator correto.

O operador do Docker faz parte da base confiável. Os probes validam a
fronteira dentro do runtime restrito e as regras SQL separadamente.
Uma sessão Agent com acesso ao Docker do host está fora dessa fronteira.
Validação com humanos e máquinas independentes e JWTs reais, transporte
ponta a ponta e confirmação de práticas operacionais ainda são pendentes.
Private Alpha permanece bloqueada.

### Reviewer em iPhone

`reivro_reviewer_ios.py` usa apenas a biblioteca padrão Python. Copie o
arquivo do commit revisado e o JSON `reviewer-approve-contract.json` para
a pasta local da a-Shell. Rode
`python3 reivro_reviewer_ios.py reviewer-approve-contract.json` em modo
offline. Registre privadamente o hash canônico do cliente iOS. O modo
operacional exige esse hash, confirmação REVIEW e Auth do Reviewer A
via HTTPS validado. Entrada oculta indisponível encerra o cliente.
O modo offline foi testado no ambiente de desenvolvimento, incluindo
adulteração e hash divergente. A rodada no iPhone ainda precisa ser
confirmada. Execução hospedada requer autorização específica.
