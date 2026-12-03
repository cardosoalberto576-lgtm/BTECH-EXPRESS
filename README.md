# BTECH Express 2.0 — piloto
Central de fornecedores, entregas por motoboys e lotações e redirecionamento ao Uber Envios. Não há catálogo nem entrega pelo fornecedor.

## Publicação
1. Settings > Pages > Deploy from a branch > main / (root).
2. Crie um projeto separado no Supabase e execute schema.sql no SQL Editor.
3. Preencha config.js apenas com Project URL e Publishable key (ou anon pública). Nunca use service_role, sb_secret ou senhas.
4. Configure a URL HTTPS publicada em Authentication > URL Configuration.
5. Crie sua conta no aplicativo e autorize-a como administrador com o comando comentado no fim de schema.sql.
6. Teste com contas separadas antes de divulgar. No Android, use Instalar aplicativo no navegador, quando disponível.

## Limitações
Sem nuvem configurada, o modo de demonstração grava apenas no navegador. Os fornecedores de exemplo são fictícios. Banco e autenticação ainda não testados em projeto real. A aprovação documental de motoristas, moderação, recuperação de senha pela interface, notificações push e rastreamento GPS não estão implementados. Motoristas autenticados podem ver corridas abertas e contatos comerciais; não inclua dados de clientes. Valide permissões, concorrência, privacidade e segurança antes do lançamento. As transações financeiras são externas. Uber Envios abre externamente, sem cotação, contratação ou rastreamento automáticos. Confira a disponibilidade local e regras de transporte, especialmente baterias danificadas. Não use corrida de passageiros para encomendas. Sem integração comercial oficial com Uber.
