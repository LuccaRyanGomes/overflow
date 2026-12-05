"use client";

import { useState } from "react";
import { Contract, isAddress } from "ethers";
import { useWallet } from "@/hooks/useWallet";
import { explainTransferError, type TransferExplanation } from "@/lib/transferErrors";

const TOKEN_ADDRESS = process.env.NEXT_PUBLIC_REGULATED_TOKEN_ADDRESS;
const TOKEN_ABI = [
  "function transfer(address to, uint256 amount) returns (bool)",
  "function getLotCount(address wallet) view returns (uint256)",
  "function getLot(address wallet, uint256 index) view returns (uint256 amount, uint256 unlockAt)",
  "function unlockedBalanceOf(address wallet) view returns (uint256)",
  "function reservedBalance(address wallet) view returns (uint256)",
];

/** Shows a real wallet transfer and explains custom compliance errors. */
export function OnchainTransferPanel() {
  const wallet = useWallet();
  const [recipient, setRecipient] = useState("");
  const [amount, setAmount] = useState("");
  const [busy, setBusy] = useState(false);
  const [hash, setHash] = useState<string | null>(null);
  const [explanation, setExplanation] = useState<TransferExplanation | null>(null);

  async function daysUntilEnoughTokens(
    token: Contract,
    owner: string,
    requestedAmount: bigint,
  ): Promise<number | null> {
    // Add the next vesting lots until they cover the amount currently missing.
    const provider = wallet.getProvider();
    const block = await provider.getBlock("latest");
    if (!block) return null;

    const [unlocked, reserved, lotCount] = await Promise.all([
      token.unlockedBalanceOf(owner) as Promise<bigint>,
      token.reservedBalance(owner) as Promise<bigint>,
      token.getLotCount(owner) as Promise<bigint>,
    ]);

    const availableNow = unlocked > reserved ? unlocked - reserved : BigInt(0);
    let stillNeeded = requestedAmount > availableNow
      ? requestedAmount - availableNow
      : BigInt(0);

    if (stillNeeded === BigInt(0)) return 0;

    const futureLots: Array<{ amount: bigint; unlockAt: bigint }> = [];
    for (let index = BigInt(0); index < lotCount; index += BigInt(1)) {
      const [lotAmount, unlockAt] = await token.getLot(owner, index) as [bigint, bigint];
      if (lotAmount > BigInt(0) && unlockAt > BigInt(block.timestamp)) {
        futureLots.push({ amount: lotAmount, unlockAt });
      }
    }

    futureLots.sort((left, right) => Number(left.unlockAt - right.unlockAt));
    for (const lot of futureLots) {
      stillNeeded -= lot.amount;
      if (stillNeeded <= BigInt(0)) {
        const seconds = Number(lot.unlockAt) - block.timestamp;
        return Math.ceil(seconds / 86_400);
      }
    }

    return null;
  }

  async function sendTransfer() {
    setExplanation(null);
    setHash(null);

    if (!wallet.isConnected || !wallet.account) {
      await wallet.connect();
      return;
    }

    if (!wallet.isCorrectNetwork) {
      await wallet.switchToSepolia();
      return;
    }

    if (!TOKEN_ADDRESS || !isAddress(TOKEN_ADDRESS)) {
      setExplanation({
        title: "Contrato ainda não configurado",
        reason: "O endereço do token da rede Sepolia não está definido neste ambiente.",
        action: "Configure NEXT_PUBLIC_REGULATED_TOKEN_ADDRESS com o endereço implantado e reinicie a aplicação.",
      });
      return;
    }

    if (!isAddress(recipient) || !/^\d+$/.test(amount) || BigInt(amount) <= BigInt(0)) {
      setExplanation({
        title: "Confira os dados da transferência",
        reason: "Informe um endereço Ethereum válido e uma quantidade inteira maior que zero.",
        action: "Revise os campos e tente novamente.",
      });
      return;
    }

    setBusy(true);
    try {
      const provider = wallet.getProvider();
      const signer = await provider.getSigner();
      const token = new Contract(TOKEN_ADDRESS, TOKEN_ABI, signer);
      const transaction = await token.transfer(recipient, BigInt(amount));
      setHash(transaction.hash as string);
      await transaction.wait();
    } catch (error) {
      const message = explainTransferError(error);

      if (
        message.title === "Tokens ainda em carência" &&
        wallet.account && TOKEN_ADDRESS
      ) {
        try {
          const token = new Contract(TOKEN_ADDRESS, TOKEN_ABI, wallet.getProvider());
          const days = await daysUntilEnoughTokens(token, wallet.account, BigInt(amount));
          if (days !== null && days > 0) {
            message.action = `Faltam aproximadamente ${days} ${days === 1 ? "dia" : "dias"} para liberar saldo suficiente. Você também pode reduzir a quantidade.`;
          }
        } catch {
          // Keep the general guidance if the wallet cannot read the token lots.
        }
      }

      setExplanation(message);
    } finally {
      setBusy(false);
    }
  }

  const buttonLabel = !wallet.isConnected
    ? "Conectar carteira"
    : !wallet.isCorrectNetwork
      ? "Trocar para Sepolia"
      : busy
        ? "Enviando transferência…"
        : "Transferir OVQ";

  return (
    <section className="rounded-2xl border border-white/[0.07] bg-[#101820] p-5 md:p-7">
      <div className="mb-5">
        <p className="mb-2 text-xs font-semibold uppercase tracking-wider text-emerald-300">
          Transferência on-chain
        </p>
        <h3 className="text-xl font-semibold">Enviar tokens para outra carteira</h3>
        <p className="mt-2 text-sm leading-6 text-slate-400">
          A operação é validada pelo contrato na Sepolia. Se uma regra bloquear a transferência, mostramos o motivo e o próximo passo.
        </p>
      </div>

      {wallet.isConnected && (
        <p className="mb-4 break-all font-mono text-xs text-slate-400">
          Carteira conectada: {wallet.account}
        </p>
      )}

      <div className="grid gap-4 md:grid-cols-[1fr_180px_auto] md:items-end">
        <label className="block text-sm text-slate-300">
          Endereço destinatário
          <input
            value={recipient}
            onChange={(event) => setRecipient(event.target.value)}
            placeholder="0x…"
            autoComplete="off"
            className="mt-2 w-full rounded-xl border border-white/[0.1] bg-[#0b1219] px-4 py-3 font-mono text-sm text-white outline-none focus:border-emerald-400/60"
          />
        </label>
        <label className="block text-sm text-slate-300">
          Quantidade (OVQ)
          <input
            value={amount}
            onChange={(event) => setAmount(event.target.value)}
            inputMode="numeric"
            placeholder="Ex.: 10"
            className="mt-2 w-full rounded-xl border border-white/[0.1] bg-[#0b1219] px-4 py-3 text-sm text-white outline-none focus:border-emerald-400/60"
          />
        </label>
        <button
          type="button"
          onClick={() => void sendTransfer()}
          disabled={busy}
          className="rounded-xl bg-emerald-400 px-5 py-3 text-sm font-semibold text-[#07110d] transition hover:bg-emerald-300 disabled:cursor-wait disabled:opacity-60"
        >
          {buttonLabel}
        </button>
      </div>

      {wallet.error && <p className="mt-3 text-sm text-red-300">{wallet.error}</p>}

      {explanation && (
        <div className="mt-5 rounded-xl border border-amber-400/20 bg-amber-400/[0.06] p-4" role="status">
          <h4 className="font-semibold text-amber-200">{explanation.title}</h4>
          <p className="mt-2 text-sm leading-6 text-slate-300">{explanation.reason}</p>
          <p className="mt-2 text-sm leading-6 text-emerald-200">Próximo passo: {explanation.action}</p>
        </div>
      )}

      {hash && (
        <p className="mt-5 text-sm text-emerald-200" role="status">
          Transação enviada. <a className="underline" href={`https://sepolia.etherscan.io/tx/${hash}`} target="_blank" rel="noreferrer">Acompanhar no Etherscan</a>
        </p>
      )}
    </section>
  );
}
