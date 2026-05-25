-- 08-seed-vendas.sql
SET NOCOUNT ON;
USE FrigorificoABC;
GO

-- Pedidos: ~200 por dia × 1826 dias = ~365K registros
IF NOT EXISTS (SELECT 1 FROM Vendas.Pedido WHERE id = 1)
BEGIN
    DECLARE @min INT = 1, @max INT = 1826, @dia DATE;

    WHILE @min <= @max
    BEGIN
        SET @dia = DATEADD(DAY, @min - 1, '2020-01-01');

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

        SET @min = @min + 1;

        IF @min % 100 = 0
            PRINT CAST(GETDATE() AS VARCHAR) + ' — dia ' + CAST(@min AS VARCHAR) + ' de 1826';
    END

    DECLARE @totPed INT = (SELECT COUNT(*) FROM Vendas.Pedido);
    PRINT 'Pedido: ' + CAST(@totPed AS VARCHAR) + ' linhas.';
END
GO

-- ItemPedido: 8 itens por pedido
IF NOT EXISTS (SELECT 1 FROM Vendas.ItemPedido WHERE id = 1)
BEGIN
    DECLARE @pmin INT, @pmax INT, @pbatch INT = 2000;
    SELECT @pmin = MIN(id), @pmax = MAX(id) FROM Vendas.Pedido;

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
        WHERE p.id BETWEEN @pmin AND @pmin + @pbatch - 1;

        SET @pmin = @pmin + @pbatch;
    END

    -- Atualiza valor_total
    UPDATE Vendas.Pedido
    SET valor_total = (
        SELECT ISNULL(SUM(valor_item), 0)
        FROM Vendas.ItemPedido
        WHERE pedido_id = Vendas.Pedido.id
    );

    DECLARE @totIt INT = (SELECT COUNT(*) FROM Vendas.ItemPedido);
    PRINT 'ItemPedido: ' + CAST(@totIt AS VARCHAR) + ' linhas.';
END
GO

-- NotaFiscal: 1 por pedido
IF NOT EXISTS (SELECT 1 FROM Vendas.NotaFiscal WHERE id = 1)
BEGIN
    INSERT INTO Vendas.NotaFiscal (pedido_id, numero_nf, serie, dt_emissao, valor_total, chave_acesso, status)
    SELECT
        id,
        id,
        '001',
        DATEADD(HOUR, 2, dt_pedido),
        valor_total,
        RIGHT('00000000000000000000000000000000000000000000' + CAST(id AS VARCHAR), 44),
        1
    FROM Vendas.Pedido;

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' notas fiscais inseridas.';
END
GO

-- Expedicao: 95% das NFs
IF NOT EXISTS (SELECT 1 FROM Vendas.Expedicao WHERE id = 1)
BEGIN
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
    WHERE nf.id % 20 <> 0;

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' expedicoes inseridas.';
END
GO

PRINT '=== SEED VENDAS CONCLUIDO ===';
GO
