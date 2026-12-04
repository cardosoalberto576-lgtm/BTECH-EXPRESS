# BIVAI — piloto (Chamou, chegou!)
Central de fornecedores, encomendas, corridas fechadas de passageiros, lotações com vagas e GPS de embarque sob autorização. Redirecionamento ao Uber Envios apenas para encomendas. Não há catálogo nem entrega pelo fornecedor.

## Publicação
1. Settings > Pages > Deploy from a branch > main / (root).
2. Crie um projeto separado no Supabase e execute schema.sql no SQL Editor.
3. Preencha config.js apenas com Project URL e Publishable key (ou anon pública). Nunca use service_role, sb_secret ou senhas.
4. Configure a URL HTTPS publicada em Authentication > URL Configuration.
5. Crie sua conta no aplicativo e autorize-a como administrador com o comando comentado no fim de schema.sql.
6. Teste com contas separadas antes de divulgar. No Android, use Instalar aplicativo no navegador, quando disponível.

## Limitações
Sem nuvem configurada, o modo de demonstração grava apenas no navegador. Os fornecedores de exemplo são fictícios. Banco e autenticação ainda não testados em projeto real. A aprovação documental de motoristas, moderação, recuperação de senha pela interface, notificações push e rastreamento GPS não estão implementados. Motoristas autenticados podem ver corridas abertas e contatos comerciais; não inclua dados de clientes. Valide permissões, concorrência, privacidade e segurança antes do lançamento. As transações financeiras são externas. Uber Envios abre externamente, sem cotação, contratação ou rastreamento automáticos. Confira a disponibilidade local e regras de transporte, especialmente baterias danificadas. Não use corrida de passageiros para encomendas. Sem integração comercial oficial com Uber.

## Atualização 3.0
Em projeto novo, execute schema.sql completo. Se o schema 2.0 já estiver aplicado, execute somente migration-3.0.sql. Não execute ambos. Motoristas de passageiros devem ser aprovados manualmente em Conta > Gerenciar motoristas, após verificação de identidade, veículo, habilitação e autorizações locais. O banco limita vagas aceitas em uma viagem anunciada; o número exibido é o anunciado, não o saldo atualizado. O GPS registra um ponto estático autorizado, aberto no Google Maps; não há mapa ao vivo. Em modo local todos os dados são demonstração, não há comunicação real. Não divulgue para operação pública antes de testar RLS, concorrência, autenticação, consentimento, retenção de dados e permissões municipais/estaduais pertinentes. SQL preparado e não executado nesta atualização.

## 3.2 — taxas de viagem
R$ 2 por nova solicitação de passageiros (lotação/corrida fechada), além do valor do motorista. Não é por assento. Encomendas e Uber Envios ficam sem taxa. Sem cobrança retroativa. Cancelamento dispensa taxa pendente ou registra estorno a realizar se já recebida. O administrador configura a chave Pix e registra recebimentos/estornos somente após verificar o extrato. Sem bloqueio por falta de pagamento nesta versão e sem integração bancária; os totais do painel abrangem os últimos 500 registros. Não publique para operação real sem testar a migração e as regras de acesso. Projeto novo: execute schema.sql completo; projeto com 3.0 já aplicado: execute somente migration-3.2.sql. Pix manual depende de chave e conciliação. A taxa deve ser informada antes de solicitar a viagem.

## 3.3 — administrador único e nova taxa
A taxa de novos pedidos de passageiros passa a R$ 1,50. Registros anteriores de R$ 2,00 permanecem com seu valor original; Pix e estornos mostram o valor do registro. O banco restringe express_admins a uma única linha, sem permissão de escrita para clientes ou motoristas. A conta do proprietário precisa ser vinculada pelo UUID confirmado no Supabase; não há cadastro público de administrador. Se houver mais de um administrador preexistente, a migração falha em vez de removê-los silenciosamente. Projeto novo: executar schema.sql completo; projeto 3.2: executar migration-3.3.sql. Não executado em banco real nesta atualização. As rotas Macapá–Anauerapucu e Santana–Anauerapucu (ida e volta) ficam no topo do menu.

## 4.0 — piloto de usabilidade
Novo início e painel do motorista, disponibilidade online/offline validada no servidor, avisos dentro do app, repetição de viagens, favoritos e avaliações vinculadas a viagens concluídas, denúncias para o administrador, compartilhamento manual de dados da viagem com familiares. Promoção: primeiras três solicitações de viagem por conta (inclusive canceladas), sem taxa; depois R$ 1,50. Pedidos antigos não são alterados. Rascunhos ficam em memória enquanto a página está aberta, não há fila de envio offline. GPS pontual, Pix manual, sem push em segundo plano, sem código de embarque, sem bloqueio geral de usuários ou programa de indicação ainda. A migração não foi executada em banco real. Para projeto novo use schema.sql; para projeto com 3.3 aplicado, execute migration-4.0.sql. Teste antes de operar.

## 4.1 — pedido de passageiro simplificado
Destino (cidade/localidade) e GPS obrigatório; origem aproximada vem do perfil ou rota selecionada e não é geocodificada. Passageiros e horário ficam em opções recolhidas, com padrão de 1 passageiro e saída assim que possível. O motorista aceita a solicitação, vê o ponto GPS, propõe o valor total e o cliente confirma ou cancela. Para pedidos novos, a confirmação é exigida antes do embarque. A taxa da plataforma permanece separada, com as três primeiras solicitações gratuitas e R$ 1,50 após a promoção. Encomendas mantêm formulário próprio. Migração 4.1 ainda não aplicada em banco real; projeto novo usa schema.sql completo; projeto 4.0 usa migration-4.1.sql. Não há cobrança automática nem rastreamento ao vivo.

## 4.2 — GPS primeiro
Solicitação de passageiros: GPS, modalidade (lotação ou particular), destino e número de passageiros. Sem endereço de embarque manual, destino duplicado, preço informado pelo cliente, observações ou horário livre. Lotações anunciadas mantêm seu horário de saída. Atualização do cache para 4.2. Não exige nova migração além da 4.1.

## 4.3 — identidade visual de mobilidade
Ícone vetorial de carro e motocicleta e ilustração de abertura com veículos e rota. Atualização do manifesto e cache; ícones de instalações existentes podem depender da atualização do navegador ou reinstalação.

## 4.4 — WhatsApp e propriedade do projeto
Importação voluntária por copiar e colar; interpretação local por regras de cidades, horários e vagas; revisão e confirmação pelo próprio passageiro/motorista antes de publicar. Não lê grupos automaticamente, não utiliza API do WhatsApp nem envia a mensagem original ao banco. Compartilhamento de anúncios pelo seletor do aparelho (ou cópia). Horários e vagas devem ser revisados. Consulte DIREITOS.txt. Repositório público permite visualização e forks; migrar para hospedagem compatível antes de torná-lo privado. Registro INPI e vinculação do administrador único ainda pendentes.

## 4.6 — Encomendas simplificadas
GPS primeiro; destino e endereço de entrega; descrição do objeto. Sem frete oferecido, horário livre ou observações. Retirada em fornecedor mantém endereço cadastrado. Motorista propõe frete e cliente confirma; Uber externo não usa esse fluxo. Sem taxa BTECH nas encomendas. Destaque para importação do WhatsApp e avisos de novo valor. Pagamentos automáticos não habilitados. Migração 4.6 aplicada no banco do projeto.

## 4.7 — Corridas particulares em todo o Amapá
Seleção de origem e destino entre os 16 municípios do Amapá e Anauerapucu (Santana), inclusive viagens dentro do mesmo município. GPS obrigatório no embarque. Preço negociado diretamente, informado pelo motorista e confirmado pelo cliente; taxa da plataforma separada. Não representa garantia de motorista disponível, trajeto viável ou autorização de transporte. Nenhuma alteração nas cobranças. Lista de localidades também utilizada na interpretação de mensagens.

## 5.0 beta — preparação de lançamento
Código de embarque de quatro dígitos, cinco tentativas e desbloqueio administrativo; novos pedidos somente. Chamados internos de suporte, painel agregado, disponibilidade recente por município declarado, convite sem bônus, aviso preliminar de privacidade, recuperação de senha com URL explícita. Configurar URL oficial e redirects no painel Auth antes de testar e-mail. Sem push em segundo plano, rastreamento ao vivo, agendamento, bônus de indicação ou cobrança automática. Revisão jurídica, segurança e testes reais pendentes. Não liberar como produção comercial ainda.

## 5.1 beta — Corridas dentro de Mazagão e destinos compartilhados
Card próprio no início, GPS, endereço livre, confirmação de que embarque e destino ficam na cidade (sem geofencing automático). Preço negociado e PIN mantidos. Web Share Target POST para PWA Android instalado; serviço transfere texto/URL via fragmento local, removido ao abrir. Links curtos exigem endereço manual. Sem parceria da aba de transportes do Maps. Teste em Android real pendente.

## 5.2 beta — fechamento de testes
Corrige restauração de formulário particular após erro de envio; importa compartilhamento recebido com aplicativo já aberto; desativa instruções de cobrança Pix e confirmação de recebimento pelo painel beta. Taxas internas continuam sendo geradas como registros de teste; não cobrar ou reconciliar esses registros na produção. Antes de ativar pagamentos, separar e dispensar registros beta, revisar a regra das três gratuidades, implementar consentimento e cobrança segura no servidor, testar em ambiente autorizado. Sem cobrança automática.

## 5.3 beta — Entrada e cadastro
Tela de boas-vindas para usuários sem sessão, formulários separados de login e cadastro por e-mail, mostrar senha, recuperação, completar perfil e botão OAuth Google. Requer configurar Google Auth Platform (cliente web, origem https://cardosoalberto576-lgtm.github.io e callback https://bchwdvwmzmovwxtnwhsj.supabase.co/auth/v1/callback) e provedor Google no Supabase. Site URL e Redirect URLs devem incluir https://cardosoalberto576-lgtm.github.io/BTECH-EXPRESS/. Não armazenar segredo OAuth no GitHub. Google não habilitado nesta alteração. Login por e-mail preservado. Sem mudança em privilégios administrativos ou pagamentos.

## 5.4 beta — lotação coletiva
Motorista anuncia 2–20 lugares (0 para encomendas). Passageiros reservam uma viagem publicada. Contador agregado de reservados/confirmados/embarcados, limite de reservas no banco, partida separada e condicionada a todos os lugares embarcados com código. Horário é previsão, novas reservas no dia anunciado. Pedido individual de lotação sem rota não inicia. Corridas particulares e urbanas preservadas. Teste real entre contas ainda necessário; desistência após embarque exige suporte. Sem mudanças em pagamentos.

## 5.5 beta — início após autenticação
Login por e-mail, Google e sessões existentes abrem a aba Início (painel inicial para motorista). Perfil incompleto recebe aviso com botão para completar dados, sem abrir Conta automaticamente. Salvar perfil retorna ao Início. Sem mudanças no banco ou nas permissões.

## 5.6 beta — escolha inicial de perfil
Contas com perfil incompleto veem na tela Início dois botões: Sou passageiro ou Sou motorista. Cadastro simplificado por modalidade, nome Google preenchido quando disponível; motorista informa veículo e placa e continua sujeito à aprovação existente. Perfis completos mantêm o acesso habitual. Sem mudanças no banco, OAuth ou privilégios.

## 5.7 beta — cadastro apenas no primeiro acesso
Oculta seleção inicial após perfil completo salvo na nuvem, inclusive em novos acessos. Administrador não vê seleção inicial; aguarda sincronização antes de exibir cadastro. Remove botão redundante Sou motorista da home; edição do perfil permanece em Conta. Sem alteração de permissões ou pagamentos.


## 5.8 beta — testes de família (ramificação de revisão)
Protege a sincronização contra respostas antigas de uma sessão encerrada ou trocada; evita mensagem de sucesso quando a rede falha e espera sincronização anterior antes de atualizar a tela após salvar perfil. Sem migração SQL, alteração de privilégios ou cobrança. Cache da interface atualizado; não altera dados persistidos. Sete testes simulados passaram (cadastro novo/completo, administrador, espera de sincronização, contagem de lotação, sessão encerrada e erro de sessão anterior). Reproduzir com `node tests/beta-5.8.cjs`. Não substituem testes reais em aparelhos nem validação das políticas e RPCs do banco.

### Roteiro de teste familiar
Use contas próprias de teste, sem dados de terceiros, sem pagamentos e sem deslocamento real obrigatório. Não apagar cadastros ou registros já existentes.
1. Passageiro e motorista: entrar com Google em aparelhos separados, completar perfis, sair e entrar novamente. Verificar início, ausência de seleção de cadastro depois de salvo e isolamento do painel administrativo. Administrador verifica aprovação manual do motorista.
2. Motorista aprovado anuncia uma lotação de duas vagas. Uma conta de passageiro reserva uma vaga; confirmar o preço de teste. Verificar que não pode iniciar antes de todos os embarques. Outra conta reserva a segunda vaga; verificar que uma terceira reserva é rejeitada, inclusive quando duas reservas competem pela última vaga.
3. Confirmar valores e códigos de embarque individualmente; só depois dos dois embarques a saída deve ficar habilitada. Testar código incorreto sem exceder o limite, cancelamento antes de embarque e atualização de vagas.
4. Testar corrida particular, urbana e encomenda separadamente, com consentimento de GPS e preço de teste. Não confirmar viagem real nem cobrar.
5. Alternar conexão, atualizar dados, sair durante atualização e entrar com outra conta; verificar que nenhum perfil anterior reaparece. Conferir avisos internos com app aberto.
6. Registrar horário, aparelho, perfil, versão, passos, resultado esperado e ocorrido; ocultar telefones, localização exata e códigos em capturas.
7. Antes do lançamento: validar segurança/RLS e concorrência em banco de teste, segregação das taxas beta, pagamento em sandbox e webhook verificado, notificações opt-in, rastreamento com consentimento e acesso restrito, revisão das exigências legais locais.

### Atualizações dos aplicativos instalados
A distribuição continua pelo mesmo endereço GitHub Pages. O service worker prioriza a rede; ao abrir uma nova sessão online, a versão publicada é obtida automaticamente. Quando o aplicativo permanece aberto, a interface verifica uma nova versão ao voltar ao foco, recuperar a conexão e a cada três minutos, exibindo aviso com opção de atualizar. Não força recarregamento durante uso; bloqueia atualização manual enquanto formulário, rascunho, sincronização ou envio estiverem ativos. Não limpa armazenamento local nem dados do Supabase. Na publicação de cada versão, atualizar também o identificador `meta[name="btech-build"]` no index.html e o nome CACHE no sw.js; publicar ambos juntos. Alterações somente na ramificação de desenvolvimento não chegam aos usuários até publicação no main. A entrega depende de conexão, do GitHub Pages e do navegador; aparelhos com versão anterior precisam reabrir o app online uma vez para obter o novo mecanismo. Testes de interface instalada em Android/iOS ainda pendentes.

## 5.9 beta — BIVAI
Nova marca visível no título, telas, convites e manifesto de instalação. Slogan: Seu destino começa aqui. Mantidos repositório, endereço de hospedagem, start_url, escopo, chaves locais, login e tabelas do banco; nenhuma migração ou cobrança. Ícone de mobilidade existente preservado. O nome na tela inicial de instalações antigas pode depender do navegador e não mudar imediatamente. Sete testes simulados de regressão aprovados; validar em dispositivos reais. Disponibilidade jurídica da marca pendente.

### 5.9 beta.2 — imagem da marca
Logo BIVAI gerada para a marca, otimizada em WebP 192×192 e utilizada no cabeçalho, login e manifesto. SVG compatível com caminhos existentes incorpora a mesma imagem. Ilustração de mobilidade do início preservada. Cache atualizado; armazenamento, login e banco intactos. O ícone instalado pode depender da atualização do navegador.

### 5.9 beta.3 — envio de viagens
Avisos de validação e falhas da rede aparecem dentro dos formulários, mensagens do servidor preservadas, botões exibem progresso e evitam envio repetido. Publicação de lotação continua exigindo perfil e aprovação de motorista. Sem alteração no banco, nas permissões ou nos registros existentes. Testes reais em dispositivos pendentes.

## 5.10 beta — saída com vagas livres
Motorista aprovado pode iniciar lotação com pelo menos um passageiro embarcado com preço e PIN confirmados, sem exigir capacidade completa. Reservas ativas ainda pendentes precisam ser resolvidas antes de sair; novas reservas bloqueadas após saída. Aplica migration-5.10.sql ao projeto existente. Sem exclusão de registros ou cobrança. Testes reais pendentes.

## 5.11 beta — seleção de localidades e embarque simplificado
Listas de localidades em origem/destino de anúncio, filtro de lotação e corrida particular, principais localidades primeiro. Motorista confirma embarque diretamente, sem PIN; mantém aprovação, vínculo ao pedido e confirmação de valor. Códigos históricos preservados e novos códigos não gerados. A confirmação unilateral reduz a proteção contra embarque indevido; conferir placa e motorista. Aplicar migration-5.11.sql ao banco existente. Atualizar aplicativos antigos antes de novos embarques. Sem exclusão de dados.

## 5.12 beta — localidades de lotação
Origem e destino de novos anúncios e filtros de lotação limitados a Macapá, Santana, Mazagão, Anauerapucu e Mazagão Velho. Corrida particular mantém lista ampla anterior. Registros antigos preservados, sem migração de banco. Atualização de cache.

## 5.13 beta — nome do motorista no anúncio
Campo de nome editável, preenchido inicialmente pelo perfil, validação de nome e exibição explícita no cartão e mensagem compartilhada. Sem alteração de cadastro, autenticação ou banco. Compartilhamento mantém o seletor nativo existente.

## 5.14 beta — autorização administrativa obrigatória
Motoristas e motoboys aguardam aprovação para ficar online, anunciar viagens/encomendas, aceitar pedidos e executar ações de motorista. Permissões conferidas no servidor e na interface. Aprovação e revogação exclusivas da administração; dados existentes preservados. Aplicar migration-5.14.sql. Modo demonstração não opera na rede.

## 5.15 beta — link direto de lotação
Compartilhamentos incluem ?lotacao=ID. O link abre somente a viagem correspondente depois de login e cadastro, preservando a intenção por até 24 horas no mesmo navegador; não reserva automaticamente. Viagens indisponíveis, iniciadas ou lotadas não oferecem reserva. Sem mudanças no banco. Login em outro navegador pode exigir reabrir o link original. Validar em Android/iOS e WhatsApp antes do lançamento.


## 5.16 beta — comissão percentual
Comissão inicial de 7% sobre o valor total da reserva de passageiros (todos os lugares reservados) ou corrida fechada/urbana. O motorista informa o total do serviço; o valor líquido previsto desconta a comissão, sem cobrança real na beta. Encomendas permanecem sem taxa. O percentual é editável pelo administrador em Financeiro e é registrado ao confirmar o preço; não altera históricos. Novos registros são dispensados (waived), não cobrados. A migração foi aplicada ao banco do projeto; cálculos de R$ 20 e R$ 200 verificados. Antes da operação comercial, validar fluxo real entre contas, pagamentos e consentimento; não cobrar registros beta. Projetos existentes: migration-5.16.sql; projetos novos: schema.sql completo.

## 5.23 beta — mapa e GPS de viagem
Leaflet 1.9.4 / OpenStreetMap e Edge Function live-trip-route usando ORS_API_KEY existente. GPS opt-in em primeiro plano, escopo por corrida/lotação, atualização a cada 5 s, posição expira após 90 s. RLS restringe participantes, trigger elimina posição ao terminar. Endereços não localizados não recebem ETA; centro de cidade aproximado sinalizado. Ordenação por proximidade, não otimização viária global. Google Maps permanece. Sem cobrança. Testar em aparelhos reais.

## 5.24 beta — GPS em navegação e fila de corridas
Ao iniciar a lotação ou embarcar em corrida particular/urbana, abre o mapa com acompanhamento do GPS. O motorista pode alternar visão geral e seguir GPS. Lotação em andamento recebe pedidos até a capacidade original (vagas consumidas por viagens concluídas não são reabertas), enquanto houver passageiro aceito/embarcado e a data da rota for a atual. Pedidos de outras corridas podem ser aceitos para depois sem interromper o GPS atual. Novos pedidos no mapa e push existentes. Não há reserva automática nem cobrança. Testar em aparelhos reais.

## 5.25 beta — revisão de usabilidade
Mapa apresenta destino e valor, permite negociar/confirmar tarifa, volta ao mapa após cotação. Primeiro aceite abre mapa e solicita consentimento de GPS quando não há outro atendimento. Avisos no app aberto, atalho para ativar/testar push no painel do motorista; push depende de inscrição real do aparelho. Pedidos abertos de rota encerrada exibem orientação para cancelar. Sem mudanças em preços, cadastros ou banco.

## 5.26 beta — carro e moto
Cadastro com tipo de veículo explícito, motoristas antigos confirmam em Conta. Passageiro escolhe carro/moto nas corridas particulares e urbanas. Moto apenas um passageiro e sem lotação. Mazagão: mínimo moto R$7, carro R$11, regra por km existente preservada. Corrida particular a combinar. Backend filtra aceites, push e cotação por veículo; dados existentes mantidos. Sem cobrança automática.

## 5.27 beta — revisão geral
Repetição de corrida preserva veículo e destino, lotações sem carro confirmado não aceitam reservas, proteção contra alteração de veículo/perfil com atendimento ativo, exclusão de rotas com pedidos bloqueada, aceite exige motorista online no servidor. Valores e dados existentes preservados. Testes de lógica, sem teste físico de GPS/push.

## 5.28 beta — identidade BIVAI
Marca definitiva BIVAI, slogan Chamou, chegou!, nova paleta, ícones PNG 192/512 e SVG, login, abertura, painel administrativo, compartilhamento, avisos e material promocional. Endereço HTTPS, OAuth, escopo PWA, chave local e protocolo de compartilhamento permanecem compatíveis. Sem alteração de dados, preços ou integrações. Ícones antigos podem permanecer no launcher até atualização pelo sistema ou reinstalação do atalho.

## 5.29 beta — navegação em tela cheia e conexão instável
Mapa ocupa a janela inteira com painel inferior retrátil. GPS local permanece ativo durante queda de rede; última rota da etapa atual permanece no motorista e estimativas são sinalizadas como antigas. Passageiro não recebe posição sem rede. Requisições têm limite de espera e reconexão automática; sem gravações offline ou repetição automática de ações financeiras. Cache do shell e dependências, sem cache de dados privados ou mapas externos. Ícone antigo do launcher pode exigir reinstalar pelo Chrome sem limpar dados. Testar em celulares reais e perda de conexão.
