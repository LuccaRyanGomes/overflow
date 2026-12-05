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

const fxErrors = new Interface([
  "error WalletNotApproved()",
  "error InvalidAmount()",
  "error InvalidExpiration()",
  "error InvalidCurrencies()",
  "error InvalidRate()",
  "error InvalidFee()",
  "error OfferNotActive()",
  "error OfferExpired()",
  "error OfferNotExpired()",
  "error NotOfferSeller()",
  "error NotProposalBuyer()",
  "error CannotBuyOwnOffer()",
  "error RateUnavailable()",
  "error ProposalNotBelowScreenPrice()",
  "error ProposalNotPending()",
  "error ProposalForDifferentOffer()",
  "error NoSellerProceeds()",
  "error SenderNotApproved()",
  "error RecipientNotApproved()",
  "error ERC20InsufficientBalance(address sender, uint256 balance, uint256 needed)",
  "error ERC20InsufficientAllowance(address spender, uint256 allowance, uint256 needed)",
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

/** Turns market and escrow failures into an explanation suitable for the demo UI. */
export function explainFxError(error: unknown): TransferExplanation {
  const data = findRevertData(error);

  if (data) {
    try {
      const decoded = fxErrors.parseError(data);
      if (decoded) {
        const known: Record<string, TransferExplanation> = {
          WalletNotApproved: {
            title: "Carteira sem aprovação",
            reason: "Uma das carteiras envolvidas, ou a conta de tarifas, não está aprovada.",
            action: "Peça à equipe de compliance que revise as aprovações e tente novamente.",
          },
          InvalidAmount: {
            title: "Quantidade inválida",
            reason: "A quantidade precisa ser maior que zero.",
            action: "Revise o valor informado.",
          },
          InvalidExpiration: {
            title: "Prazo inválido",
            reason: "A oferta precisa expirar em uma data futura.",
            action: "Escolha uma data de expiração posterior ao horário atual.",
          },
          InvalidCurrencies: {
            title: "Par de moedas inválido",
            reason: "A moeda de pagamento precisa ser diferente da moeda da oferta.",
            action: "Escolha outra moeda para a proposta.",
          },
          RateUnavailable: {
            title: "Cotação de tela indisponível",
            reason: "Ainda não há uma cotação configurada para esse par de moedas.",
            action: "Aguarde a atualização da cotação de demonstração pelo administrador.",
          },
          ProposalNotBelowScreenPrice: {
            title: "Proposta não está abaixo da cotação de tela",
            reason: "O valor oferecido é igual ou maior que a referência cambial atual.",
            action: "Revise a cotação atual e envie uma proposta abaixo dela.",
          },
          OfferNotActive: {
            title: "Oferta indisponível",
            reason: "A oferta já foi concluída, cancelada ou expirada.",
            action: "Atualize a lista e escolha uma oferta ativa.",
          },
          OfferExpired: {
            title: "Oferta expirada",
            reason: "O prazo da oferta terminou antes da proposta ou liquidação.",
            action: "Atualize a lista de ofertas disponíveis.",
          },
          OfferNotExpired: {
            title: "Oferta ainda dentro do prazo",
            reason: "O prazo de expiração da oferta ainda não terminou.",
            action: "Aguarde o vencimento antes de liberar os tokens reservados.",
          },
          ProposalNotPending: {
            title: "Proposta não está mais pendente",
            reason: "A proposta já foi aceita ou cancelada.",
            action: "Atualize o mercado para ver o estado atual.",
          },
          ProposalForDifferentOffer: {
            title: "Proposta vinculada a outra oferta",
            reason: "A proposta não corresponde à oferta selecionada.",
            action: "Atualize a lista e escolha a proposta correta.",
          },
          NotOfferSeller: {
            title: "Ação reservada ao vendedor",
            reason: "Somente a carteira que publicou a oferta pode aceitá-la ou cancelá-la.",
            action: "Conecte a carteira do vendedor para continuar.",
          },
          NotProposalBuyer: {
            title: "Ação reservada ao autor da proposta",
            reason: "Somente quem criou a proposta pode cancelá-la.",
            action: "Conecte a carteira que enviou a proposta.",
          },
          CannotBuyOwnOffer: {
            title: "Não é possível negociar consigo mesmo",
            reason: "O vendedor não pode enviar uma proposta para a própria oferta.",
            action: "Use outra carteira aprovada para fazer a proposta.",
          },
          NoSellerProceeds: {
            title: "Proposta insuficiente após as tarifas",
            reason: "As tarifas consumiriam todo o valor proposto.",
            action: "Envie uma proposta maior ou aguarde o vencimento para evitar a penalidade antecipada.",
          },
          SenderNotApproved: {
            title: "Carteira remetente sem aprovação",
            reason: "A carteira que está movimentando os tokens não está aprovada.",
            action: "Peça à equipe de compliance que revise o cadastro.",
          },
          RecipientNotApproved: {
            title: "Carteira de destino sem aprovação",
            reason: "A carteira que receberia os tokens não está aprovada.",
            action: "Peça ao destinatário que conclua a verificação.",
          },
          ERC20InsufficientBalance: {
            title: "Saldo insuficiente",
            reason: "A carteira não possui saldo suficiente para essa oferta ou proposta.",
            action: "Confira o saldo e reduza a quantidade.",
          },
          ERC20InsufficientAllowance: {
            title: "Permissão de movimentação insuficiente",
            reason: "O contrato ainda não tem permissão para reservar esse valor.",
            action: "Aprove a movimentação na carteira e tente novamente.",
          },
        };

        return known[decoded.name] ?? {
          title: "Operação de câmbio bloqueada",
          reason: "O contrato recusou a operação.",
          action: "Atualize os dados do mercado e tente novamente.",
        };
      }
    } catch {
      // Keep a readable fallback when a wallet omits the complete custom error.
    }
  }

  const message = isRecord(error) && typeof error.shortMessage === "string"
    ? error.shortMessage
    : isRecord(error) && typeof error.message === "string"
      ? error.message
      : "";
  if (/user rejected|user denied|rejected the request/i.test(message)) {
    return {
      title: "Operação cancelada na carteira",
      reason: "A assinatura não foi autorizada na carteira.",
      action: "Se quiser continuar, confirme a solicitação na carteira.",
    };
  }

  return {
    title: "Não foi possível concluir a operação",
    reason: "A carteira ou a rede não retornou um motivo de bloqueio reconhecido.",
    action: "Confira a rede Sepolia, sua aprovação e o saldo da moeda escolhida.",
  };
}
