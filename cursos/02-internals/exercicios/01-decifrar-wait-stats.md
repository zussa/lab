# Exercício 1 — Decifrar Wait Stats

**Módulo:** 1 (Arquitetura) + 2 (SQLOS)
**Tempo estimado:** 60-90 minutos
**Pré-requisitos:** lab Docker rodando com WWI; leitura do módulo 2 da apostila

---

## Contexto

Você é chamado às 14h para investigar uma reclamação: "o sistema está lento desde a manhã". Não há informação adicional. O ambiente é SQL Server 2022, 48 CPUs, 384 GB RAM, aplicação ASP.NET multi-tenant.

Você só pode rodar SQL. Não tem acesso ao app, ao OS, nem ao monitoring.

## Objetivo

Aplicar o framework **Wait → Diagnóstico → Hipótese** sem chutar. Cada passo deve gerar evidência, não opinião.

---

## Passos

### Passo 1 — Coleta de baseline (15min)

No lab, rode o **bloco 2.5** (signal wait %) e **bloco 2.6** (top 15 waits) do script `02-sqlos-schedulers.sql`.

Responda no relatório:

- Signal wait % atual: __%
- Top 3 waits (com nome + % do total):
  1.
  2.
  3.

### Passo 2 — Interpretação (20min)

Para CADA um dos 3 waits do passo anterior, responda:

1. **Em que camada do motor está o gargalo?** (SQLOS / Memory / Storage / Index / Log / Lock / Isolation / Query Pipeline)
2. **Pergunta diagnóstica imediata** (a próxima coisa que você investigaria): qual DMV/script você abriria?
3. **Hipótese de root cause** mais provável (NÃO mais de uma frase)

Exemplo de formato:
```
Wait: PAGEIOLATCH_SH (47% do total)
Camada: Storage (I/O)
Próximo passo: sys.dm_io_virtual_file_stats para identificar arquivo lento
Hipótese: storage com latência alta ou buffer pool insuficiente forçando I/O
```

### Passo 3 — Cross-check com signal_wait (15min)

Compare o signal_wait % com a interpretação dos waits.

- Se signal_wait > 25% e top waits NÃO incluem LCK_M_* — qual é a leitura combinada?
- Se signal_wait < 10% e top wait é PAGEIOLATCH — qual é a leitura combinada?
- Se ambos são "normais", o que isso indica sobre o "está lento"?

### Passo 4 — Snapshot de runnable tasks (10min)

Rode o **bloco 2.7** três vezes em intervalo de 30 segundos. Cole os resultados.

Se runnable_tasks_count > 0 sustentado, qual é a interpretação somada com signal_wait?

### Passo 5 — Relatório executivo (15min)

Escreva 3 parágrafos (NÃO mais):

1. **O que medi** (sem jargão; explicaria para um CTO)
2. **O que isso provavelmente significa** (1 hipótese principal)
3. **O que eu faria a seguir** (próximo passo de investigação, NÃO solução)

---

## Critérios de avaliação

- [ ] Identifica corretamente a camada de cada wait
- [ ] Não confunde signal_wait (CPU pressure) com top wait
- [ ] Hipótese consistente com a evidência (não chuta solução)
- [ ] Relatório é entendível por não-DBA

## Anti-padrões (evitar)

- ❌ Pular para "tem que adicionar índice" sem evidência
- ❌ Mexer em MAXDOP / cost threshold sem evidência
- ❌ "É lento" sem quantificar (latência? throughput? p99?)
- ❌ "Solução" antes de "diagnóstico"

---

## Submissão

Suba no Discord da cohort no canal `#exercicio-01`. Receberá feedback em até 48h.
