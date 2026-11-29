# Gate 6.4 — isolamento e remoção de membership

Baseline 75/true, oito fixtures e cinco memberships. Usar a membership
viewer A no projeto A como alvo dedicado deste ensaio, sujeito à aprovação
específica. Reviewer A e Reviewer B servem como controles independentes.

1. Reutilizar login protegido e cliente HTTP sem redirects dos kits JWT.
   Confirmar UUIDs com Auth. Manter o JWT original de Viewer A em memória.
   Confirmar a mesma identidade com GET /auth/v1/user antes e após a
   remoção. Não renovar o token. JWT expirado ou resposta ambígua invalida o ensaio.
2. Antes da mudança, ler a submissão concluída de A via task_dispatch/read
   com Viewer A e Reviewer A. Exigir HTTP 200 e objeto com id exato. Com
   Reviewer B, exigir HTTP 403 e código PostgreSQL 42501 para o mesmo alvo.
   Confirmar a leitura legada autorizada de B pelo Reviewer B como controle.
3. Capturar snapshot consistente de memberships, fixtures, policies e journal.
   Somente após autorização, o operador remove a única linha de Viewer A
   no projeto A em transação com predicados de projeto, UUID e papel.
   Contagem diferente de um implica rollback. Preservar os dados necessários
   à restauração e confirmar sua autorização separadamente.
4. Com os mesmos bytes do JWT de Viewer A, exigir Auth HTTP 200 e
   task_dispatch/read HTTP 403/42501 para a leitura antes permitida.
   Repetir controles de Reviewer A e Reviewer B. Comparar snapshots.
   Resultado esperado: apenas a membership alvo ausente, journal 75/true
   e fixtures e policies idênticas. Sem repetir operação após resposta incerta.

A RPC read retorna o objeto da submissão sem actor e sem state obrigatório.
O corpo de negação usa code, e 401 não comprova revogação de acesso.
Guardar somente status, código e classificação no recibo privado.
O classificador local cobre esses formatos sem credenciais ou chamadas HTTP.
