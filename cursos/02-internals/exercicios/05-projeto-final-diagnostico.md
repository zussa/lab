# Projeto Final — Diagnóstico Completo de um Ambiente Real

**Módulos cobertos:** 1-10 (curso inteiro)
**Tempo estimado:** 6-10 horas (distribuído nas últimas 2-3 semanas da cohort)
**Pré-requisitos:** ter completado os módulos 1-9; acesso a UM ambiente SQL Server real (produção, homologação, ou ambiente próprio do aluno)

---

## Objetivo

Aplicar o framework completo de diagnóstico estudado no curso a um ambiente real. Produzir relatório técnico defensável, com evidência, e apresentar para os colegas e instrutor na semana 8.

**Saída:** documento técnico de 5-10 páginas + apresentação de 15 minutos.

---

## Por que este projeto importa

Os 4 exercícios anteriores foram tutelados. Este é aberto:

- **Você** escolhe o ambiente
- **Você** escolhe qual sintoma investigar
- **Você** decide o que medir primeiro

A intenção é forçar você a aplicar o framework **sem roteiro**. É exatamente o que vai acontecer quando você for chamado em produção amanhã.

---

## Framework de diagnóstico (referência)

```
1) BASELINE        — Wait stats, signal wait %, runnable queue
   ↓
2) ESTADO ATUAL    — Memory clerks, PLE, plan cache, memory grants
   ↓
3) STORAGE         — IO latency, tempdb contention, allocation pages
   ↓
4) INDEXES         — Fragmentação, missing/unused, page splits
   ↓
5) LOG + RECOVERY  — log_reuse_wait_desc, VLFs, transações abertas
   ↓
6) CONTENTION      — Blocking chains, deadlocks, latch contention
   ↓
7) ISOLATION       — RCSI/SNAPSHOT, version store, tempdb impact
   ↓
8) PLAN ANALYSIS   — Top queries por CPU/reads, planos cacheados, estatísticas
   ↓
9) HIPÓTESE        — Conecta tudo em uma narrativa coerente
   ↓
10) PRÓXIMOS PASSOS — O que falta investigar / o que mudaria
```

---

## Estrutura do relatório

### 1. Sumário executivo (½ página)

Para um CTO. Responde 3 perguntas:
- O que foi investigado?
- O que foi encontrado?
- O que recomenda fazer?

Sem jargão. Em texto corrido. Sem promessa de "vamos resolver".

### 2. Contexto do ambiente (1 página)

- Versão SQL Server, edição, build (script 01)
- Hardware: CPUs, RAM, NUMA, storage (script 01, 02)
- Bancos relevantes: tamanho, recovery model, RCSI, compat level
- Workload característico: OLTP / DW / misto / outro
- Sintoma reportado (ou auto-escolhido): "X está lento"

### 3. Coleta — 9 análises (3-5 páginas)

Para cada uma das 9 camadas do framework, traga:
- **O que mediu:** qual DMV/script rodou
- **Resultado:** tabela de top 5-10 do que importa
- **Interpretação:** 1 parágrafo conectando ao motor

Não copie todas as queries do material. Faça o trabalho de **seleção** — qual evidência importa para o caso específico que você está investigando.

### 4. Hipótese principal (1 página)

Em UMA frase: qual a causa raiz mais provável do sintoma?

Em 1 parágrafo: como as evidências das 9 análises convergem para essa hipótese? (Se não convergem, você ainda não tem hipótese — volte para coletar mais.)

### 5. Hipóteses alternativas (½ página)

Você descartou outras hipóteses. Liste 2-3 e por que descartou (com evidência).

Bom diagnóstico é tanto "o que é" quanto "o que provei que NÃO é".

### 6. Recomendações (1 página)

3 níveis:
- **Imediato** (24h): o que aliviar o sintoma sem mudança estrutural
- **Curto prazo** (1-2 semanas): mudanças estruturais necessárias
- **Médio/longo** (1-3 meses): mudanças arquiteturais

Cada recomendação tem:
- **O quê:** descrição técnica
- **Por quê:** evidência das análises
- **Risco:** o que pode dar errado
- **Como medir sucesso:** métrica concreta

### 7. O que falta investigar (½ página)

Honestidade. O que você não conseguiu investigar nesta análise? Por quê? O que faria com mais tempo / acesso?

### 8. Anexos

- Scripts customizados que você criou
- Outputs completos (não só top N) se relevantes
- XMLs de deadlock se houver
- Capturas de plano se relevantes

---

## Apresentação (semana 8)

15 minutos:
- 2 min: contexto + sintoma
- 6 min: 2-3 evidências principais (não tente cobrir tudo)
- 3 min: hipótese principal + porque você acredita nela
- 2 min: recomendações
- 2 min: Q&A com colegas

---

## Critérios de avaliação

- [ ] Diagnóstico baseado em evidência, não opinião
- [ ] Framework aplicado de forma completa (pelo menos 7 das 9 análises)
- [ ] Hipótese principal é defensável e coerente
- [ ] Recomendações são acionáveis e proporcionais à severidade
- [ ] Honestidade sobre limites do trabalho
- [ ] Apresentação executável para CTO/IT Manager

---

## Anti-padrões frequentes

- ❌ Pular para "vamos adicionar índices" (recomendação) sem terminar diagnóstico
- ❌ Confundir "wait stats" com "lista de causas" (waits são sintomas)
- ❌ Recomendar mudanças sem mensurar baseline
- ❌ Apresentar 80 slides de outputs sem síntese
- ❌ Diluir hipótese ("pode ser X, pode ser Y, pode ser Z") em vez de comprometer-se com a melhor

---

## Bônus (não obrigatório)

Se conseguir aplicar uma das recomendações entre semana 7 e 8, traga o **antes/depois** quantificado. É a evidência mais forte de competência.

---

## Submissão

- Documento PDF/Markdown em Discord `#projeto-final` até 48h antes da semana 8
- Apresentação ao vivo na semana 8
- Versão revisada após feedback (até 1 semana depois) para certificado

---

## O que você leva (mesmo se não apresentar perfeito)

Este projeto é **seu**. O relatório que você produz aqui pode (e deve) virar:
- Documento técnico interno na sua empresa
- Base para conversa de carreira / promoção
- Conteúdo para LinkedIn (anonimizado)
- Portfolio para consultoria futura

Trate como produto, não como tarefa de curso.
