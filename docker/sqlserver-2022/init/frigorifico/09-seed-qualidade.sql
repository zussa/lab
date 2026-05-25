-- 09-seed-qualidade.sql
SET NOCOUNT ON;
USE FrigorificoABC;
GO

-- InspecaoSIF: 1 por animal abatido (~9.8M linhas — leva tempo)
IF NOT EXISTS (SELECT 1 FROM Qualidade.InspecaoSIF WHERE id = 1)
BEGIN
    DECLARE @min INT, @max INT, @batch INT = 50000;
    SELECT @min = MIN(id), @max = MAX(id) FROM Producao.AnimalAbatido;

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
        WHERE aa.id BETWEEN @min AND @min + @batch - 1;

        SET @min = @min + @batch;

        IF @min % 1000000 < @batch
            PRINT CAST(GETDATE() AS VARCHAR) + ' — InspecaoSIF: animal_id ate ' + CAST(@min AS VARCHAR);
    END

    DECLARE @totSif INT = (SELECT COUNT(*) FROM Qualidade.InspecaoSIF);
    PRINT 'InspecaoSIF: ' + CAST(@totSif AS VARCHAR) + ' linhas.';
END
GO

-- LaudoLaboratorial: 2 laudos por lote
IF NOT EXISTS (SELECT 1 FROM Qualidade.LaudoLaboratorial WHERE id = 1)
BEGIN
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
    CROSS JOIN (VALUES ('microbiologico', 3),('quimico', 5)) tipo(nome, prazo);

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' laudos inseridos.';
END
GO

-- CertificacaoLote: 20% dos lotes
IF NOT EXISTS (SELECT 1 FROM Qualidade.CertificacaoLote WHERE id = 1)
BEGIN
    INSERT INTO Qualidade.CertificacaoLote (lote_id, tipo, validade, orgao_certificador, numero_certificado)
    SELECT
        la.id,
        CASE la.id % 3 WHEN 0 THEN 'halal' WHEN 1 THEN 'exportacao' ELSE 'kosher' END,
        DATEADD(YEAR, 1, oa.data_abate),
        CASE la.id % 3 WHEN 0 THEN 'CIBAL' WHEN 1 THEN 'MAPA' ELSE 'ORK' END,
        'CERT-' + RIGHT('00000000' + CAST(la.id AS VARCHAR(8)), 8)
    FROM Producao.LoteAnimal la
    JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
    WHERE la.id % 5 = 0;

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' certificacoes inseridas.';
END
GO

-- RastreabilidadeLote: lote -> produto -> NF -> cliente
IF NOT EXISTS (SELECT 1 FROM Qualidade.RastreabilidadeLote WHERE id = 1)
BEGIN
    DECLARE @rmin INT, @rmax INT, @rbatch INT = 5000;
    SELECT @rmin = MIN(id), @rmax = MAX(id) FROM Producao.LoteAnimal;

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
        CROSS APPLY (SELECT TOP 1 id, cliente_id FROM Vendas.Pedido WHERE id = (la.id % 365200) + 1) p
        CROSS APPLY (SELECT TOP 1 id FROM Vendas.NotaFiscal WHERE pedido_id = p.id) nf
        WHERE la.id BETWEEN @rmin AND @rmin + @rbatch - 1;

        SET @rmin = @rmin + @rbatch;
    END

    DECLARE @totR INT = (SELECT COUNT(*) FROM Qualidade.RastreabilidadeLote);
    PRINT CAST(@totR AS VARCHAR) + ' registros de rastreabilidade inseridos.';
END
GO

PRINT '=== SEED QUALIDADE CONCLUIDO ===';
GO
