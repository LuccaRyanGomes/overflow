# Overflow · interface

Interface de demonstração para transferências de ativos regulados e ofertas de câmbio entre carteiras aprovadas. O painel explicativo usa cenários locais; os formulários de transferência e câmbio chamam contratos na Sepolia.

## Executar localmente

```bash
npm install
npm run dev
```

Abra <http://localhost:3000>. Para verificar a qualidade estática do código, execute `npm run lint`.

## Endereços dos contratos

Copie `.env.example` para `.env.local`, preencha os endereços implantados na Sepolia e reinicie o servidor de desenvolvimento:

```text
NEXT_PUBLIC_REGULATED_TOKEN_ADDRESS=
NEXT_PUBLIC_FX_MARKET_ADDRESS=
NEXT_PUBLIC_EURO_TOKEN_ADDRESS=
NEXT_PUBLIC_POUND_TOKEN_ADDRESS=
NEXT_PUBLIC_DOLLAR_TOKEN_ADDRESS=
```

O painel FX lê as ofertas e propostas recentes diretamente do contrato. Para publicar uma oferta ou proposta, a carteira conectada precisa aprovar o mercado para movimentar a quantidade correspondente. O vendedor aceita uma proposta; a liquidação volta a verificar as regras no contrato.

Sem endereços configurados, as telas on-chain mostram que a conexão não está pronta. Os cenários da área de demonstração são dados fictícios e não enviam transações.
