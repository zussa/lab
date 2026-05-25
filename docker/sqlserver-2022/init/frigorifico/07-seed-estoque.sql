-- 07-seed-estoque.sql
-- Gera MovimentacaoEstoque derivado da produção e SaldoEstoque dos últimos 90 dias.
SET NOCOUNT ON;
USE FrigorificoABC;
GO

IF NOT EXISTS (SELECT 1 FROM Estoque.MovimentacaoEstoque WHERE id = 1)
BEGIN
    DECLARE @min INT, @max INT, @batch INT = 1000;
    DECLARE @lastId BIGINT, @prevId BIGINT;
    DECLARE @produtos TABLE (id SMALLINT, categoria VARCHAR(40));
    INSERT @produtos SELECT id, categoria FROM Estoque.ProdutoEstoque WHERE categoria <> 'Subproduto';

    SELECT @min = MIN(id), @max = MAX(id) FROM Producao.OrdemAbate;

    WHILE @min <= @max
    BEGIN
        -- Captura o último id antes do INSERT de entradas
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
        WHERE o.id BETWEEN @min AND @min + @batch - 1;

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

    DECLARE @totMov INT = (SELECT COUNT(*) FROM Estoque.MovimentacaoEstoque);
    PRINT 'MovimentacaoEstoque: ' + CAST(@totMov AS VARCHAR) + ' linhas.';
END
GO

-- SaldoEstoque: snapshot diário dos últimos 90 dias
IF NOT EXISTS (SELECT 1 FROM Estoque.SaldoEstoque WHERE id = 1)
BEGIN
    ;WITH Dias AS (
        SELECT TOP 90
            DATEADD(DAY, -ROW_NUMBER() OVER (ORDER BY (SELECT NULL)), CAST(GETDATE() AS DATE)) AS dt
        FROM sys.all_objects
    )
    INSERT INTO Estoque.SaldoEstoque (produto_id, camara_id, data_saldo, qtd_kg, lote_producao)
    SELECT
        p.id,
        c.id,
        d.dt,
        CAST(1000 + (ABS(CHECKSUM(NEWID())) % 50000) AS DECIMAL(14,2)),
        'SALDO-' + CONVERT(VARCHAR(8), d.dt, 112)
    FROM Estoque.ProdutoEstoque p
    CROSS JOIN Estoque.CamaraFria c
    CROSS JOIN Dias d;

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' saldos diarios inseridos.';
END
GO

PRINT '=== SEED ESTOQUE CONCLUIDO ===';
GO
