-- 05-seed-reference.sql
SET NOCOUNT ON;
USE FrigorificoABC;
GO

-- Linhas de produção
INSERT INTO Producao.LinhaProducao (nome, tipo, status)
SELECT nome, tipo, status
FROM (VALUES
    ('Linha Bovinos A', 'bovino', CAST(1 AS TINYINT)),
    ('Linha Bovinos B', 'bovino', CAST(1 AS TINYINT)),
    ('Linha Suínos',    'suino',  CAST(1 AS TINYINT))
) v(nome, tipo, status)
WHERE NOT EXISTS (SELECT 1 FROM Producao.LinhaProducao t WHERE t.nome = v.nome);

-- Câmaras frias
INSERT INTO Estoque.CamaraFria (nome, tipo, capacidade_kg, temperatura_min, temperatura_max)
SELECT nome, tipo, capacidade_kg, temperatura_min, temperatura_max
FROM (VALUES
    ('Câmara Resfriada 1', 'resfriado', CAST(500000 AS DECIMAL(12,2)), CAST(0  AS DECIMAL(5,2)), CAST(4   AS DECIMAL(5,2))),
    ('Câmara Resfriada 2', 'resfriado', CAST(500000 AS DECIMAL(12,2)), CAST(0  AS DECIMAL(5,2)), CAST(4   AS DECIMAL(5,2))),
    ('Câmara Congelada 1', 'congelado', CAST(800000 AS DECIMAL(12,2)), CAST(-25 AS DECIMAL(5,2)), CAST(-18 AS DECIMAL(5,2))),
    ('Câmara Congelada 2', 'congelado', CAST(800000 AS DECIMAL(12,2)), CAST(-25 AS DECIMAL(5,2)), CAST(-18 AS DECIMAL(5,2))),
    ('Câmara Congelada 3', 'congelado', CAST(600000 AS DECIMAL(12,2)), CAST(-25 AS DECIMAL(5,2)), CAST(-18 AS DECIMAL(5,2)))
) v(nome, tipo, capacidade_kg, temperatura_min, temperatura_max)
WHERE NOT EXISTS (SELECT 1 FROM Estoque.CamaraFria t WHERE t.nome = v.nome);

-- Produtos (cortes bovinos)
INSERT INTO Estoque.ProdutoEstoque (cod_produto, descricao, categoria, unidade, peso_medio_kg, sif_registro)
SELECT cod_produto, descricao, categoria, unidade, peso_medio_kg, sif_registro
FROM (VALUES
    ('BOV-PICANHA',   'Picanha Bovina',          'Corte Nobre', 'KG', CAST(1.200 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-CONTRAFILE','Contrafilé Bovino',        'Corte Nobre', 'KG', CAST(4.500 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-ALCATRA',   'Alcatra Bovina',           'Corte Nobre', 'KG', CAST(3.800 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-COXAO-M',   'Coxão Mole Bovino',        'Traseiro',    'KG', CAST(5.200 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-COXAO-D',   'Coxão Duro Bovino',        'Traseiro',    'KG', CAST(4.800 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-PATINHO',   'Patinho Bovino',            'Traseiro',    'KG', CAST(3.200 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-LAGARTO',   'Lagarto Bovino',            'Traseiro',    'KG', CAST(2.800 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-FRALDINHA', 'Fraldinha Bovina',          'Dianteiro',   'KG', CAST(1.500 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-PALHETA',   'Paleta Bovina',             'Dianteiro',   'KG', CAST(6.000 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-ACEM',      'Acém Bovino',               'Dianteiro',   'KG', CAST(5.500 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-COSTELA',   'Costela Bovina',            'Costela',     'KG', CAST(8.000 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-MIOLO-AL',  'Miolo de Alcatra',          'Corte Nobre', 'KG', CAST(1.800 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-MAMINHA',   'Maminha Bovina',            'Traseiro',    'KG', CAST(1.200 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-BISTECA',   'Bisteca Bovina',            'Corte Nobre', 'KG', CAST(0.350 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-MOIDO-PTR', 'Carne Moída Patinho (PTR)', 'Processado',  'KG', CAST(0.500 AS DECIMAL(8,3)), 'SIF-001'),
    ('SUC-MORCILLA',  'Morcilha Suína',            'Embutido',    'KG', CAST(0.300 AS DECIMAL(8,3)), 'SIF-002'),
    ('SUC-LOMBO',     'Lombo Suíno',               'Corte Nobre', 'KG', CAST(4.000 AS DECIMAL(8,3)), 'SIF-002'),
    ('BOV-MIUDO-FIG', 'Fígado Bovino',             'Miúdo',       'KG', CAST(4.000 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-MIUDO-COR', 'Coração Bovino',            'Miúdo',       'KG', CAST(1.800 AS DECIMAL(8,3)), 'SIF-001'),
    ('BOV-SEBO',      'Sebo Bovino Industrial',    'Subproduto',  'KG', CAST(1.000 AS DECIMAL(8,3)), NULL)  -- subproduto sem registro SIF
) v(cod_produto, descricao, categoria, unidade, peso_medio_kg, sif_registro)
WHERE NOT EXISTS (SELECT 1 FROM Estoque.ProdutoEstoque t WHERE t.cod_produto = v.cod_produto);

-- Clientes (5000 registros sintéticos)
IF NOT EXISTS (SELECT 1 FROM Vendas.Cliente WHERE cnpj = '00000001000013')
INSERT INTO Vendas.Cliente (razao_social, cnpj, segmento, uf, cidade, limite_credito, status)
SELECT
    'Cliente ' + CAST(n AS VARCHAR(4)) + ' ' + seg,
    RIGHT('00000000000000' + CAST(n * 13 + 1000000 AS VARCHAR(14)), 14),
    seg,
    uf,
    cidade,
    CAST((n % 10 + 1) * 50000 AS DECIMAL(14,2)),
    1
FROM (
    SELECT TOP 5000
        ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS n,
        CASE ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 4
            WHEN 0 THEN 'supermercado'
            WHEN 1 THEN 'atacado'
            WHEN 2 THEN 'exportacao'
            ELSE 'industria'
        END AS seg,
        CASE ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 5
            WHEN 0 THEN 'SP' WHEN 1 THEN 'MG' WHEN 2 THEN 'RS'
            WHEN 3 THEN 'PR' ELSE 'RJ'
        END AS uf,
        CASE ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) % 5
            WHEN 0 THEN 'São Paulo' WHEN 1 THEN 'Belo Horizonte'
            WHEN 2 THEN 'Porto Alegre' WHEN 3 THEN 'Curitiba' ELSE 'Rio de Janeiro'
        END AS cidade
    FROM sys.all_objects a CROSS JOIN sys.all_objects b
) x;

PRINT 'Dados de referência inseridos: linhas, câmaras, produtos, clientes';
GO
