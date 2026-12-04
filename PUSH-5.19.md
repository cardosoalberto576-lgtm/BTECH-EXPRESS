# Web Push 5.19 beta
- Ativação voluntária por aparelho na aba Conta; teste por fila; cancelamento no logout.
- Servidor autentica usuários e despachante separadamente, chaves VAPID no Vault, fila com retentativas, dados de dispositivos restritos ao serviço.
- Motoristas aprovados e online recebem pedidos; lotação apenas motorista da rota, corrida urbana para perfil de Mazagão. Passageiro recebe alterações da viagem. Sem nomes ou endereços no aviso.
- Compatibilidade e entrega real devem ser testadas em aparelhos Android e iPhone (app instalado na tela de início, iOS 16.4+). Não garante entrega se sistema bloquear notificações.
- Google Maps: configure GOOGLE_MAPS_API_KEY nas Edge Function secrets, com Geocoding API e Routes API habilitadas. Cobrança do Google depende do uso; não publicar chave no GitHub.
