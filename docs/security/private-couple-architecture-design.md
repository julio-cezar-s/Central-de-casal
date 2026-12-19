# Central de Casal — arquitetura privada e enxuta

Status: proposta de arquitetura para revisão. Não autoriza migrations em produção, deploy ou liberação da sincronização.

## Objetivo
Manter a Central de Casal como um espaço privado de duas pessoas, acessível no navegador e instalável como PWA em Android e iOS. O Supabase será usado como serviço de autenticação, autorização e transporte/armazenamento de ciphertext; não deverá receber conteúdo pessoal em texto aberto nem chaves capazes de descriptografá-lo.

## Requisitos essenciais
- Criptografia ponta a ponta: conteúdo sensível é cifrado no dispositivo antes de sair dele.
- O Supabase não recebe senha mestra, DEK, chave privada em claro ou plaintext de conteúdo protegido.
- Acesso limitado às duas identidades vinculadas ao casal, com autorização também aplicada no servidor.
- Dados locais protegidos no IndexedDB; desbloqueio do cofre não equivale a autenticação no Supabase.
- Backup/recuperação preserva a confidencialidade e não depende de guardar plaintext no servidor.
- Compatibilidade com navegadores modernos, PWA no Android e Safari/PWA no iOS.
- Sem serviços pagos ou dependências novas sem justificativa.

## Fora do escopo
- Escala multiempresa, equipes, múltiplos casais por usuário ou administração corporativa.
- Rotação frequente de chaves e protocolo complexo de épocas sem necessidade concreta.
- Aplicativo nativo separado nesta fase.
- Migração destrutiva, limpeza automática de dados legados ou alterações em produção durante a implementação.

## Modelo de segurança proposto
- Manter o cofre pessoal existente e suas chaves protegidas por senha mestra/recuperação.
- Reutilizar a identidade ECDH P-256 de cada participante, após confirmar identidade/fingerprint por canal confiável.
- Derivar uma chave de casal por ECDH + HKDF-SHA-256, com contexto vinculado ao casal e às identidades. A chave derivada só existe em memória e/ou em armazenamento local cifrado pelo cofre pessoal.
- Usar AES-GCM-256 com IV aleatório único por operação e AAD vinculando tipo de registro, casal, identificador e versão.
- O servidor armazena ciphertext, IV, versão, identificadores e metadados mínimos necessários para autorização/sincronização.
- Não considerar ocultação por RLS como substituta da criptografia: RLS limita acesso, E2E protege o conteúdo mesmo em caso de leitura indevida do banco.
- Saída/revogação de membro bloqueia acesso futuro no servidor. Antes de permitir nova associação após saída, exigir nova chave compartilhada para dados futuros; não reutilizar automaticamente a chave anterior. Histórico antigo não pode ser “desvisto” por quem já recebeu sua chave.
- Evitar sistema geral de épocas nesta fase; implementar somente a renovação mínima no evento de revogação/reentrada, se o fluxo atual permitir isso com segurança. Caso contrário, manter sincronização bloqueada até desenhar essa transição.

## Arquitetura de aplicação
- Manter HTML/CSS/JavaScript e Supabase atuais.
- Separar claramente: autenticação, cofre pessoal, identidade ECDH, serviço de criptografia compartilhada, repositório remoto ciphertext e interface.
- Toda leitura remota descriptografa somente no cliente após autorização e desbloqueio.
- Toda gravação valida conteúdo localmente, cifra antes da chamada Supabase e nunca envia plaintext protegido.
- Quizzes: título, perguntas e respostas cifrados no cliente. Respostas privadas por padrão; compartilhamento explícito entrega ao criador apenas a chave de resposta envelopada para sua identidade. Revogação remove o envelope remoto para novos acessos, sem prometer apagar cópias já abertas.
- Preservar os dados legados até migração verificada, com modo de leitura/migração controlado e sem apagar cópias automaticamente.

## Backup e troca de aparelho
- Backup remoto contém somente cofre e identidade privada já cifrados por chave derivada localmente; a senha mestra/código de recuperação nunca é enviado em claro.
- Validar recuperação em um perfil/navegador limpo e em aparelhos reais antes de depender do backup.
- Documentar claramente que perder senha mestra e código de recuperação pode tornar os dados irrecuperáveis; não criar recuperação que permita ao servidor descriptografar o cofre.

## Limites e ameaças
A proposta protege contra leitura do banco/backup pelo provedor, vazamento de ciphertext e acesso a dados sem as chaves locais. Não protege um aparelho já desbloqueado/comprometido, captura de tela, cópias que um participante já descriptografou, malware, phishing da senha ou metadados inevitáveis (contas, horários, tamanho e relações entre registros). “Segurança máxima” significa reduzir riscos com medidas verificáveis, não prometer segurança absoluta.

## Plano de validação
1. Auditar os fluxos atuais e inventariar cada dado sensível, local/remoto e plaintext/ciphertext.
2. Validar cofre, ECDH, HKDF, AAD, IV e backup isoladamente com testes negativos.
3. Implementar pareamento/confirmacão de identidade nos dois aparelhos.
4. Implementar um fluxo vertical pequeno de sincronização ciphertext-only, sem tocar quizzes ou dados legados.
5. Testar autorização/RLS e tentativas de leitura por terceiro; inspecionar payloads para garantir ausência de plaintext/chaves.
6. Integrar os tipos de registros gradualmente, depois os quizzes e compartilhamento/revogação.
7. Validar backup/restore, perda de sessão, troca de aparelho e cenários de saída/reentrada.
8. Somente após aprovação de todos os testes, planejar migrations e ativação gradual em produção.

## Restrições operacionais
- Trabalhar somente na branch `security/crypto-quiz-encryption` até revisão explícita.
- Não aplicar SQL no Supabase de produção, não alterar dados reais, não fazer deploy e não remover o bloqueio de sincronização sem autorização expressa.
- Cada etapa deve começar com teste reproduzível, mudança pequena e verificação de regressão.


## Auditoria técnica — primeira etapa (19/12/2026)

A validação isolada da base criptográfica foi iniciada na branch de desenvolvimento, sem alterações em produção.

- ECDH P-256 + HKDF-SHA-256: os dois participantes derivam uma chave compatível e conseguem autenticar a mesma mensagem de teste.
- Fingerprints: uma fingerprint do parceiro adulterada é rejeitada.
- AES-GCM-256: alterações no ciphertext e no contexto autenticado são rejeitadas.
- Contexto de dados: registros são vinculados ao casal, identificador, época e finalidade (registro/quiz).
- IV: operações repetidas geram IVs distintos nos testes automatizados.
- Envelope de chave: recuperação com senha correta funciona; senha incorreta e parâmetros PBKDF2 abaixo do mínimo são rejeitados.
- Par de identidade ECDH: foi encontrada uma lacuna em que a função aceitava uma chave pública própria incompatível com a chave privada fornecida. A derivação agora verifica a correspondência por meio de um par ECDH efêmero de prova, sem tornar a chave privada do participante exportável.

**Verificações automatizadas:**
- Workflow de primitivas E2E: [run 50487315438](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50487315438) — concluído com sucesso.
- Suíte de regressão criptográfica e respostas de quiz: [run 50487209286](https://github.com/julio-cezar-s/Central-de-casal/actions/runs/50487209286) — concluído com sucesso.
- O teste de correspondência entre chave pública e privada foi observado falhando antes da correção e passando depois.

**Limites desta etapa:** estes testes validam primitivas e contratos criptográficos isolados. Ainda não comprovam o pareamento pela interface nos dois celulares, o fluxo completo de épocas, o transporte remoto ciphertext-only, a recuperação em aparelho limpo nem a segurança operacional em produção. A sincronização continua bloqueada; nenhuma migration de produção ou deploy foi realizado.
