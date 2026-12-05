
"use client";

import { useState } from "react";
import {
  ArrowLeftRight,
  ArrowUpRight,
  Blocks,
  ChartNoAxesCombined,
  CheckCircle2,
  CircleHelp,
  Clock3,
  Coins,
  LayoutDashboard,
  LockKeyhole,
  Menu,
  ShieldAlert,
  ShieldCheck,
  XCircle,
} from "lucide-react";
import { OnchainTransferPanel } from "@/components/OnchainTransferPanel";

const stats = [
  {
    label: "Supply total",
    value: "1.000",
    detail: "Limite máximo de tokens",
    icon: Coins,
  },
  {
    label: "Tokens em circulação",
    value: "640",
    detail: "64% do supply total",
    icon: ChartNoAxesCombined,
  },
  {
    label: "Limite por carteira",
    value: "100",
    detail: "10% do supply total",
    icon: ShieldCheck,
  },
];

const offers = [
  {
    id: "#0001",
    seller: "0x71C...93A2",
    amount: "20",
    price: "0.45",
    expires: "Hoje, 18:00",
  },
  {
    id: "#0002",
    seller: "0x82D...41B7",
    amount: "35",
    price: "0.72",
    expires: "Amanhã, 12:00",
  },
  {
    id: "#0003",
    seller: "0x19F...A821",
    amount: "12",
    price: "0.30",
    expires: "Amanhã, 20:00",
  },
];

const scenarios = [
  {
    id: "valid",
    title: "Transferência permitida",
    description: "Carteiras aprovadas, jurisdição válida, carência cumprida e limite respeitado.",
    sender: "0x71C...93A2",
    recipient: "0x82D...41B7",
    amount: 20,
    senderBalance: 80,
    recipientBalance: 70,
    jurisdiction: "BR",
    result: "Transferência autorizada",
    reason: "Todas as regras de compliance foram atendidas.",
    passed: true,
  },
  {
    id: "revoked",
    title: "Comprador revogado",
    description: "O comprador estava aprovado quando visualizou a oferta, mas sua aprovação foi revogada antes da aceitação.",
    sender: "0x71C...93A2",
    recipient: "0x82D...41B7",
    amount: 20,
    senderBalance: 80,
    recipientBalance: 70,
    jurisdiction: "BR",
    result: "A carteira compradora precisa de nova aprovação",
    reason: "A identidade do comprador não está mais aprovada. A liquidação foi bloqueada e os saldos permanecem inalterados.",
    passed: false,
  },
  {
    id: "jurisdiction",
    title: "Jurisdição não permitida",
    description: "O destinatário está vinculado a uma jurisdição fora da lista autorizada.",
    sender: "0x71C...93A2",
    recipient: "0x44A...19D0",
    amount: 20,
    senderBalance: 80,
    recipientBalance: 30,
    jurisdiction: "US",
    result: "Transferência bloqueada",
    reason: "A jurisdição US não está entre as jurisdições permitidas: BR, PT e ES.",
    passed: false,
  },
  {
    id: "lockup",
    title: "Período de carência",
    description: "Os tokens do vendedor ainda estão dentro do período obrigatório de 30 dias.",
    sender: "0x71C...93A2",
    recipient: "0x82D...41B7",
    amount: 20,
    senderBalance: 80,
    recipientBalance: 70,
    jurisdiction: "BR",
    result: "Transferência bloqueada",
    reason: "Os tokens ainda não cumpriram o período de carência de 30 dias.",
    passed: false,
  },
  {
    id: "concentration",
    title: "Limite de concentração",
    description: "O destinatário já possui 90 tokens. Receber mais 20 ultrapassaria o limite de 100.",
    sender: "0x71C...93A2",
    recipient: "0x82D...41B7",
    amount: 20,
    senderBalance: 80,
    recipientBalance: 90,
    jurisdiction: "BR",
    result: "Transferência bloqueada",
    reason: "A operação ultrapassaria o limite de concentração de 10% do supply (100 tokens).",
    passed: false,
  },
  {
    id: "backing",
    title: "Lastro inválido",
    description: "A transferência não pode ser realizada porque a atestação de lastro está inválida ou expirada.",
    sender: "0x71C...93A2",
    recipient: "0x82D...41B7",
    amount: 20,
    senderBalance: 80,
    recipientBalance: 70,
    jurisdiction: "BR",
    result: "Transferência bloqueada",
    reason: "O ativo não possui uma atestação de lastro válida para a operação.",
    passed: false,
  },
] as const;

type ScenarioId = (typeof scenarios)[number]["id"];

export default function Home() {
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);
  const [selectedScenario, setSelectedScenario] =
    useState<ScenarioId>("valid");


  const scenario =
    scenarios.find((item) => item.id === selectedScenario) ?? scenarios[0];

  return (
    <main className="min-h-screen bg-[#090d12] text-white">
      <div className="flex min-h-screen">
        <aside
          className={`fixed inset-y-0 left-0 z-50 flex w-64 flex-col border-r border-white/[0.07] bg-[#0d131a] p-6 transition-transform lg:static lg:translate-x-0 ${
            mobileMenuOpen ? "translate-x-0" : "-translate-x-full"
          }`}
        >
          <div className="mb-12 flex items-center gap-3">
            <div className="flex h-10 w-10 items-center justify-center rounded-xl bg-emerald-400 text-[#07110d]">
              <Blocks size={22} strokeWidth={2.5} />
            </div>
            <div>
              <h1 className="text-xl font-bold tracking-tight">overflow</h1>
              <p className="text-[10px] uppercase tracking-[0.2em] text-slate-500">
                Regulated assets
              </p>
            </div>
          </div>

          <p className="mb-4 text-[10px] font-semibold uppercase tracking-[0.2em] text-slate-500">
            Workspace
          </p>

          <nav className="flex flex-col gap-2">
            <a
              href="#dashboard"
              className="flex items-center gap-3 rounded-xl bg-emerald-400/10 px-4 py-3 text-sm font-medium text-emerald-300"
            >
              <LayoutDashboard size={18} />
              Dashboard
            </a>
            <a
              href="#market"
              className="flex items-center gap-3 rounded-xl px-4 py-3 text-sm text-slate-400 transition hover:bg-white/[0.04] hover:text-white"
            >
              <ArrowLeftRight size={18} />
              Mercado secundário
            </a>
            <a
              href="#simulator"
              className="flex items-center gap-3 rounded-xl px-4 py-3 text-sm text-slate-400 transition hover:bg-white/[0.04] hover:text-white"
            >
              <ShieldCheck size={18} />
              Simulador de compliance
            </a>
          </nav>

          <div className="mt-10">
            <p className="mb-4 text-[10px] font-semibold uppercase tracking-[0.2em] text-slate-500">
              Compliance
            </p>
            <div className="flex items-center gap-3 rounded-xl px-4 py-3 text-sm text-slate-400">
              <LockKeyhole size={18} />
              Regras de transferência
            </div>
          </div>

          <div className="mt-auto rounded-2xl border border-white/[0.07] bg-white/[0.02] p-4">
            <div className="mb-2 flex items-center gap-2 text-xs text-emerald-300">
              <span className="h-2 w-2 rounded-full bg-emerald-400" />
              Acesso público
            </div>
            <p className="text-xs leading-5 text-slate-500">
              Explore o protótipo sem conectar uma carteira. Os dados desta
              demonstração são fictícios.
            </p>
          </div>
        </aside>

        {mobileMenuOpen && (
          <button
            aria-label="Fechar menu"
            onClick={() => setMobileMenuOpen(false)}
            className="fixed inset-0 z-40 bg-black/60 lg:hidden"
          />
        )}

        <section className="min-w-0 flex-1">
          <header className="flex h-[76px] items-center justify-between border-b border-white/[0.07] px-5 md:px-9">
            <div className="flex items-center gap-3">
              <button
                onClick={() => setMobileMenuOpen(!mobileMenuOpen)}
                className="rounded-lg p-2 text-slate-400 hover:bg-white/5 lg:hidden"
                aria-label="Abrir menu"
              >
                <Menu size={20} />
              </button>
              <div>
                <p className="text-xs text-slate-500">Overflow / Plataforma</p>
                <p className="text-sm font-medium">Visão geral</p>
              </div>
            </div>

            <div className="flex items-center gap-3">
              <span className="inline-flex rounded-full border border-emerald-400/20 bg-emerald-400/10 px-3 py-2 text-[10px] font-medium text-emerald-300">
                Demonstração pública
              </span>
            </div>
          </header>

          <div className="mx-auto max-w-7xl space-y-8 p-5 md:p-9" id="dashboard">
            <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-end">
              <div>
                <p className="mb-2 text-sm text-emerald-300">
                  Plataforma de ativos regulados
                </p>
                <h2 className="text-3xl font-semibold tracking-tight md:text-4xl">
                  Dashboard<span className="text-emerald-400">.</span>
                </h2>
                <p className="mt-2 text-sm text-slate-500">
                  Explore ativos, ofertas e regras de transferência.
                </p>
              </div>
              <div className="flex items-center gap-2 rounded-full border border-white/[0.08] px-3 py-2 text-xs text-slate-400">
                <span className="h-2 w-2 rounded-full bg-emerald-400" />
                Ethereum Sepolia
              </div>
            </div>

            <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
              {stats.map((stat) => {
                const Icon = stat.icon;
                return (
                  <div
                    key={stat.label}
                    className="rounded-2xl border border-white/[0.07] bg-[#101820] p-5"
                  >
                    <div className="mb-7 flex items-center justify-between">
                      <p className="text-sm text-slate-400">{stat.label}</p>
                      <div className="rounded-xl bg-emerald-400/10 p-2.5 text-emerald-300">
                        <Icon size={19} />
                      </div>
                    </div>
                    <p className="text-3xl font-semibold tracking-tight">
                      {stat.value}
                    </p>
                    <p className="mt-2 text-xs text-slate-500">
                      {stat.detail}
                    </p>
                  </div>
                );
              })}
            </div>

            <section
              id="simulator"
              className="scroll-mt-8 rounded-2xl border border-white/[0.07] bg-[#101820] p-5 md:p-7"
            >
              <div className="mb-6 flex flex-col justify-between gap-3 sm:flex-row sm:items-start">
                <div>
                  <div className="mb-2 flex items-center gap-2 text-emerald-300">
                    <ShieldCheck size={18} />
                    <span className="text-xs font-semibold uppercase tracking-wider">
                      Compliance engine
                    </span>
                  </div>
                  <h3 className="text-xl font-semibold">
                    Simulador de transferência
                  </h3>
                  <p className="mt-2 max-w-2xl text-sm leading-6 text-slate-400">
                    Selecione um cenário para verificar como as regras do
                    Overflow se comportam antes de autorizar uma operação.
                  </p>
                </div>
                <span className="w-fit rounded-full border border-amber-400/20 bg-amber-400/10 px-3 py-1.5 text-[10px] text-amber-200">
                  Simulação · Sem transação on-chain
                </span>
              </div>

              <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
                {scenarios.map((item) => (
                  <button
                    key={item.id}
                    onClick={() => setSelectedScenario(item.id)}
                    className={`rounded-xl border p-4 text-left transition ${
                      selectedScenario === item.id
                        ? "border-emerald-400/50 bg-emerald-400/[0.08]"
                        : "border-white/[0.07] bg-white/[0.02] hover:border-white/20"
                    }`}
                  >
                    <div className="mb-3 flex items-center justify-between">
                      <span className="text-sm font-semibold">
                        {item.title}
                      </span>
                      {selectedScenario === item.id ? (
                        <CheckCircle2
                          size={17}
                          className="text-emerald-300"
                        />
                      ) : (
                        <ArrowUpRight
                          size={16}
                          className="text-slate-500"
                        />
                      )}
                    </div>
                    <p className="text-xs leading-5 text-slate-400">
                      {item.description}
                    </p>
                  </button>
                ))}
              </div>

              <div className="mt-6 grid gap-5 lg:grid-cols-[1fr_1fr]">
                <div className="rounded-xl border border-white/[0.07] bg-[#0b1219] p-5">
                  <h4 className="mb-5 text-sm font-semibold">
                    Dados da operação
                  </h4>
                  <div className="space-y-4 text-sm">
                    <div className="flex justify-between gap-4">
                      <span className="text-slate-500">Vendedor</span>
                      <span className="font-mono text-slate-300">
                        {scenario.sender}
                      </span>
                    </div>
                    <div className="flex justify-between gap-4">
                      <span className="text-slate-500">Comprador</span>
                      <span className="font-mono text-slate-300">
                        {scenario.recipient}
                      </span>
                    </div>
                    <div className="flex justify-between gap-4">
                      <span className="text-slate-500">Quantidade</span>
                      <span className="font-semibold">
                        {scenario.amount} OVF
                      </span>
                    </div>
                    <div className="flex justify-between gap-4">
                      <span className="text-slate-500">
                        Saldo atual do comprador
                      </span>
                      <span>{scenario.recipientBalance} OVF</span>
                    </div>
                    <div className="flex justify-between gap-4">
                      <span className="text-slate-500">
                        Saldo após operação
                      </span>
                      <span>{scenario.recipientBalance + scenario.amount} OVF</span>
                    </div>
                    <div className="flex justify-between gap-4">
                      <span className="text-slate-500">Jurisdição</span>
                      <span>{scenario.jurisdiction}</span>
                    </div>
                  </div>
                </div>

                <div
                  className={`rounded-xl border p-5 ${
                    scenario.passed
                      ? "border-emerald-400/20 bg-emerald-400/[0.05]"
                      : "border-red-400/20 bg-red-400/[0.05]"
                  }`}
                >
                  <div className="mb-4 flex items-center gap-2">
                    {scenario.passed ? (
                      <CheckCircle2
                        size={20}
                        className="text-emerald-300"
                      />
                    ) : (
                      <XCircle size={20} className="text-red-300" />
                    )}
                    <h4 className="text-sm font-semibold">
                      Resultado da validação
                    </h4>
                  </div>
                  <p
                    className={`text-lg font-semibold ${
                      scenario.passed
                        ? "text-emerald-300"
                        : "text-red-300"
                    }`}
                  >
                    {scenario.result}
                  </p>
                  <p className="mt-3 text-sm leading-6 text-slate-300">
                    {scenario.reason}
                  </p>
                  <div className="mt-5 border-t border-white/[0.08] pt-4">
                    <div className="flex items-center gap-2 text-xs text-slate-400">
                      <LockKeyhole size={14} />
                      {scenario.passed
                        ? "Operação apta para execução"
                        : "Operação bloqueada · Saldos preservados"}
                    </div>
                  </div>
                </div>
              </div>

              <div className="mt-5 flex items-start gap-3 rounded-xl border border-white/[0.06] bg-white/[0.02] p-4">
                <ShieldAlert
                  size={18}
                  className="mt-0.5 shrink-0 text-amber-300"
                />
                <p className="text-xs leading-5 text-slate-400">
                  Os cenários acima são dados sintéticos para demonstração
                  visual das regras. A simulação não executa transações nem
                  altera os contratos inteligentes.
                </p>
              </div>
            </section>

            <OnchainTransferPanel />

            <div className="grid gap-5 xl:grid-cols-[1.5fr_1fr]">
              <div className="overflow-hidden rounded-2xl border border-white/[0.07] bg-[#101820]">
                <div className="flex items-center justify-between border-b border-white/[0.07] p-5">
                  <div>
                    <h3 className="font-semibold">Ativo tokenizado</h3>
                    <p className="mt-1 text-xs text-slate-500">
                      Informações do ativo de demonstração
                    </p>
                  </div>
                  <span className="rounded-full border border-emerald-400/20 bg-emerald-400/10 px-3 py-1.5 text-[10px] font-medium text-emerald-300">
                    <ShieldCheck className="mr-1 inline" size={12} />
                    Regulado
                  </span>
                </div>

                <div className="p-6">
                  <div className="mb-8 flex items-center gap-4">
                    <div className="flex h-14 w-14 items-center justify-center rounded-2xl bg-gradient-to-br from-emerald-300 to-emerald-700 text-[#07110d]">
                      <Coins size={27} />
                    </div>
                    <div>
                      <h4 className="text-xl font-semibold">Overflow Quota</h4>
                      <p className="text-xs text-slate-500">
                        OVQ · Token ERC-20
                      </p>
                    </div>
                  </div>

                  <div className="grid grid-cols-2 gap-5">
                    <div>
                      <p className="text-xs text-slate-500">Supply máximo</p>
                      <p className="mt-1 text-lg font-semibold">1.000 OVQ</p>
                    </div>
                    <div>
                      <p className="text-xs text-slate-500">Carência</p>
                      <p className="mt-1 text-lg font-semibold">30 dias</p>
                    </div>
                    <div>
                      <p className="text-xs text-slate-500">
                        Concentração máxima
                      </p>
                      <p className="mt-1 text-lg font-semibold">10%</p>
                    </div>
                    <div>
                      <p className="text-xs text-slate-500">Taxa de mercado</p>
                      <p className="mt-1 text-lg font-semibold">2%</p>
                    </div>
                  </div>

                  <div className="mt-7">
                    <div className="mb-2 flex justify-between text-xs">
                      <span className="text-slate-400">
                        Supply em circulação
                      </span>
                      <span className="text-emerald-300">64%</span>
                    </div>
                    <div className="h-2 overflow-hidden rounded-full bg-white/[0.07]">
                      <div className="h-full w-[64%] rounded-full bg-emerald-400" />
                    </div>
                  </div>
                </div>
              </div>
            </div>

            <div
              id="market"
              className="scroll-mt-8 overflow-hidden rounded-2xl border border-white/[0.07] bg-[#101820]"
            >
              <div className="flex flex-col justify-between gap-3 border-b border-white/[0.07] p-5 sm:flex-row sm:items-center">
                <div>
                  <h3 className="font-semibold">Mercado secundário</h3>
                  <p className="mt-1 text-xs text-slate-500">
                    Ofertas fictícias disponíveis para demonstração
                  </p>
                </div>
                <span className="flex w-fit items-center gap-2 rounded-xl border border-white/[0.08] px-4 py-2.5 text-xs text-slate-400">
                  <LockKeyhole size={14} />
                  Modo demonstração
                </span>
              </div>

              <div className="overflow-x-auto">
                <table className="w-full min-w-[650px] text-left text-sm">
                  <thead className="bg-white/[0.02] text-xs text-slate-500">
                    <tr>
                      <th className="px-5 py-4 font-medium">Oferta</th>
                      <th className="px-5 py-4 font-medium">Vendedor</th>
                      <th className="px-5 py-4 font-medium">Quantidade</th>
                      <th className="px-5 py-4 font-medium">Preço (ETH)</th>
                      <th className="px-5 py-4 font-medium">Expiração</th>
                      <th className="px-5 py-4 font-medium">Status</th>
                    </tr>
                  </thead>
                  <tbody>
                    {offers.map((offer) => (
                      <tr
                        key={offer.id}
                        className="border-t border-white/[0.05] transition hover:bg-white/[0.02]"
                      >
                        <td className="px-5 py-4 font-medium">{offer.id}</td>
                        <td className="px-5 py-4 text-slate-400">
                          {offer.seller}
                        </td>
                        <td className="px-5 py-4">{offer.amount} OVQ</td>
                        <td className="px-5 py-4">{offer.price}</td>
                        <td className="px-5 py-4 text-slate-400">
                          {offer.expires}
                        </td>
                        <td className="px-5 py-4">
                          <span className="rounded-full bg-emerald-400/10 px-2.5 py-1 text-xs text-emerald-300">
                            Disponível
                          </span>
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
              <div className="flex items-center gap-2 border-t border-white/[0.05] px-5 py-4 text-xs text-slate-500">
                <Clock3 size={14} />
                Ofertas e valores exibidos são dados fictícios.
              </div>
            </div>

            <footer className="flex flex-col justify-between gap-2 pb-5 text-xs text-slate-600 sm:flex-row">
              <p>© 2026 Overflow. Protótipo de hackathon.</p>
              <p className="flex items-center gap-2">
                <CircleHelp size={13} />
                Demonstração pública · Sem login obrigatório
              </p>
            </footer>
          </div>
        </section>
      </div>
    </main>
  );
}
