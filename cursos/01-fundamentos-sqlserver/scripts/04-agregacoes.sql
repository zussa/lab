/*
  Módulo 4 – Agregações, GROUP BY, HAVING e Window Functions
  Banco: WideWorldImporters
*/
USE [WideWorldImporters];
GO

-- ── Bloco 4.1: Funções de agregação básicas ───────────────────────────────
SELECT
    COUNT(*)                AS [Total Pedidos],
    COUNT(DISTINCT CustomerID) AS [Clientes Únicos],
    MIN(OrderDate)          AS [Primeiro Pedido],
    MAX(OrderDate)          AS [Último Pedido]
FROM Sales.Orders;


-- ── Bloco 4.2: GROUP BY ───────────────────────────────────────────────────
-- Pedidos por ano e mês
SELECT
    YEAR(OrderDate)         AS [Ano],
    MONTH(OrderDate)        AS [Mês],
    COUNT(*)                AS [Total Pedidos]
FROM Sales.Orders
GROUP BY YEAR(OrderDate), MONTH(OrderDate)
ORDER BY Ano, Mês;


-- ── Bloco 4.3: HAVING ────────────────────────────────────────────────────
-- Clientes com mais de 30 pedidos
SELECT
    c.CustomerName,
    COUNT(o.OrderID)        AS [Total Pedidos]
FROM Sales.Customers c
JOIN Sales.Orders    o ON o.CustomerID = c.CustomerID
GROUP BY c.CustomerName
HAVING COUNT(o.OrderID) > 30
ORDER BY [Total Pedidos] DESC;


-- ── Bloco 4.4: Faturamento mensal ────────────────────────────────────────
SELECT
    YEAR(i.InvoiceDate)                     AS [Ano],
    MONTH(i.InvoiceDate)                    AS [Mês],
    SUM(il.Quantity * il.UnitPrice)         AS [Faturamento],
    COUNT(DISTINCT i.InvoiceID)             AS [Faturas],
    COUNT(DISTINCT i.CustomerID)            AS [Clientes]
FROM Sales.Invoices     i
JOIN Sales.InvoiceLines il ON il.InvoiceID = i.InvoiceID
GROUP BY YEAR(i.InvoiceDate), MONTH(i.InvoiceDate)
ORDER BY Ano, Mês;


-- ── Bloco 4.5: ROLLUP — subtotais automáticos ────────────────────────────
SELECT
    ISNULL(CAST(YEAR(OrderDate) AS NVARCHAR), 'TOTAL') AS [Ano],
    COUNT(*)                                            AS [Pedidos]
FROM Sales.Orders
GROUP BY ROLLUP(YEAR(OrderDate))
ORDER BY YEAR(OrderDate);


-- ── Bloco 4.6: Window Functions ──────────────────────────────────────────
-- ROW_NUMBER, RANK, DENSE_RANK

-- Top 3 produtos por categoria de estoque
SELECT *
FROM (
    SELECT
        sg.StockGroupName,
        s.StockItemName,
        s.UnitPrice,
        ROW_NUMBER() OVER (
            PARTITION BY sg.StockGroupName
            ORDER BY s.UnitPrice DESC
        ) AS Rank
    FROM Warehouse.StockItems              s
    JOIN Warehouse.StockItemStockGroups    sg2 ON sg2.StockItemID    = s.StockItemID
    JOIN Warehouse.StockGroups             sg  ON sg.StockGroupID    = sg2.StockGroupID
) ranked
WHERE Rank <= 3
ORDER BY StockGroupName, Rank;


-- Acumulado de pedidos por data (running total)
SELECT
    OrderDate,
    COUNT(*)                        AS [Pedidos no Dia],
    SUM(COUNT(*)) OVER (
        ORDER BY OrderDate
        ROWS UNBOUNDED PRECEDING
    )                               AS [Acumulado]
FROM Sales.Orders
GROUP BY OrderDate
ORDER BY OrderDate;


-- Comparação com período anterior (LAG)
WITH Mensal AS (
    SELECT
        YEAR(OrderDate)  AS Ano,
        MONTH(OrderDate) AS Mes,
        COUNT(*)         AS Pedidos
    FROM Sales.Orders
    GROUP BY YEAR(OrderDate), MONTH(OrderDate)
)
SELECT
    Ano, Mes, Pedidos,
    LAG(Pedidos, 1) OVER (ORDER BY Ano, Mes) AS [Mês Anterior],
    Pedidos - LAG(Pedidos, 1) OVER (ORDER BY Ano, Mes) AS [Variação]
FROM Mensal
ORDER BY Ano, Mes;


-- ── EXERCÍCIOS ────────────────────────────────────────────────────────────
/*
  Ex 1: Qual o top 5 de produtos mais vendidos em QUANTIDADE (não em valor)?
        Use Sales.InvoiceLines. Inclua o nome do produto.

  Ex 2: Qual o ticket médio por CustomerCategory por ano?
        Ticket médio = SUM(Quantity * UnitPrice) / COUNT(DISTINCT InvoiceID)

  Ex 3: Use RANK() para classificar vendedores pelo número de pedidos em 2015.
        Mostre: nome do vendedor, pedidos em 2015, ranking.

  Ex 4: Calcule o percentual de participação de cada produto no faturamento total.
        SUM(valor_produto) / SUM(valor_total_geral) * 100
        Dica: use SUM() OVER() como denominador.
*/
