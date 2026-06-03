# Exercício 2 — Mapear o Buffer Pool

**Módulo:** 3 (Memory Architecture)
**Tempo estimado:** 60-75 minutos
**Pré-requisitos:** lab rodando; leitura do módulo 3; scripts 03-memory-buffer-pool.sql

---

## Contexto

O CTO da empresa pergunta: "Por que precisamos de 384 GB de RAM? O servidor está usando mesmo tudo isso?". Resposta esperada: não emocional. Mostre o que está em buffer pool, o que está em plan cache, o que vai para memory grants. Justifique cada GB.

## Objetivo

Produzir um **mapa de memória** do SQL Server. Para cada categoria, mostrar quanto está alocado e por quê.

---

## Passos

### Passo 1 — Top memory clerks (10min)

Rode o **bloco 3.1**. Liste os 5 maiores consumidores:

| # | Clerk Type | Clerk Name | MB | % do total |
|---|---|---|---|---|
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |
| 4 | | | | |
| 5 | | | | |

### Passo 2 — Buffer pool por database (10min)

Rode o **bloco 3.2**. Responda:

- Database que mais ocupa buffer pool: __
- Páginas em cache: __
- % dirty (modificadas, ainda não persistidas): __

Pergunta: faz sentido esse DB estar ocupando esse % do buffer pool dado o workload?

### Passo 3 — PLE (Page Life Expectancy) (15min)

Rode o **bloco 3.3**. Para cada NUMA node:

| NUMA Node | PLE (s) |
|---|---|
| | |
| | |

Calcule:
- **Buffer pool size:** __ GB (top memory clerks, BUFFERPOOL)
- **PLE saudável esperado** (fórmula: `(BP_GB / 4) * 300`): __ s
- **PLE real / PLE saudável:** __ %

Interpretação: PLE acima do esperado → folga de memória. Abaixo → pressão.

### Passo 4 — Plan cache (10min)

Rode os **blocos 3.4 + 3.5**.

Responda:
- Tamanho do plan cache total: __ MB
- % de single-use plans: __ %
- Veredito sobre `optimize for ad hoc workloads` (atual: __, recomendado: __)

### Passo 5 — Memory grants (10min)

Rode o **bloco 3.6** e o **bloco 3.7**.

- Há grants ativos? Quantos? Algum em wait?
- Resource semaphore: target memory __, available __, waiters __

Se houver waiters, qual é o root cause provável?

### Passo 6 — Relatório para CTO (15min)

Produza tabela explicativa:

```
Memória total da instância:   384 GB
  Buffer pool (dados em cache):  ___ GB (___%)
  Plan cache:                    ___ GB (___%)
  Lock manager:                  ___ GB (___%)
  Memory grants reservados:      ___ GB (___%)
  Outros clerks:                 ___ GB (___%)
  Não alocada (free):            ___ GB (___%)
```

Em UMA frase: o que aconteceria se reduzíssemos para 256 GB?

---

## Critérios de avaliação

- [ ] Identifica top 5 clerks corretamente
- [ ] Calcula PLE esperado pela fórmula moderna (não usa "300")
- [ ] Identifica plan cache bloat se existir
- [ ] Resposta para o CTO é defensável tecnicamente

## Anti-padrões

- ❌ Usar "PLE > 300 = OK" sem ajustar para tamanho do buffer pool
- ❌ Não diferenciar plan cache de buffer pool
- ❌ Recomendar reduzir memória sem evidência de underutilization

---

## Submissão

Discord, canal `#exercicio-02`.
