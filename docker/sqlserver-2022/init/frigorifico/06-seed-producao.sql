-- 06-seed-producao.sql
-- Gera 5 anos de dados de produção (2020-2024).
-- AnimalAbatido: ~15M linhas. Tempo estimado: 15-25 min.
SET NOCOUNT ON;
USE FrigorificoABC;
GO

-- ─── TurnoProducao: 5475 turnos (1825 dias × 3 turnos) ────────────────────────
IF NOT EXISTS (SELECT 1 FROM Producao.TurnoProducao WHERE data_turno = '2020-01-01')
BEGIN
    DECLARE @supervisores TABLE (turno TINYINT, nome VARCHAR(100));
    INSERT @supervisores VALUES (1,'Carlos Mendes'),(2,'Ana Rodrigues'),(3,'João Silva');

    ;WITH Datas AS (
        SELECT TOP 1826
               DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, '2020-01-01') AS dt
        FROM sys.all_objects a CROSS JOIN sys.all_objects b
    )
    INSERT INTO Producao.TurnoProducao (data_turno, turno, supervisor, capacidade)
    SELECT d.dt, s.turno, s.nome, 300
    FROM Datas d
    CROSS JOIN @supervisores s
    WHERE d.dt <= '2024-12-31';

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' turnos inseridos.';
END
GO

-- ─── OrdemAbate: 3 linhas × 5475 turnos = 16.425 ordens ───────────────────────
IF NOT EXISTS (SELECT 1 FROM Producao.OrdemAbate WHERE data_abate = '2020-01-01')
BEGIN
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
    WHERE lp.tipo = 'bovino';

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' ordens de abate inseridas.';
END
GO

-- ─── LoteAnimal: 10 lotes × 16.425 ordens = 164.250 lotes ─────────────────────
IF NOT EXISTS (SELECT 1 FROM Producao.LoteAnimal WHERE num_lote LIKE 'LOTE-2020-%')
BEGIN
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
    )
    INSERT INTO Producao.LoteAnimal (ordem_id, num_lote, origem_estado, gta_numero, qtd_animais, peso_total_kg)
    SELECT ordem_id, num_lote, uf, gta, qtd, peso
    FROM Lotes;

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' lotes inseridos.';
END
GO

-- ─── AnimalAbatido: 90 animais × 164.250 lotes ≈ 14.78M linhas ────────────────
-- Inserção em bateladas de 500 lotes para controle de memória e progresso.
IF NOT EXISTS (SELECT 1 FROM Producao.AnimalAbatido WHERE id = 1)
BEGIN
    DECLARE @min_lote INT, @max_lote INT, @batch INT = 500;
    SELECT @min_lote = MIN(id), @max_lote = MAX(id) FROM Producao.LoteAnimal;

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
            'CAR' + RIGHT('0000000' + CAST(la.id * 90 + n.n AS VARCHAR(7)), 7),
            oa.data_abate,
            oa.turno_id
        FROM Producao.LoteAnimal la
        JOIN Producao.OrdemAbate oa ON oa.id = la.ordem_id
        CROSS APPLY (
            SELECT TOP 90 ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n
            FROM sys.all_objects
        ) n
        WHERE la.id BETWEEN @min_lote AND @min_lote + @batch - 1;

        SET @min_lote = @min_lote + @batch;

        IF @min_lote % 10000 < @batch
            PRINT CAST(GETDATE() AS VARCHAR) + ' — lote_id até ' + CAST(@min_lote AS VARCHAR);
    END

    DECLARE @total_animais BIGINT;
    SELECT @total_animais = COUNT_BIG(*) FROM Producao.AnimalAbatido;
    PRINT 'AnimalAbatido: ' + CAST(@total_animais AS VARCHAR) + ' linhas.';
END
GO

-- ─── Rendimento: 4 cortes por ordem ───────────────────────────────────────────
IF NOT EXISTS (SELECT 1 FROM Producao.Rendimento WHERE ordem_id = 1)
BEGIN
    INSERT INTO Producao.Rendimento (ordem_id, descricao_corte, peso_bruto_kg, peso_liquido_kg)
    SELECT
        o.id,
        corte.nome,
        CAST(o.qtd_realizada * 0.52 * (0.85 + (ABS(CHECKSUM(NEWID())) % 15) * 0.01) AS DECIMAL(10,2)),
        CAST(o.qtd_realizada * 0.52 * (0.85 + (ABS(CHECKSUM(NEWID())) % 15) * 0.01) * 0.95 AS DECIMAL(10,2))
    FROM Producao.OrdemAbate o
    CROSS JOIN (VALUES ('Traseiro'),('Dianteiro'),('Costela'),('Miúdos')) corte(nome);

    PRINT CAST(@@ROWCOUNT AS VARCHAR) + ' registros de rendimento inseridos.';
END
GO

PRINT '=== SEED PRODUCAO CONCLUIDO ===';
GO
