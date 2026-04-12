# Performance – Scripts de Diagnóstico

Scripts para análise de performance em ambientes de lab e produção.
Baseados no fluxo: **Waits → Queries → Planos → Root Cause**.

| Script | O que faz |
|---|---|
| `01-wait-stats.sql` | Top waits acumulados desde o último restart |
| `02-top-queries-cpu.sql` | Top 20 queries por CPU (DMV + Query Store) |
| `03-missing-indexes.sql` | Missing indexes com impacto estimado |
| `04-parameter-sniffing.sql` | Detecta variação excessiva de planos por parâmetro |
| `05-query-store-regressed.sql` | Queries com regressão de plano no Query Store |
