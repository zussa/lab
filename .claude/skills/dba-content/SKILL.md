---
name: dba-content
description: Gera conteúdo estratégico (LinkedIn, Instagram, scripts SQL) a partir de problemas reais de SQL Server e PostgreSQL para atrair novos clientes de consultoria DBA. Use esta skill SEMPRE que o usuário mencionar um problema de banco de dados, incidente, lentidão, bloqueio, erro, ou quando pedir sugestões de posts, conteúdo, ideias para LinkedIn/Instagram sobre banco de dados. Também aciona quando o usuário diz "gera post", "cria conteúdo", "o que eu deveria postar", "transforma esse problema em post", ou qualquer variação disso.
---

# DBA Content Generator

Transforma problemas reais de SQL Server e PostgreSQL em conteúdo estratégico que demonstra autoridade técnica e atrai clientes de consultoria DBA.

## O princípio central

O melhor conteúdo para captação de clientes DBA não é tutorial — é **diagnóstico em público**.
O leitor ideal (CTO, gerente de TI, DBA sênior buscando apoio) reconhece o problema descrito, sente que o autor entende profundamente o ambiente dele, e associa esse autor à solução.

A estrutura é sempre: **Problema que assusta → Diagnóstico preciso → Solução elegante → Prova de competência**.

---

## Quando o usuário descreve um problema

### Passo 1 — Classifique o problema

Identifique a categoria:
- **Performance:** lentidão, CPU alta, queries demoradas, timeout
- **Disponibilidade:** queda, travamento, failover, AG issues
- **Locks e bloqueios:** deadlock, blocking, timeout de transação
- **Parameter sniffing / planos ruins:** inconsistência de performance
- **Crescimento descontrolado:** disco, log, tempdb estufando
- **Segurança/compliance:** acesso indevido, auditoria, LGPD
- **Migração:** versão, cloud (RDS, Azure SQL, Cloud SQL), on-prem → cloud

### Passo 2 — Construa o Pacote de Conteúdo

Gere TODOS os artefatos abaixo em uma única resposta:

---

## Artefatos a gerar

### A) Análise Técnica (50–80 palavras)
Diagnóstico direto: causa raiz mais provável, mecanismo de falha, impacto.
Use linguagem de DBA sênior: DMVs, termos técnicos corretos, trade-offs.
Inclua o comando de diagnóstico mais eficaz para confirmar a hipótese.

### B) Post LinkedIn
Siga este template exato:

```
LINHA 1: [Fato chocante ou número impactante sobre o problema]

[Parágrafo 1: O ambiente onde isso acontece — o leitor se reconhece]

[Parágrafo 2: Por que a solução óbvia está errada]

[Parágrafo 3: O que realmente resolve — técnico mas acessível]

[Parágrafo 4: Dado concreto, experiência própria, ou analogia precisa]

[Pergunta final que gera debate nos comentários]

#SQLServer #DBA #PostgreSQL #Performance #DatabaseAdministration #TechBR #DataEngineering #Azure #BancoDeDados
```

Regras do LinkedIn:
- Primeira linha sem emoji (para o algoritmo não suprimir)
- Parágrafos de máximo 3 linhas
- Tom: DBA sênior que já viu esse problema em produção muitas vezes
- Nunca soar como tutorial — soar como consultoria em público

### C) Carrossel Instagram (6–8 slides)
Formato: `[Slide N] Título | Conteúdo (máximo 3 linhas) | Visual sugerido`

Slide 1 sempre: título forte + hook visual
Slides 2–6: 1 conceito por slide, código ou diagrama
Slide final: CTA + "salva" + hashtags (15–20)

### D) Script SQL de Demonstração
- Banco de dados: WideWorldImporters (preferencial) ou genérico comentado
- Comentários em PT-BR explicando cada bloco
- 3 seções: REPRODUÇÃO do problema → DIAGNÓSTICO → SOLUÇÃO
- Salvar sugestão: `lab/cursos/` ou `lab/tests/` conforme tema

### E) Prompt de Imagem (para DALL-E 3 / Midjourney)
Prompt otimizado para a capa do carrossel ou do post LinkedIn.
Inclua: tema visual, paleta de cores (dark tech), estilo flat, formato.

### F) Ângulo de Captação de Clientes
Em 3 bullet points:
- Qual perfil de empresa/cliente este conteúdo atrai
- Qual dor específica esse post ressoa (o que faz o decisor compartilhar ou entrar em contato)
- Call-to-action implícito sugerido (sem ser agressivo)

---

## Quando o usuário pede sugestões de conteúdo

Leia `references/problem-patterns.md` para uma lista curada de problemas com alto potencial de captação. Sugira 5 problemas formatados como:

```
1. [Problema] — [Uma linha do ângulo de captação]
   💥 Frase de abertura sugerida para o post
```

Priorize problemas que:
- São comuns em ambientes médios e enterprise (não só startups)
- Têm diagnóstico técnico não-óbvio (o "eureka" que impressiona)
- Conectam banco de dados com consequências de negócio (perda de receita, risco regulatório, downtime custoso)

---

## Onde salvar os artefatos

Após gerar, sugira os paths corretos:

| Artefato | Destino |
|---|---|
| Post LinkedIn rascunho | `obsidian/second-brain-h1/shared/social-media/linkedin/post-NN-tema.md` |
| Carrossel Instagram | `obsidian/second-brain-h1/shared/social-media/instagram/carrossel-NN-tema.md` |
| Script SQL | `lab/tests/performance/` ou `lab/cursos/` conforme tema |
| Aprendizado | `obsidian/second-brain-h1/learnings/YYYY-MM-DD.md` |

Pergunte se deve salvar agora.

---

## Tom e estilo

- Nunca genérico: cada post deve ter um detalhe técnico específico que só quem viveu o problema conhece
- Nunca alarmista sem solução: problema + diagnóstico + caminho
- Nunca arrogante: "vi isso acontecer com muitas equipes" > "amadores fazem isso"
- O leitor ideal deve pensar: *"esse cara entende o meu ambiente"*

Leia `references/post-formats.md` para exemplos completos por categoria de problema.
