
"use client";

import { useCallback, useEffect, useState } from "react";
import { BrowserProvider, type Eip1193Provider } from "ethers";

const SEPOLIA_CHAIN_ID = 11155111;
const SEPOLIA_CHAIN_ID_HEX = "0xaa36a7";

interface WalletState {
  account: string | null;
  chainId: number | null;
  isConnected: boolean;
  isCorrectNetwork: boolean;
  isConnecting: boolean;
  error: string | null;
}

interface EthereumProvider {
  request: Eip1193Provider["request"];

  on: (event: string, callback: (...args: unknown[]) => void) => void;
  removeListener: (
    event: string,
    callback: (...args: unknown[]) => void
  ) => void;
}

declare global {
  interface Window {
    ethereum?: EthereumProvider;
  }
}

const initialState: WalletState = {
  account: null,
  chainId: null,
  isConnected: false,
  isCorrectNetwork: false,
  isConnecting: false,
  error: null,
};

export function useWallet() {
  const [wallet, setWallet] = useState<WalletState>(initialState);

  const updateWallet = useCallback(
    async (account?: string, chainId?: string) => {
      if (!window.ethereum) return;

      try {
        const accounts = account
          ? [account]
          : ((await window.ethereum.request({
              method: "eth_accounts",
            })) as string[]);

        const networkId = chainId
          ? chainId
          : ((await window.ethereum.request({
              method: "eth_chainId",
            })) as string);

        const parsedChainId = Number(networkId);
        const connectedAccount = accounts[0] ?? null;

        setWallet((current) => ({
          ...current,
          account: connectedAccount,
          chainId: parsedChainId,
          isConnected: Boolean(connectedAccount),
          isCorrectNetwork: parsedChainId === SEPOLIA_CHAIN_ID,
          error: null,
        }));
      } catch {
        setWallet((current) => ({
          ...current,
          error: "Não foi possível consultar a carteira.",
        }));
      }
    },
    []
  );

  const connect = useCallback(async () => {
    if (!window.ethereum) {
      setWallet((current) => ({
        ...current,
        error: "MetaMask não encontrada. Instale a extensão.",
      }));
      return;
    }

    setWallet((current) => ({
      ...current,
      isConnecting: true,
      error: null,
    }));

    try {
      const accounts = (await window.ethereum.request({
        method: "eth_requestAccounts",
      })) as string[];

      if (!accounts.length) {
        throw new Error("Nenhuma conta foi disponibilizada.");
      }

      await updateWallet(accounts[0]);
    } catch (error) {
      setWallet((current) => ({
        ...current,
        error:
          error instanceof Error
            ? error.message
            : "Falha ao conectar a carteira.",
      }));
    } finally {
      setWallet((current) => ({
        ...current,
        isConnecting: false,
      }));
    }
  }, [updateWallet]);

  const switchToSepolia = useCallback(async () => {
    if (!window.ethereum) return;

    try {
      await window.ethereum.request({
        method: "wallet_switchEthereumChain",
        params: [{ chainId: SEPOLIA_CHAIN_ID_HEX }],
      });

      await updateWallet();
    } catch (error) {
      setWallet((current) => ({
        ...current,
        error:
          error instanceof Error
            ? error.message
            : "Não foi possível trocar para Sepolia.",
      }));
    }
  }, [updateWallet]);

  useEffect(() => {
    if (!window.ethereum) return;

    // Keep React state in sync when MetaMask changes the active account or network.
    const handleAccountsChanged = (...args: unknown[]) => {
      const accounts = args[0] as string[];

      if (!accounts.length) {
        setWallet(initialState);
        return;
      }

      void updateWallet(accounts[0]);
    };

    const handleChainChanged = (...args: unknown[]) => {
      void updateWallet(undefined, args[0] as string);
    };

    void updateWallet();

    window.ethereum.on("accountsChanged", handleAccountsChanged);
    window.ethereum.on("chainChanged", handleChainChanged);

    return () => {
      window.ethereum?.removeListener(
        "accountsChanged",
        handleAccountsChanged
      );
      window.ethereum?.removeListener("chainChanged", handleChainChanged);
    };
  }, [updateWallet]);

  const getProvider = useCallback(() => {
    if (!window.ethereum) {
      throw new Error("MetaMask não encontrada.");
    }

    return new BrowserProvider(window.ethereum);
  }, []);

  return {
    ...wallet,
    connect,
    switchToSepolia,
    getProvider,
  };
}
