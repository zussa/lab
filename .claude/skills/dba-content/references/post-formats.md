# Post Formats — Exemplos Completos por Categoria

Referência de posts completos por tipo de problema.
Use como baseline para ajustar tom e estrutura.

---

## Categoria: Performance (LinkedIn)

**Exemplo para PS-06 — Missing Index:**

```
47 minutos para fechar o mês. 8 segundos depois de um índice.

Recebi a ligação na quinta-feira à tarde. "O fechamento mensal tá levando quase 1 hora, o pessoal de controladoria não consegue trabalhar."

Entrei no servidor. Primeira coisa: sys.dm_db_missing_index_details.

O optimizer estava pedindo um índice naquela tabela há 3 meses. Estimativa de impacto: 99.2%. Ninguém havia olhado.

Mas o detalhe que a maioria perde: o índice sugerido cobria as colunas de filtro (WHERE). O que faltava era o INCLUDE com as colunas do SELECT. Sem o INCLUDE, o SQL ainda ia fazer key lookup para cada linha.

CREATE INDEX [IX_Fechamento_Data_Empresa]
ON dbo.Lancamentos (DataLancamento, EmpresaID)
INCLUDE (Valor, TipoLancamento, Status);

47 minutos → 8 segundos. Com os dados todos. Sem alterar uma linha de código.

Quantas queries no seu ambiente têm um índice assim esperando para ser criado?

#SQLServer #PerformanceTuning #DBA #DatabaseAdministration #SQL #TechBR #DataEngineering
```

---

## Categoria: Disponibilidade (LinkedIn)

**Exemplo para PS-03 — Transaction Log:**

```
O disco de log encheu às 3h17. A causa estava aberta desde segunda às 9h.

Um dos cenários mais comuns que encontro em ambientes legados: transaction log crescendo sem parar, backup sendo feito todo dia, mas o arquivo não para de crescer.

A causa que ninguém procura no lugar certo: uma transação aberta esperando.

SELECT session_id, open_transaction_count, login_time, host_name, program_name
FROM sys.dm_exec_sessions
WHERE open_transaction_count > 0;

Naquela quinta-feira, o resultado mostrou uma sessão aberta desde segunda-feira, 9h02, de um processo batch que tinha travado silenciosamente.

O backup de log não consegue truncar a porção ativa do log. Então não importa quantos backups você faça — o log vai crescer até o disco encher.

Kill na sessão, backup de log, log truncado em 30 segundos.

O backup existia. O monitoramento de transações abertas não.

Você monitora open transactions no seu ambiente?

#SQLServer #DBA #DatabaseAdministration #HighAvailability #TransactionLog #TechBR
```

---

## Categoria: Segurança/Compliance (LinkedIn)

**Exemplo para PS-02 — NOLOCK:**

```
O relatório de fechamento do mês estava errado. A diferença era de R$400 mil.

A causa: WITH(NOLOCK) em todas as queries de relatório.

NOLOCK (leitura suja) permite ler dados de transações que ainda não foram confirmadas. Se uma transação de venda é revertida após a leitura, você contabilizou uma venda que nunca existiu.

Em queries de OLTP isso passa despercebido. Em relatório financeiro, é auditoria.

A solução que a maioria desconhece: habilitar RCSI.

ALTER DATABASE [MeuBanco] SET READ_COMMITTED_SNAPSHOT ON;

Com RCSI ativo:
→ Readers não bloqueiam writers
→ Você lê a versão commitada mais recente dos dados
→ Sem NOLOCK. Sem leitura suja. Sem relatório errado.

O custo é espaço adicional no tempdb para versioning — que normalmente é 5-10% do tamanho do banco. Vale muito a pena.

Você tem NOLOCK espalhado no seu codebase?

#SQLServer #DBA #Compliance #DatabaseAdministration #LGPD #FinancialData #TechBR
```

---

## Categoria: Migração/Cloud (LinkedIn)

**Exemplo genérico — Migração on-prem → Azure SQL:**

```
A migração levou 3 meses. O ambiente ficou 40% mais lento no primeiro dia em produção.

Quando migrei um ambiente de SQL Server on-prem para Azure SQL, encontrei o problema mais comum que existe nesse cenário: compatibility level.

O banco foi restaurado com compatibility level 110 (SQL Server 2012). O Azure SQL rodando em hardware moderno mas se comportando como 2012.

Com compatibility level 110, o Query Optimizer usa o CE (Cardinality Estimator) legado. Estimativas ruins, planos ruins, performance ruim.

ALTER DATABASE [MeuBanco] SET COMPATIBILITY_LEVEL = 160; -- SQL Server 2022

Antes de fazer isso em produção: Query Store ativado, métricas de baseline coletadas, e um plano de rollback. A mudança do CE pode regredir algumas queries específicas.

Mas no geral: migrar o hardware sem migrar o optimizer é jogar fora metade do benefício.

Você verificou o compatibility level após a última migração?

#Azure #SQLServer #CloudMigration #DBA #DatabaseAdministration #AzureSQL #TechBR
```

---

## Carrossel Instagram — Estrutura visual por categoria

### Performance
- Slide 1: número chocante em fonte grande (ex: "47min → 8seg")
- Slides 2-3: o problema visível vs causa raiz não-óbvia
- Slide 4: o diagnóstico (query de 3 linhas)
- Slide 5: a solução (código com syntax highlight)
- Slide 6: resultado + CTA

### Disponibilidade
- Slide 1: timeline do incidente ("3h17 — disco cheio")
- Slides 2-4: a causa raiz passo a passo
- Slide 5: o comando que teria prevenido
- Slide 6: lista de verificação + CTA

### Segurança
- Slide 1: consequência de negócio (não técnica)
- Slides 2-3: como o risco acontece
- Slide 4: como verificar se você está exposto
- Slide 5: a correção
- Slide 6: CTA + "compartilha com seu time"

---

## Fórmulas de abertura testadas

Por categoria, frases de abertura com alta taxa de parada de scroll:

**Performance:**
- "X [unidade] para [tarefa crítica]. [Número de solução] depois de [ação simples]."
- "Sua query está lenta porque o SQL Server está 'lembrando' do parâmetro errado."
- "[N] vezes mais lento em produção do que em dev. A causa está em uma linha."

**Disponibilidade:**
- "O backup existia. O restore não funcionou. [Causa em uma linha]."
- "[Horário] — disco cheio. O problema estava aberto desde [dia]."
- "O AG tinha 99.9% de uptime. O secondary estava [N] horas atrás."

**Segurança:**
- "O relatório estava errado por [valor]. A causa: WITH(NOLOCK)."
- "[N] anos de dados expostos. O usuário tinha db_owner 'temporariamente'."

**Geral (qualquer categoria):**
- "Recebi a ligação [quando]. O problema estava lá desde [quando]."
- "A solução levou [tempo]. O diagnóstico levou [tempo menor]. A causa: [surpresa]."
