-- 99-seed-grow.sql
-- Adiciona 2 anos de dados (2025-2026) para cenários de tuning mais exigentes.
-- Executar sob demanda; NÃO faz parte do run-all.sh.
-- AnimalAbatido: ~3.9M linhas. InspecaoSIF: ~3.9M linhas. Tempo estimado: 20-35 min.
SET NOCOUNT ON;
USE FrigorificoABC;
GO

-- ─── Idempotency guard ────────────────────────────────────────────────────────
IF EXISTS (SELECT 1 FROM Producao.TurnoProducao WHERE YEAR(data_turno) = 2025)
BEGIN
    PRINT '99-seed-grow.sql: dados 2025-2026 ja existem, pulando.';
    RETURN;
END
GO

SET NOCOUNT ON;

-- ─── TurnoProducao: 730 dias × 3 turnos = 2.190 turnos ───────────────────────
PRINT '--- Gerando TurnoProducao 2025-2026 ---';

DECLARE @supervisores TABLE (turno TINYINT, nome VARCHAR(100));
INSERT @supervisores VALUES (1,'Carlos Mendes'),(2,'Ana Rodrigues'),(3,'João Silva');

;WITH Datas AS (
    SELECT TOP 731
           DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, '2025-01-01') AS dt
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
)
INSERT INTO Producao.TurnoProducao (data_turno, turno, supervisor, capacidade)
SELECT d.dt, s.turno, s.nome, 300
FROM Datas d
CROSS JOIN @supervisores s
WHERE d.dt <= '2026-12-31'
  AND NOT EXISTS (SELECT 1 FROM Producao.TurnoProducao t2
                  WHERE t2.data_turno = d.dt AND t2.turno = s.turno);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' turnos inseridos.';
GO

-- ─── OrdemAbate: 3 linhas × 2.190 turnos = 6.570 ordens ──────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando OrdemAbate 2025-2026 ---';

INSERT INTO Producao.OrdemAbate (data_abate, linha_id, turno_id, qtd_prevista, qtd_realizada, status)
SELECT
    tp.data_turno,
    lp.id,
    tp.id,
    CAST(250 + (ABS(CHECKSUM(NEWID())) % 100) AS SMALLINT),
    CAST(240 + (ABS(CHECKSUM(NEWID())) % 100) AS SMALLINT),
    2  -- concluída
FROM Producao.TurnoProducao tp
CROSS JOIN Producao.LinhaProducao lp
WHERE YEAR(tp.data_turno) IN (2025, 2026)
  AND lp.tipo = 'bovino'
  AND NOT EXISTS (SELECT 1 FROM Producao.OrdemAbate oa2
                  WHERE oa2.turno_id = tp.id AND oa2.linha_id = lp.id);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' ordens de abate inseridas.';
GO

-- ─── LoteAnimal: 10 lotes × novas ordens = ~65.700 lotes ─────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando LoteAnimal 2025-2026 ---';

;WITH Lotes AS (
    SELECT
        o.id                           AS ordem_id,
        n.n                            AS seq,
        'LOTE-' + CAST(YEAR(o.data_abate) AS CHAR(4))
        + '-' + RIGHT('000000' + CAST(o.id * 10 + n.n AS VARCHAR(6)), 6) AS num_lote,
        CASE (o.id * n.n) % 5
            WHEN 0 THEN 'MT' WHEN 1 THEN 'GO' WHEN 2 THEN 'MS'
            WHEN 3 THEN 'MG' ELSE 'PR'
        END AS uf,
        'GTA-' + RIGHT('00000000' + CAST(ABS(CHECKSUM(NEWID())) % 99999999 + 1 AS VARCHAR(8)), 8) AS gta,
        CAST(80 + (ABS(CHECKSUM(NEWID())) % 20) AS SMALLINT) AS qtd,
        CAST((80 + (ABS(CHECKSUM(NEWID())) % 20)) * (450 + (ABS(CHECKSUM(NEWID())) % 100)) AS DECIMAL(10,2)) AS peso
    FROM Producao.OrdemAbate o
    CROSS APPLY (SELECT TOP 10 ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
                 FROM sys.all_objects) n
    WHERE YEAR(o.data_abate) IN (2025, 2026)
)
INSERT INTO Producao.LoteAnimal (ordem_id, num_lote, origem_estado, gta_numero, qtd_animais, peso_total_kg)
SELECT ordem_id, num_lote, uf, gta, qtd, peso
FROM Lotes
WHERE NOT EXISTS (SELECT 1 FROM Producao.LoteAnimal la2 WHERE la2.num_lote = Lotes.num_lote);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' lotes inseridos.';
GO

-- ─── AnimalAbatido: 90 animais × novos lotes ≈ 3.9M linhas ──────────────────
-- Inserção em bateladas de 500 lotes para controle de memória e progresso.
SET NOCOUNT ON;
PRINT '--- Gerando AnimalAbatido 2025-2026 (bateladas de 500 lotes) ---';

DECLARE @min_lote BIGINT, @max_lote BIGINT, @batch BIGINT = 500;

-- Selects only lotes from 2025-2026 ordens
SELECT @min_lote = MIN(la.id), @max_lote = MAX(la.id)
FROM Producao.LoteAnimal la
JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
WHERE YEAR(oa.data_abate) IN (2025, 2026);

WHILE @min_lote <= @max_lote
BEGIN
    INSERT INTO Producao.AnimalAbatido
           (lote_id, brinco_sisbov, peso_entrada_kg, peso_carcaca_kg,
            status_sif, cod_carcaca, dt_abate, turno_id)
    SELECT
        la.id,
        RIGHT('000000000000000'
            + CAST(ABS(CHECKSUM(NEWID())) % 900000000000000 + 100000000000000 AS VARCHAR(15)), 15),
        CAST(380 + (ABS(CHECKSUM(NEWID())) % 220) AS DECIMAL(8,2)),
        CAST(210 + (ABS(CHECKSUM(NEWID())) % 120) AS DECIMAL(8,2)),
        CASE ABS(CHECKSUM(NEWID())) % 100
            WHEN 0 THEN 2          -- 1% condenado
            WHEN 1 THEN 3          -- 1% parcial
            ELSE 1                 -- 98% aprovado
        END,
        'CAR' + RIGHT('00000000' + CAST(la.id * 90 + n.n AS VARCHAR(8)), 8),
        oa.data_abate,
        oa.turno_id
    FROM Producao.LoteAnimal la
    JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
    CROSS APPLY (
        SELECT TOP 90 ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
        FROM sys.all_objects
    ) n
    WHERE la.id BETWEEN @min_lote AND @min_lote + @batch - 1
      AND YEAR(oa.data_abate) IN (2025, 2026);

    SET @min_lote = @min_lote + @batch;

    IF @min_lote % 10000 < @batch
        PRINT CAST(GETDATE() AS VARCHAR) + ' — lote_id até ' + CAST(@min_lote AS VARCHAR);
END

DECLARE @total_animais BIGINT;
SELECT @total_animais = COUNT_BIG(*)
FROM Producao.AnimalAbatido aa
JOIN Producao.LoteAnimal la ON la.id = aa.lote_id
JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
WHERE YEAR(oa.data_abate) IN (2025, 2026);
PRINT 'AnimalAbatido 2025-2026: ' + CAST(@total_animais AS VARCHAR) + ' novas linhas.';
GO

-- ─── Rendimento: 4 cortes por nova ordem ─────────────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando Rendimento 2025-2026 ---';

INSERT INTO Producao.Rendimento (ordem_id, descricao_corte, peso_bruto_kg, peso_liquido_kg)
SELECT
    o.id,
    corte.nome,
    CAST(o.qtd_realizada * 0.52 * (0.85 + (ABS(CHECKSUM(NEWID())) % 15) * 0.01) AS DECIMAL(10,2)),
    CAST(o.qtd_realizada * 0.52 * (0.85 + (ABS(CHECKSUM(NEWID())) % 15) * 0.01) * 0.95 AS DECIMAL(10,2))
FROM Producao.OrdemAbate o
CROSS JOIN (VALUES ('Traseiro'),('Dianteiro'),('Costela'),('Miúdos')) corte(nome)
WHERE YEAR(o.data_abate) IN (2025, 2026)
  AND NOT EXISTS (SELECT 1 FROM Producao.Rendimento r2
                  WHERE r2.ordem_id = o.id AND r2.descricao_corte = corte.nome);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' registros de rendimento inseridos.';
GO

-- ─── MovimentacaoEstoque: derivado das novas ordens ───────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando MovimentacaoEstoque 2025-2026 ---';

DECLARE @min BIGINT, @max BIGINT, @batch BIGINT = 1000;
DECLARE @lastId BIGINT, @prevId BIGINT;
DECLARE @produtos TABLE (id SMALLINT, categoria VARCHAR(40));
INSERT @produtos SELECT id, categoria FROM Estoque.ProdutoEstoque WHERE categoria <> 'Subproduto';

SELECT @min = MIN(id), @max = MAX(id)
FROM Producao.OrdemAbate
WHERE YEAR(data_abate) IN (2025, 2026);

WHILE @min <= @max
BEGIN
    SELECT @prevId = ISNULL(MAX(id), 0) FROM Estoque.MovimentacaoEstoque;

    -- Entradas: produção -> câmara (1 linha por produto por ordem)
    INSERT INTO Estoque.MovimentacaoEstoque
           (produto_id, camara_id, tipo, qtd_kg, lote_producao, dt_movimento, nf_referencia, operador_login)
    SELECT
        p.id,
        CASE WHEN p.categoria IN ('Corte Nobre','Traseiro') THEN 1 + (o.id % 2) ELSE 3 + (o.id % 3) END,
        'entrada',
        CAST(o.qtd_realizada * CASE p.categoria
            WHEN 'Corte Nobre' THEN 0.06 + (ABS(CHECKSUM(NEWID())) % 4) * 0.01
            WHEN 'Traseiro'    THEN 0.10 + (ABS(CHECKSUM(NEWID())) % 5) * 0.01
            WHEN 'Dianteiro'   THEN 0.12 + (ABS(CHECKSUM(NEWID())) % 4) * 0.01
            ELSE 0.04 + (ABS(CHECKSUM(NEWID())) % 3) * 0.01
        END AS DECIMAL(12,2)),
        'LOTE-' + CAST(YEAR(o.data_abate) AS CHAR(4))
        + '-' + RIGHT('000000' + CAST(o.id * 10 AS VARCHAR(6)), 6),
        DATEADD(HOUR, 2 + tp.turno * 4, CAST(o.data_abate AS DATETIME2)),
        NULL,
        'operador.estoque' + CAST(o.id % 5 + 1 AS VARCHAR)
    FROM Producao.OrdemAbate o
    JOIN Producao.TurnoProducao tp ON tp.id = o.turno_id
    CROSS JOIN @produtos p
    WHERE o.id BETWEEN @min AND @min + @batch - 1
      AND YEAR(o.data_abate) IN (2025, 2026);

    -- Saídas: 70% das entradas saem para expedição
    INSERT INTO Estoque.MovimentacaoEstoque
           (produto_id, camara_id, tipo, qtd_kg, lote_producao, dt_movimento, nf_referencia, operador_login)
    SELECT
        produto_id,
        camara_id,
        'saida',
        CAST(qtd_kg * (0.65 + (ABS(CHECKSUM(NEWID())) % 25) * 0.01) AS DECIMAL(12,2)),
        lote_producao,
        DATEADD(HOUR, 4 + ABS(CHECKSUM(NEWID())) % 48, dt_movimento),
        'NF' + RIGHT('000000000' + CAST(ABS(CHECKSUM(NEWID())) % 999999999 AS VARCHAR(9)), 9),
        'expedicao.user' + CAST(ABS(CHECKSUM(NEWID())) % 8 + 1 AS VARCHAR)
    FROM Estoque.MovimentacaoEstoque
    WHERE id > @prevId
      AND tipo = 'entrada'
      AND ABS(CHECKSUM(NEWID())) % 100 < 70;

    SET @min = @min + @batch;

    IF @min % 5000 < @batch
        PRINT CAST(GETDATE() AS VARCHAR) + ' — ordem_id ate ' + CAST(@min AS VARCHAR);
END

DECLARE @totMov BIGINT = (SELECT COUNT_BIG(*) FROM Estoque.MovimentacaoEstoque);
PRINT 'MovimentacaoEstoque total: ' + CAST(@totMov AS VARCHAR) + ' linhas.';
GO

-- ─── Pedido: 200/dia × 730 dias = 146.000 pedidos ────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando Pedidos 2025-2026 ---';

DECLARE @min INT = 1, @max INT = 730, @dia DATE;

WHILE @min <= @max
BEGIN
    SET @dia = DATEADD(DAY, @min - 1, '2025-01-01');

    IF NOT EXISTS (SELECT 1 FROM Vendas.Pedido WHERE CAST(dt_pedido AS DATE) = @dia)
    BEGIN
        INSERT INTO Vendas.Pedido (cliente_id, dt_pedido, dt_entrega_prevista, status, valor_total, vendedor_login, cond_pagamento)
        SELECT TOP 200
            (ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 5000) + 1,
            DATEADD(HOUR, 8 + ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 10, CAST(@dia AS DATETIME2)),
            DATEADD(DAY, 3 + ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 7, @dia),
            2,
            0,
            'vendedor' + CAST(ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 10 + 1 AS VARCHAR),
            CASE ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 3
                WHEN 0 THEN 'a vista'
                WHEN 1 THEN '30 dias'
                ELSE '60 dias'
            END
        FROM sys.all_objects a CROSS JOIN sys.all_objects b;
    END

    SET @min = @min + 1;

    IF @min % 100 = 0
        PRINT CAST(GETDATE() AS VARCHAR) + ' — dia ' + CAST(@min AS VARCHAR) + ' de 730';
END

DECLARE @totPed BIGINT = (SELECT COUNT_BIG(*) FROM Vendas.Pedido);
PRINT 'Pedido total: ' + CAST(@totPed AS VARCHAR) + ' linhas.';
GO

-- ─── ItemPedido: 8 itens por novo pedido ─────────────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando ItemPedido 2025-2026 ---';

DECLARE @pmin BIGINT, @pmax BIGINT, @pbatch BIGINT = 2000;

-- Only process pedidos from 2025-2026 (no ItemPedido yet for them)
SELECT @pmin = MIN(p.id), @pmax = MAX(p.id)
FROM Vendas.Pedido p
WHERE YEAR(p.dt_pedido) IN (2025, 2026)
  AND NOT EXISTS (SELECT 1 FROM Vendas.ItemPedido ip WHERE ip.pedido_id = p.id);

WHILE @pmin <= @pmax
BEGIN
    INSERT INTO Vendas.ItemPedido (pedido_id, produto_id, qtd_kg, preco_unit, desconto_pct)
    SELECT
        p.id,
        prod.id,
        CAST(100 + (ABS(CHECKSUM(NEWID())) % 9900) AS DECIMAL(10,2)),
        CAST(8 + (ABS(CHECKSUM(NEWID())) % 42) AS DECIMAL(10,4)),
        CAST(ABS(CHECKSUM(NEWID())) % 15 AS DECIMAL(5,2))
    FROM Vendas.Pedido p
    CROSS APPLY (
        SELECT TOP 8 id
        FROM Estoque.ProdutoEstoque
        ORDER BY NEWID()
    ) prod
    WHERE p.id BETWEEN @pmin AND @pmin + @pbatch - 1
      AND YEAR(p.dt_pedido) IN (2025, 2026);

    SET @pmin = @pmin + @pbatch;
END

-- Atualiza valor_total dos novos pedidos
UPDATE Vendas.Pedido
SET valor_total = (
    SELECT ISNULL(SUM(valor_item), 0)
    FROM Vendas.ItemPedido
    WHERE pedido_id = Vendas.Pedido.id
)
WHERE YEAR(dt_pedido) IN (2025, 2026);

DECLARE @totIt BIGINT = (SELECT COUNT_BIG(*) FROM Vendas.ItemPedido);
PRINT 'ItemPedido total: ' + CAST(@totIt AS VARCHAR) + ' linhas.';
GO

-- ─── NotaFiscal: 1 por novo pedido ───────────────────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando NotaFiscal 2025-2026 ---';

INSERT INTO Vendas.NotaFiscal (pedido_id, numero_nf, serie, dt_emissao, valor_total, chave_acesso, status)
SELECT
    p.id,
    p.id,
    '001',
    DATEADD(HOUR, 2, p.dt_pedido),
    p.valor_total,
    RIGHT('00000000000000000000000000000000000000000000' + CAST(p.id AS VARCHAR), 44),
    1
FROM Vendas.Pedido p
WHERE YEAR(p.dt_pedido) IN (2025, 2026)
  AND NOT EXISTS (SELECT 1 FROM Vendas.NotaFiscal nf WHERE nf.pedido_id = p.id);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' notas fiscais inseridas.';
GO

-- ─── Expedicao: 95% das novas NFs ────────────────────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando Expedicao 2025-2026 ---';

INSERT INTO Vendas.Expedicao (nf_id, placa_veiculo, motorista_cpf, dt_saida, dt_entrega, status)
SELECT
    nf.id,
    CHAR(65 + nf.id % 26) + CHAR(65 + (nf.id/26) % 26) + CHAR(65 + (nf.id/676) % 26)
    + RIGHT('0000' + CAST(nf.id % 9999 AS VARCHAR(4)), 4),
    RIGHT('00000000000' + CAST(nf.id * 7 + 10000000000 AS VARCHAR(11)), 11),
    DATEADD(HOUR, 4, nf.dt_emissao),
    DATEADD(DAY, 1 + nf.id % 3, CAST(nf.dt_emissao AS DATE)),
    2
FROM Vendas.NotaFiscal nf
JOIN Vendas.Pedido p ON p.id = nf.pedido_id
WHERE YEAR(p.dt_pedido) IN (2025, 2026)
  AND nf.id % 20 <> 0
  AND NOT EXISTS (SELECT 1 FROM Vendas.Expedicao e WHERE e.nf_id = nf.id);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' expedicoes inseridas.';
GO

-- ─── InspecaoSIF: 1 por novo AnimalAbatido (~3.9M) — bateladas de 50.000 ─────
SET NOCOUNT ON;
PRINT '--- Gerando InspecaoSIF 2025-2026 (bateladas de 50.000) ---';

DECLARE @min BIGINT, @max BIGINT, @batch BIGINT = 50000;

-- Range of new AnimalAbatido IDs (from 2025-2026 lotes)
SELECT @min = MIN(aa.id), @max = MAX(aa.id)
FROM Producao.AnimalAbatido aa
JOIN Producao.LoteAnimal la ON la.id = aa.lote_id
JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
WHERE YEAR(oa.data_abate) IN (2025, 2026);

WHILE @min <= @max
BEGIN
    INSERT INTO Qualidade.InspecaoSIF
           (animal_id, inspetor_login, dt_inspecao, resultado, motivo_condenacao, cod_condenacao)
    SELECT
        aa.id,
        'inspetor.sif' + CAST(aa.id % 8 + 1 AS VARCHAR),
        DATEADD(MINUTE, 30 + aa.id % 60, CAST(aa.dt_abate AS DATETIME2)),
        aa.status_sif,
        CASE aa.status_sif
            WHEN 2 THEN 'Lesao traumatica'
            WHEN 3 THEN 'Contaminacao parcial'
            ELSE NULL
        END,
        CASE aa.status_sif
            WHEN 2 THEN 'CON-001'
            WHEN 3 THEN 'CON-003'
            ELSE NULL
        END
    FROM Producao.AnimalAbatido aa
    JOIN Producao.LoteAnimal la ON la.id = aa.lote_id
    JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
    WHERE aa.id BETWEEN @min AND @min + @batch - 1
      AND YEAR(oa.data_abate) IN (2025, 2026)
      AND NOT EXISTS (SELECT 1 FROM Qualidade.InspecaoSIF s WHERE s.animal_id = aa.id);

    SET @min = @min + @batch;

    IF @min % 1000000 < @batch
        PRINT CAST(GETDATE() AS VARCHAR) + ' — InspecaoSIF: animal_id ate ' + CAST(@min AS VARCHAR);
END

DECLARE @totSif BIGINT = (SELECT COUNT_BIG(*) FROM Qualidade.InspecaoSIF);
PRINT 'InspecaoSIF total: ' + CAST(@totSif AS VARCHAR) + ' linhas.';
GO

-- ─── LaudoLaboratorial: 2 laudos por novo lote ───────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando LaudoLaboratorial 2025-2026 ---';

INSERT INTO Qualidade.LaudoLaboratorial
       (lote_id, tipo_analise, dt_coleta, dt_resultado, resultado, aprovado, laboratorio, responsavel_tecnico)
SELECT
    la.id,
    tipo.nome,
    oa.data_abate,
    DATEADD(DAY, tipo.prazo, oa.data_abate),
    CASE WHEN la.id % 50 = 0 THEN 'Fora do limite - requer investigacao' ELSE 'Dentro dos parametros' END,
    CASE WHEN la.id % 50 = 0 THEN 0 ELSE 1 END,
    'LabControl ' + CAST(la.id % 3 + 1 AS VARCHAR),
    'Dr. Responsavel ' + CAST(la.id % 5 + 1 AS VARCHAR)
FROM Producao.LoteAnimal la
JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
CROSS JOIN (VALUES ('microbiologico', 3),('quimico', 5)) tipo(nome, prazo)
WHERE YEAR(oa.data_abate) IN (2025, 2026)
  AND NOT EXISTS (SELECT 1 FROM Qualidade.LaudoLaboratorial ll WHERE ll.lote_id = la.id);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' laudos inseridos.';
GO

-- ─── CertificacaoLote: 20% dos novos lotes ───────────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando CertificacaoLote 2025-2026 ---';

INSERT INTO Qualidade.CertificacaoLote (lote_id, tipo, validade, orgao_certificador, numero_certificado)
SELECT
    la.id,
    CASE la.id % 3 WHEN 0 THEN 'halal' WHEN 1 THEN 'exportacao' ELSE 'kosher' END,
    DATEADD(YEAR, 1, oa.data_abate),
    CASE la.id % 3 WHEN 0 THEN 'CIBAL' WHEN 1 THEN 'MAPA' ELSE 'ORK' END,
    'CERT-' + RIGHT('00000000' + CAST(la.id AS VARCHAR(8)), 8)
FROM Producao.LoteAnimal la
JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
WHERE YEAR(oa.data_abate) IN (2025, 2026)
  AND la.id % 5 = 0
  AND NOT EXISTS (SELECT 1 FROM Qualidade.CertificacaoLote cl WHERE cl.lote_id = la.id);

PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' certificacoes inseridas.';
GO

-- ─── RastreabilidadeLote: novos lotes ────────────────────────────────────────
SET NOCOUNT ON;
PRINT '--- Gerando RastreabilidadeLote 2025-2026 ---';

DECLARE @rmin BIGINT, @rmax BIGINT, @rbatch BIGINT = 5000;

SELECT @rmin = MIN(la.id), @rmax = MAX(la.id)
FROM Producao.LoteAnimal la
JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
WHERE YEAR(oa.data_abate) IN (2025, 2026);

WHILE @rmin <= @rmax
BEGIN
    INSERT INTO Qualidade.RastreabilidadeLote
           (lote_origem_id, produto_id, nf_id, cliente_id, dt_rastreio, status_recall)
    SELECT
        la.id,
        (la.id % 19) + 1,
        nf.id,
        p.cliente_id,
        DATEADD(HOUR, 24, CAST(oa.data_abate AS DATETIME2)),
        CASE
            WHEN la.id % 500 = 0 THEN 2
            WHEN la.id % 2000 = 0 THEN 3
            ELSE 1
        END
    FROM Producao.LoteAnimal la
    JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
    OUTER APPLY (SELECT TOP 1 id, cliente_id FROM Vendas.Pedido WHERE id = (la.id % 365200) + 1) p
    OUTER APPLY (SELECT TOP 1 id FROM Vendas.NotaFiscal WHERE pedido_id = p.id) nf
    WHERE la.id BETWEEN @rmin AND @rmin + @rbatch - 1
      AND YEAR(oa.data_abate) IN (2025, 2026)
      AND p.id IS NOT NULL
      AND nf.id IS NOT NULL
      AND NOT EXISTS (SELECT 1 FROM Qualidade.RastreabilidadeLote rl WHERE rl.lote_origem_id = la.id);

    SET @rmin = @rmin + @rbatch;
END

DECLARE @totR BIGINT = (SELECT COUNT_BIG(*) FROM Qualidade.RastreabilidadeLote);
PRINT CAST(@totR AS VARCHAR) + ' registros de rastreabilidade total.';
GO

-- ─── Contagens finais ─────────────────────────────────────────────────────────
SET NOCOUNT OFF;
PRINT '=== 99-SEED-GROW CONCLUIDO ===';

SELECT 'Producao.TurnoProducao'           AS tabela, COUNT_BIG(*) AS total FROM Producao.TurnoProducao;
SELECT 'Producao.OrdemAbate'              AS tabela, COUNT_BIG(*) AS total FROM Producao.OrdemAbate;
SELECT 'Producao.LoteAnimal'              AS tabela, COUNT_BIG(*) AS total FROM Producao.LoteAnimal;
SELECT 'Producao.AnimalAbatido'           AS tabela, COUNT_BIG(*) AS total FROM Producao.AnimalAbatido;
SELECT 'Estoque.MovimentacaoEstoque'      AS tabela, COUNT_BIG(*) AS total FROM Estoque.MovimentacaoEstoque;
SELECT 'Vendas.Pedido'                    AS tabela, COUNT_BIG(*) AS total FROM Vendas.Pedido;
SELECT 'Vendas.ItemPedido'               AS tabela, COUNT_BIG(*) AS total FROM Vendas.ItemPedido;
SELECT 'Vendas.NotaFiscal'               AS tabela, COUNT_BIG(*) AS total FROM Vendas.NotaFiscal;
SELECT 'Vendas.Expedicao'                AS tabela, COUNT_BIG(*) AS total FROM Vendas.Expedicao;
SELECT 'Qualidade.InspecaoSIF'           AS tabela, COUNT_BIG(*) AS total FROM Qualidade.InspecaoSIF;
SELECT 'Qualidade.LaudoLaboratorial'     AS tabela, COUNT_BIG(*) AS total FROM Qualidade.LaudoLaboratorial;
SELECT 'Qualidade.CertificacaoLote'      AS tabela, COUNT_BIG(*) AS total FROM Qualidade.CertificacaoLote;
SELECT 'Qualidade.RastreabilidadeLote'   AS tabela, COUNT_BIG(*) AS total FROM Qualidade.RastreabilidadeLote;
GO
