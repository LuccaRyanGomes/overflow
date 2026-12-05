import { Interface } from "ethers";

const complianceErrors = new Interface([
  "error SenderNotApproved()",
  "error RecipientNotApproved()",
  "error SenderJurisdictionNotAllowed()",
  "error RecipientJurisdictionNotAllowed()",
  "error AssetNotBacked()",
  "error InsufficientUnlockedBalance()",
  "error ConcentrationLimitExceeded()",
  "error SelfTransferNotAllowed()",
  "error InvalidAmount()",
  "error InsufficientAvailableBalance()",
  "error ERC20InsufficientBalance(address sender, uint256 balance, uint256 needed)",
]);

export interface TransferExplanation {
  title: string;
  reason: string;
  action: string;
}

const explanations: Record<string, TransferExplanation> = {
  SenderNotApproved: {
    title: "Carteira remetente sem aprovação",
    reason: "A carteira conectada não consta como aprovada no cadastro.",
    action: "Procure a equipe de compliance para revisar o cadastro da carteira.",
  },
  RecipientNotApproved: {
    title: "Carteira destinatária sem aprovação",
    reason: "A carteira que receberia os tokens não está aprovada.",
    action: "Confirme o endereço ou peça ao destinatário que conclua a verificação.",
  },
  SenderJurisdictionNotAllowed: {
    title: "Jurisdição da carteira remetente não permitida",
    reason: "A jurisdição cadastrada para a carteira remetente não está habilitada para transferências.",
    action: "Peça à equipe de compliance que confira o cadastro da carteira.",
  },
  RecipientJurisdictionNotAllowed: {
    title: "Jurisdição do destinatário não permitida",
    reason: "A jurisdição cadastrada para o destinatário não está habilitada para receber este ativo.",
    action: "Confirme com o destinatário e com a equipe de compliance se a carteira pode receber o ativo.",
  },
  AssetNotBacked: {
    title: "Lastro indisponível ou vencido",
    reason: "O contrato não encontrou uma atestação válida e suficiente para este ativo.",
    action: "Aguarde a atualização da atestação antes de tentar novamente.",
  },
  InsufficientUnlockedBalance: {
    title: "Tokens ainda em carência",
    reason: "A quantidade solicitada excede o saldo liberado para transferência.",
    action: "Reduza a quantidade ou aguarde a liberação dos lotes em carência.",
  },
  ConcentrationLimitExceeded: {
    title: "Limite de concentração excedido",
    reason: "O destinatário ultrapassaria o limite permitido por carteira.",
    action: "Reduza a quantidade ou use uma carteira destinatária elegível com espaço dentro do limite.",
  },
  SelfTransferNotAllowed: {
    title: "Transferência para a mesma carteira",
    reason: "O remetente e o destinatário são o mesmo endereço.",
    action: "Informe outro endereço de destino.",
  },
  InvalidAmount: {
    title: "Quantidade inválida",
    reason: "A quantidade precisa ser um número inteiro maior que zero.",
    action: "Revise a quantidade e tente novamente.",
  },
  InsufficientAvailableBalance: {
    title: "Saldo reservado em uma oferta",
    reason: "Parte do saldo liberado está reservada em uma oferta ativa do mercado.",
    action: "Cancele ou aguarde a conclusão da oferta antes de usar esses tokens.",
  },
  ERC20InsufficientBalance: {
    title: "Saldo insuficiente",
    reason: "A carteira não possui tokens suficientes para essa transferência.",
    action: "Confira seu saldo e reduza a quantidade solicitada.",
  },
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null;
}

/** Finds revert data across the different error shapes returned by wallet providers. */
function findRevertData(error: unknown, visited = new Set<unknown>()): string | null {
  if (typeof error === "string") {
    return /^0x[0-9a-fA-F]{8,}$/.test(error) ? error : null;
  }

  if (!isRecord(error) || visited.has(error)) return null;
  visited.add(error);

  if (typeof error.data === "string") {
    const data = findRevertData(error.data, visited);
    if (data) return data;
  }

  for (const key of ["error", "info", "cause", "revert", "value"]) {
    const data = findRevertData(error[key], visited);
    if (data) return data;
  }

  return null;
}

/** Converts a decoded contract error into a reason and next step the user can understand. */
export function explainTransferError(error: unknown): TransferExplanation {
  const data = findRevertData(error);

  if (data) {
    try {
      const decoded = complianceErrors.parseError(data);
      if (decoded) {
        return explanations[decoded.name] ?? {
          title: "Transferência bloqueada",
          reason: "O contrato recusou a operação por uma regra de compliance.",
          action: "Confira os dados da transferência e tente novamente.",
        };
      }
    } catch {
      // Some providers return incomplete revert data instead of a full custom error.
    }
  }

  const message = isRecord(error) && typeof error.shortMessage === "string"
    ? error.shortMessage
    : isRecord(error) && typeof error.message === "string"
      ? error.message
      : "";

  if (/user rejected|user denied|rejected the request/i.test(message)) {
    return {
      title: "Transferência cancelada na carteira",
      reason: "A assinatura não foi autorizada na carteira.",
      action: "Se quiser prosseguir, confirme a solicitação na carteira.",
    };
  }

  return {
    title: "Não foi possível concluir a transferência",
    reason: "A carteira ou a rede não retornou um motivo de bloqueio reconhecido.",
    action: "Confira a rede Sepolia, o endereço informado e tente novamente.",
  };
}
