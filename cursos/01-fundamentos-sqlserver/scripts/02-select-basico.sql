/*
  Módulo 2 – SELECT Básico
  Banco: WideWorldImporters
*/
USE [WideWorldImporters];
GO

-- ── Bloco 2.1: SELECT simples ─────────────────────────────────────────────
SELECT TOP 10
    StockItemID,
    StockItemName,
    UnitPrice,
    QuantityPerOuter,
    IsChillerStock
FROM Warehouse.StockItems
ORDER BY UnitPrice DESC;


-- ── Bloco 2.2: Colunas calculadas e alias ────────────────────────────────
SELECT TOP 20
    StockItemName                               AS [Produto],
    UnitPrice                                   AS [Preço Unit],
    QuantityPerOuter                            AS [Qtd/Embalagem],
    UnitPrice * QuantityPerOuter                AS [Valor Embalagem],
    CASE IsChillerStock
        WHEN 1 THEN 'Refrigerado'
        ELSE        'Normal'
    END                                         AS [Armazenamento]
FROM Warehouse.StockItems
ORDER BY UnitPrice * QuantityPerOuter DESC;


-- ── Bloco 2.3: WHERE com operadores ──────────────────────────────────────
-- Produtos com preço entre $5 e $50
SELECT StockItemName, UnitPrice
FROM Warehouse.StockItems
WHERE UnitPrice BETWEEN 5 AND 50
ORDER BY UnitPrice;

-- Produtos com "USB" no nome
SELECT StockItemName, UnitPrice
FROM Warehouse.StockItems
WHERE StockItemName LIKE '%USB%';

-- Produtos de fornecedores específicos
SELECT StockItemName, SupplierID
FROM Warehouse.StockItems
WHERE SupplierID IN (1, 2, 4)
ORDER BY SupplierID;


-- ── Bloco 2.4: Filtro de datas ────────────────────────────────────────────
-- Pedidos de 2016
SELECT TOP 20
    OrderID,
    CustomerID,
    OrderDate,
    ExpectedDeliveryDate
FROM Sales.Orders
WHERE OrderDate >= '2016-01-01'
  AND OrderDate <  '2017-01-01'   -- preferível a YEAR(OrderDate) = 2016
ORDER BY OrderDate;

-- Pedidos do último mês disponível nos dados
DECLARE @MaxDate DATE = (SELECT MAX(OrderDate) FROM Sales.Orders);
SELECT COUNT(*) AS [Pedidos no último mês]
FROM Sales.Orders
WHERE OrderDate >= DATEADD(MONTH, -1, @MaxDate);


-- ── Bloco 2.5: NULL ───────────────────────────────────────────────────────
-- Pedidos com comentário
SELECT OrderID, Comments
FROM Sales.Orders
WHERE Comments IS NOT NULL
ORDER BY OrderID;

-- Tratando NULL com ISNULL / COALESCE
SELECT
    OrderID,
    ISNULL(Comments, '(sem comentário)')   AS Comentario,
    COALESCE(Comments, '(sem comentário)') AS Comentario2
FROM Sales.Orders
ORDER BY OrderID;


-- ── Bloco 2.6: DISTINCT ───────────────────────────────────────────────────
-- Quantos clientes distintos fizeram pedidos?
SELECT COUNT(DISTINCT CustomerID) AS [Clientes com Pedidos]
FROM Sales.Orders;

-- Anos com pedidos
SELECT DISTINCT YEAR(OrderDate) AS [Ano]
FROM Sales.Orders
ORDER BY Ano;


-- ── EXERCÍCIOS ────────────────────────────────────────────────────────────
/*
  Ex 1: Liste todos os clientes cujo CustomerName começa com "Wingtip".
        Inclua CustomerID, CustomerName, CreditLimit, AccountOpenedDate.

  Ex 2: Quais StockItems têm QuantityPerOuter > 20 E UnitPrice > 10?
        Ordene por UnitPrice decrescente.

  Ex 3: Quantos pedidos foram feitos em cada ano? Use YEAR(OrderDate).
        Dica: GROUP BY.

  Ex 4: Liste os 5 itens mais recentes adicionados ao catálogo
        (use ValidFrom em Warehouse.StockItems se disponível, ou StockItemID).
*/
