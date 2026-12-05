"use client";

import { useCallback, useEffect, useState } from "react";
import { Contract, formatUnits, isAddress, parseUnits } from "ethers";
import { useWallet } from "@/hooks/useWallet";
import { explainFxError, type TransferExplanation } from "@/lib/transferErrors";

const MARKET_ADDRESS = process.env.NEXT_PUBLIC_FX_MARKET_ADDRESS;
const CURRENCY_ADDRESSES = [
  process.env.NEXT_PUBLIC_EURO_TOKEN_ADDRESS,
  process.env.NEXT_PUBLIC_POUND_TOKEN_ADDRESS,
  process.env.NEXT_PUBLIC_DOLLAR_TOKEN_ADDRESS,
];
const CURRENCIES = ["EUR", "GBP", "USD"] as const;
const CURRENCY_SYMBOLS = ["TEUR", "TGBP", "TUSD"] as const;

const MARKET_ABI = [
  "function nextOfferId() view returns (uint256)",
  "function nextProposalId() view returns (uint256)",
  "function offers(uint256) view returns (address seller, uint8 sellCurrency, uint256 amount, uint256 maturesAt, uint256 expiresAt, uint8 status)",
  "function proposals(uint256) view returns (uint256 offerId, address buyer, uint8 quoteCurrency, uint256 quoteAmount, uint8 status)",
  "function screenRate(uint8 sellCurrency, uint8 quoteCurrency) view returns (uint256)",
  "function quoteOffer(uint256 offerId, uint8 quoteCurrency, uint256 quoteAmount) view returns (tuple(uint256 screenValue, uint256 spread, uint256 earlyExitPenalty, uint256 sellerProceeds))",
  "function quoteOffer(uint256 offerId, uint8 quoteCurrency, uint256 quoteAmount) view returns (tuple(uint256 screenValue, uint256 spread, uint256 earlyExitPenalty, uint256 sellerProceeds))",
  "function createOffer(uint8 sellCurrency, uint256 amount, uint256 maturesAt, uint256 expiresAt) returns (uint256)",
  "function propose(uint256 offerId, uint8 quoteCurrency, uint256 quoteAmount) returns (uint256)",
  "function acceptProposal(uint256 offerId, uint256 proposalId)",
  "function cancelOffer(uint256 offerId)",
  "function expireOffer(uint256 offerId)",
  "function cancelProposal(uint256 proposalId)",
];
const CURRENCY_ABI = [
  "function approve(address spender, uint256 amount) returns (bool)",
  "function allowance(address owner, address spender) view returns (uint256)",
];

interface MarketOffer {
  id: number;
  seller: string;
  sellCurrency: number;
  amount: bigint;
  maturesAt: bigint;
  expiresAt: bigint;
  status: number;
}

interface MarketProposal {
  id: number;
  offerId: number;
  buyer: string;
  quoteCurrency: number;
  quoteAmount: bigint;
  status: number;
}

interface OfferQuote {
  screenValue: bigint;
  spread: bigint;
  earlyExitPenalty: bigint;
  sellerProceeds: bigint;
}

interface OfferQuote {
  screenValue: bigint;
  spread: bigint;
  earlyExitPenalty: bigint;
  sellerProceeds: bigint;
}

function formatDate(timestamp: bigint): string {
  if (timestamp === BigInt(0)) return "Sem prazo de saída antecipada";
  return new Date(Number(timestamp) * 1000).toLocaleString("pt-BR");
}

function shortenedAddress(address: string): string {
  return `${address.slice(0, 6)}…${address.slice(-4)}`;
}

/** Lets approved wallets publish FX offers, propose prices, and settle accepted bids. */
export function FxMarketPanel() {
  const { account, isConnected, isCorrectNetwork, connect, switchToSepolia, getProvider, error: walletError } = useWallet();
  const [offers, setOffers] = useState<MarketOffer[]>([]);
  const [proposals, setProposals] = useState<MarketProposal[]>([]);
  const [screenRates, setScreenRates] = useState<Record<string, bigint>>({});
  const [blockTimestamp, setBlockTimestamp] = useState(BigInt(0));
  const [sellCurrency, setSellCurrency] = useState(0);
  const [sellAmount, setSellAmount] = useState("");
  const [maturesAt, setMaturesAt] = useState("");
  const [expiresAt, setExpiresAt] = useState("");
  const [proposalAmounts, setProposalAmounts] = useState<Record<number, string>>({});
  const [proposalCurrencies, setProposalCurrencies] = useState<Record<number, number>>({});
  const [quotePreviews, setQuotePreviews] = useState<Record<number, OfferQuote>>({});
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState("");
  const [explanation, setExplanation] = useState<TransferExplanation | null>(null);
  const [lastHash, setLastHash] = useState<string | null>(null);

  const addressesConfigured = Boolean(
    MARKET_ADDRESS && isAddress(MARKET_ADDRESS) &&
    CURRENCY_ADDRESSES.every((address) => address && isAddress(address)),
  );

  const loadMarket = useCallback(async () => {
    if (!addressesConfigured || !isConnected || !isCorrectNetwork) return;

    const market = new Contract(MARKET_ADDRESS!, MARKET_ABI, getProvider());
    const [nextOfferId, nextProposalId] = await Promise.all([
      market.nextOfferId() as Promise<bigint>,
      market.nextProposalId() as Promise<bigint>,
    ]);

    // Bound the read to recent IDs so a growing on-chain history stays manageable.
    const firstOfferId = nextOfferId > BigInt(51) ? nextOfferId - BigInt(50) : BigInt(1);
    const firstProposalId = nextProposalId > BigInt(101) ? nextProposalId - BigInt(100) : BigInt(1);
    const offerIds: bigint[] = [];
    const proposalIds: bigint[] = [];
    for (let id = firstOfferId; id < nextOfferId; id += BigInt(1)) offerIds.push(id);
    for (let id = firstProposalId; id < nextProposalId; id += BigInt(1)) proposalIds.push(id);

    const [loadedOffers, loadedProposals] = await Promise.all([
      Promise.all(offerIds.map(async (id) => {
        const row = await market.offers(id);
        return {
          id: Number(id),
          seller: row.seller as string,
          sellCurrency: Number(row.sellCurrency),
          amount: row.amount as bigint,
          maturesAt: row.maturesAt as bigint,
          expiresAt: row.expiresAt as bigint,
          status: Number(row.status),
        };
      })),
      Promise.all(proposalIds.map(async (id) => {
        const row = await market.proposals(id);
        return {
          id: Number(id),
          offerId: Number(row.offerId),
          buyer: row.buyer as string,
          quoteCurrency: Number(row.quoteCurrency),
          quoteAmount: row.quoteAmount as bigint,
          status: Number(row.status),
        };
      })),
    ]);

    const pairs = new Set<string>();
    for (const offer of loadedOffers) {
      for (let currency = 0; currency < CURRENCIES.length; currency += 1) {
        if (currency !== offer.sellCurrency) pairs.add(`${offer.sellCurrency}:${currency}`);
      }
    }
    const rates = await Promise.all(Array.from(pairs).map(async (pair) => {
      const [sell, quote] = pair.split(":").map(Number);
      const rate = await market.screenRate(sell, quote) as bigint;
      return [pair, rate] as const;
    }));
    const latestBlock = await getProvider().getBlock("latest");

    setOffers(loadedOffers.reverse());
    setProposals(loadedProposals.reverse());
    setScreenRates(Object.fromEntries(rates));
    if (latestBlock) setBlockTimestamp(BigInt(latestBlock.timestamp));
  }, [addressesConfigured, getProvider, isConnected, isCorrectNetwork]);

  useEffect(() => {
    const timer = window.setTimeout(() => {
      void loadMarket().catch((error: unknown) => setExplanation(explainFxError(error)));
    }, 0);

    return () => window.clearTimeout(timer);
  }, [loadMarket]);

  async function ensureAllowance(
    signer: Awaited<ReturnType<ReturnType<typeof getProvider>["getSigner"]>>,
    currency: number,
    amount: bigint,
  ) {
    const address = CURRENCY_ADDRESSES[currency];
    if (!address || !MARKET_ADDRESS) throw new Error("Endereço do token não configurado.");

    const token = new Contract(address, CURRENCY_ABI, signer);
    const allowance = await token.allowance(account, MARKET_ADDRESS) as bigint;
    if (allowance < amount) {
      setNotice(`Confirme na carteira a permissão de movimentação de ${CURRENCY_SYMBOLS[currency]}.`);
      const approval = await token.approve(MARKET_ADDRESS, amount);
      setLastHash(approval.hash as string);
      await approval.wait();
    }
  }

  async function perform(action: (market: Contract, signer: Awaited<ReturnType<ReturnType<typeof getProvider>["getSigner"]>>) => Promise<void>) {
    setExplanation(null);
    setNotice("");
    setLastHash(null);

    if (!isConnected) {
      await connect();
      return;
    }
    if (!isCorrectNetwork) {
      await switchToSepolia();
      return;
    }
    if (!addressesConfigured || !MARKET_ADDRESS) {
      setExplanation({
        title: "Contratos de câmbio ainda não configurados",
        reason: "Os endereços dos contratos do mercado e das moedas não estão definidos para a Sepolia.",
        action: "Configure NEXT_PUBLIC_FX_MARKET_ADDRESS e os três endereços de tokens no frontend/.env.local.",
      });
      return;
    }

    setBusy(true);
    try {
      const signer = await getProvider().getSigner();
      const market = new Contract(MARKET_ADDRESS, MARKET_ABI, signer);
      await action(market, signer);
      await loadMarket();
    } catch (error) {
      setExplanation(explainFxError(error));
    } finally {
      setBusy(false);
      setNotice("");
    }
  }

  async function submitOffer(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!/^\d+(\.\d{1,6})?$/.test(sellAmount) || !expiresAt) {
      setExplanation({
        title: "Confira os dados da oferta",
        reason: "Informe uma quantidade positiva de até seis casas decimais e o prazo da oferta.",
        action: "Revise os campos antes de publicar.",
      });
      return;
    }

    const amount = parseUnits(sellAmount, 6);
    const maturity = maturesAt ? BigInt(Math.floor(new Date(maturesAt).getTime() / 1000)) : BigInt(0);
    const expiration = BigInt(Math.floor(new Date(expiresAt).getTime() / 1000));
    await perform(async (market, signer) => {
      await ensureAllowance(signer, sellCurrency, amount);
      const transaction = await market.createOffer(sellCurrency, amount, maturity, expiration);
      setLastHash(transaction.hash as string);
      await transaction.wait();
    });
  }

  async function submitProposal(offer: MarketOffer) {
    const quoteCurrency = proposalCurrencies[offer.id] ?? ((offer.sellCurrency + 1) % CURRENCIES.length);
    const amountText = proposalAmounts[offer.id] ?? "";
    if (!/^\d+(\.\d{1,6})?$/.test(amountText)) {
      setExplanation({
        title: "Confira o valor da proposta",
        reason: "Informe um valor positivo com até seis casas decimais.",
        action: "Revise o preço oferecido.",
      });
      return;
    }

    const amount = parseUnits(amountText, 6);
    await perform(async (market, signer) => {
      await ensureAllowance(signer, quoteCurrency, amount);
      const transaction = await market.propose(offer.id, quoteCurrency, amount);
      setLastHash(transaction.hash as string);
      await transaction.wait();
    });
  }

  async function previewProposal(offer: MarketOffer) {
    const quoteCurrency = proposalCurrencies[offer.id] ?? ((offer.sellCurrency + 1) % CURRENCIES.length);
    const amountText = proposalAmounts[offer.id] ?? "";
    if (!/^\d+(\.\d{1,6})?$/.test(amountText) || !MARKET_ADDRESS || !addressesConfigured) {
      setExplanation({
        title: "Informe uma proposta válida",
        reason: "A simulação precisa de uma quantidade e dos contratos FX configurados.",
        action: "Preencha o preço e tente simular novamente.",
      });
      return;
    }

    try {
      const market = new Contract(MARKET_ADDRESS, MARKET_ABI, getProvider());
      const quote = await market.quoteOffer(offer.id, quoteCurrency, parseUnits(amountText, 6));
      setQuotePreviews((current) => ({
        ...current,
        [offer.id]: {
          screenValue: quote.screenValue as bigint,
          spread: quote.spread as bigint,
          earlyExitPenalty: quote.earlyExitPenalty as bigint,
          sellerProceeds: quote.sellerProceeds as bigint,
        },
      }));
      setExplanation(null);
    } catch (error) {
      setExplanation(explainFxError(error));
    }
  }

  const statusLabel = ["Ativa", "Concluída", "Cancelada", "Expirada"];
  const proposalStatusLabel = ["Pendente", "Aceita", "Cancelada"];

  return (
    <section id="market" className="scroll-mt-8 rounded-2xl border border-white/[0.07] bg-[#101820] p-5 md:p-7">
      <div className="mb-6 flex flex-col justify-between gap-3 sm:flex-row sm:items-start">
        <div>
          <p className="mb-2 text-xs font-semibold uppercase tracking-wider text-emerald-300">Mercado secundário · FX</p>
          <h3 className="text-xl font-semibold">Troque moedas tokenizadas</h3>
          <p className="mt-2 max-w-3xl text-sm leading-6 text-slate-400">
            Publique uma oferta de EUR, GBP ou USD, receba propostas em outra moeda e aceite o preço que preferir. O contrato confere as aprovações e recalcula as tarifas na liquidação.
          </p>
        </div>
        <button
          type="button"
          onClick={() => void (!isConnected ? connect() : !isCorrectNetwork ? switchToSepolia() : loadMarket())}
          disabled={busy}
          className="rounded-xl border border-white/[0.1] px-4 py-2.5 text-sm text-slate-200 hover:bg-white/[0.04] disabled:opacity-60"
        >
          {!isConnected ? "Conectar carteira" : !isCorrectNetwork ? "Conectar à Sepolia" : "Atualizar ofertas"}
        </button>
      </div>

      <form onSubmit={(event) => void submitOffer(event)} className="mb-7 grid gap-4 rounded-xl border border-white/[0.07] bg-[#0b1219] p-4 md:grid-cols-2 xl:grid-cols-5">
        <label className="text-sm text-slate-300">
          Moeda oferecida
          <select value={sellCurrency} onChange={(event) => setSellCurrency(Number(event.target.value))} className="mt-2 w-full rounded-lg border border-white/[0.1] bg-[#101820] px-3 py-2.5 text-white">
            {CURRENCIES.map((currency, index) => <option key={currency} value={index}>{currency}</option>)}
          </select>
        </label>
        <label className="text-sm text-slate-300">
          Quantidade
          <input value={sellAmount} onChange={(event) => setSellAmount(event.target.value)} placeholder="30.00" inputMode="decimal" className="mt-2 w-full rounded-lg border border-white/[0.1] bg-[#101820] px-3 py-2.5 text-white" />
        </label>
        <label className="text-sm text-slate-300">
          Vencimento (opcional)
          <input type="datetime-local" value={maturesAt} onChange={(event) => setMaturesAt(event.target.value)} className="mt-2 w-full rounded-lg border border-white/[0.1] bg-[#101820] px-3 py-2.5 text-white" />
        </label>
        <label className="text-sm text-slate-300">
          Expiração da oferta
          <input type="datetime-local" required value={expiresAt} onChange={(event) => setExpiresAt(event.target.value)} className="mt-2 w-full rounded-lg border border-white/[0.1] bg-[#101820] px-3 py-2.5 text-white" />
        </label>
        <button type="submit" disabled={busy} className="self-end rounded-lg bg-emerald-400 px-4 py-2.5 text-sm font-semibold text-[#07110d] hover:bg-emerald-300 disabled:opacity-60">
          Publicar oferta
        </button>
      </form>

      {notice && <p className="mb-4 text-sm text-amber-200" role="status">{notice}</p>}
      {walletError && <p className="mb-4 text-sm text-red-300" role="status">{walletError}</p>}
      {explanation && (
        <div className="mb-5 rounded-xl border border-amber-400/20 bg-amber-400/[0.06] p-4" role="status">
          <h4 className="font-semibold text-amber-200">{explanation.title}</h4>
          <p className="mt-2 text-sm leading-6 text-slate-300">{explanation.reason}</p>
          <p className="mt-2 text-sm leading-6 text-emerald-200">Próximo passo: {explanation.action}</p>
        </div>
      )}
      {lastHash && (
        <p className="mb-5 text-sm text-emerald-200" role="status">
          Transação enviada. <a className="underline" href={`https://sepolia.etherscan.io/tx/${lastHash}`} target="_blank" rel="noreferrer">Ver no Etherscan</a>
        </p>
      )}

      {!addressesConfigured ? (
        <p className="rounded-xl border border-white/[0.07] p-4 text-sm text-slate-400">
          Configure os endereços dos quatro contratos FX no `frontend/.env.local` para carregar ofertas da Sepolia.
        </p>
      ) : !isConnected ? (
        <p className="rounded-xl border border-white/[0.07] p-4 text-sm text-slate-400">
          Conecte uma carteira aprovada na Sepolia para ver as ofertas e propostas do contrato.
        </p>
      ) : offers.length === 0 ? (
        <p className="rounded-xl border border-white/[0.07] p-4 text-sm text-slate-400">Ainda não há ofertas registradas no contrato.</p>
      ) : (
        <div className="space-y-4">
          {offers.map((offer) => {
            const offerProposals = proposals.filter((proposal) => proposal.offerId === offer.id);
            const isSeller = account?.toLowerCase() === offer.seller.toLowerCase();
            const selectedCurrency = proposalCurrencies[offer.id] ?? ((offer.sellCurrency + 1) % CURRENCIES.length);
            const isExpired = offer.status === 0 && blockTimestamp >= offer.expiresAt;
            const canPropose = offer.status === 0 && !isExpired && !isSeller;
            const rate = screenRates[`${offer.sellCurrency}:${selectedCurrency}`] ?? BigInt(0);
            const screenValue = offer.amount * rate / BigInt("1000000000000000000");

            return (
              <article key={offer.id} className="rounded-xl border border-white/[0.07] bg-[#0b1219] p-4 md:p-5">
                <div className="flex flex-col justify-between gap-3 md:flex-row md:items-start">
                  <div>
                    <p className="font-semibold">Oferta #{offer.id} · {formatUnits(offer.amount, 6)} {CURRENCY_SYMBOLS[offer.sellCurrency]}</p>
                    <p className="mt-1 text-xs text-slate-400">Vendedor {shortenedAddress(offer.seller)} · Status: {isExpired ? "Expirada · aguardando liberação" : statusLabel[offer.status]}</p>
                    <p className="mt-1 text-xs text-slate-500">Prazo: {formatDate(offer.maturesAt)} · Expira: {formatDate(offer.expiresAt)}</p>
                  </div>
                  {isSeller && offer.status === 0 && (
                    <button type="button" disabled={busy} onClick={() => void perform(async (market) => { const transaction = await market.cancelOffer(offer.id); setLastHash(transaction.hash as string); await transaction.wait(); })} className="rounded-lg border border-white/[0.1] px-3 py-2 text-xs text-slate-300 hover:bg-white/[0.04] disabled:opacity-60">
                      Cancelar oferta
                    </button>
                  )}
                  {isExpired && (
                    <button type="button" disabled={busy} onClick={() => void perform(async (market) => { const transaction = await market.expireOffer(offer.id); setLastHash(transaction.hash as string); await transaction.wait(); })} className="rounded-lg border border-white/[0.1] px-3 py-2 text-xs text-slate-300 hover:bg-white/[0.04] disabled:opacity-60">
                      Liberar oferta expirada
                    </button>
                  )}
                </div>

                {canPropose && (
                  <div className="mt-4 grid gap-3 border-t border-white/[0.07] pt-4 md:grid-cols-[1fr_1fr_auto_auto] md:items-end">
                    <label className="text-xs text-slate-400">
                      Pagar em
                      <select value={selectedCurrency} onChange={(event) => { setProposalCurrencies((current) => ({ ...current, [offer.id]: Number(event.target.value) })); setQuotePreviews((current) => { const next = { ...current }; delete next[offer.id]; return next; }); }} className="mt-1.5 w-full rounded-lg border border-white/[0.1] bg-[#101820] px-3 py-2 text-sm text-white">
                        {CURRENCIES.map((currency, index) => index !== offer.sellCurrency && <option key={currency} value={index}>{currency}</option>)}
                      </select>
                    </label>
                    <label className="text-xs text-slate-400">
                      Sua proposta
                      <input value={proposalAmounts[offer.id] ?? ""} onChange={(event) => { setProposalAmounts((current) => ({ ...current, [offer.id]: event.target.value })); setQuotePreviews((current) => { const next = { ...current }; delete next[offer.id]; return next; }); }} placeholder={`Valor em ${CURRENCIES[selectedCurrency]}`} inputMode="decimal" className="mt-1.5 w-full rounded-lg border border-white/[0.1] bg-[#101820] px-3 py-2 text-sm text-white" />
                    </label>
                    <p className="text-xs leading-5 text-slate-500 md:col-span-4">
                      {rate > BigInt(0)
                        ? `Cotação de tela: ${formatUnits(screenValue, 6)} ${CURRENCIES[selectedCurrency]}. A proposta precisa ficar abaixo desse valor.`
                        : "Cotação de tela ainda não configurada para esse par."}
                    </p>
                    <button type="button" disabled={busy} onClick={() => void previewProposal(offer)} className="rounded-lg border border-white/[0.1] px-3 py-2 text-xs text-slate-300 hover:bg-white/[0.04] disabled:opacity-60">Simular preço</button>
                    <button type="button" disabled={busy} onClick={() => void submitProposal(offer)} className="rounded-lg bg-white/[0.08] px-4 py-2 text-sm text-white hover:bg-white/[0.12] disabled:opacity-60">Enviar proposta</button>
                    {quotePreviews[offer.id] && (
                      <p className="text-xs leading-5 text-slate-400 md:col-span-4">
                        Cotação de tela: {formatUnits(quotePreviews[offer.id].screenValue, 6)} {CURRENCIES[selectedCurrency]} · Spread: {formatUnits(quotePreviews[offer.id].spread, 6)} · Penalidade antecipada: {formatUnits(quotePreviews[offer.id].earlyExitPenalty, 6)} · Vendedor recebe: {formatUnits(quotePreviews[offer.id].sellerProceeds, 6)} {CURRENCIES[selectedCurrency]}
                      </p>
                    )}
                  </div>
                )}

                {offerProposals.length > 0 && (
                  <div className="mt-4 space-y-2 border-t border-white/[0.07] pt-4">
                    <h4 className="text-xs font-semibold uppercase tracking-wide text-slate-500">Propostas</h4>
                    {offerProposals.map((proposal) => {
                      const isBuyer = account?.toLowerCase() === proposal.buyer.toLowerCase();
                      return (
                        <div key={proposal.id} className="flex flex-col justify-between gap-2 rounded-lg bg-white/[0.03] p-3 text-sm sm:flex-row sm:items-center">
                          <p>
                            #{proposal.id} · {formatUnits(proposal.quoteAmount, 6)} {CURRENCY_SYMBOLS[proposal.quoteCurrency]} · {shortenedAddress(proposal.buyer)} · {proposalStatusLabel[proposal.status]}
                          </p>
                          <div className="flex gap-2">
                            {isSeller && offer.status === 0 && proposal.status === 0 && (
                              <button type="button" disabled={busy} onClick={() => void perform(async (market) => { const transaction = await market.acceptProposal(offer.id, proposal.id); setLastHash(transaction.hash as string); await transaction.wait(); })} className="rounded-lg bg-emerald-400 px-3 py-1.5 text-xs font-semibold text-[#07110d] hover:bg-emerald-300 disabled:opacity-60">Aceitar</button>
                            )}
                            {isBuyer && proposal.status === 0 && (
                              <button type="button" disabled={busy} onClick={() => void perform(async (market) => { const transaction = await market.cancelProposal(proposal.id); setLastHash(transaction.hash as string); await transaction.wait(); })} className="rounded-lg border border-white/[0.1] px-3 py-1.5 text-xs text-slate-300 hover:bg-white/[0.04] disabled:opacity-60">Retirar proposta</button>
                            )}
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
