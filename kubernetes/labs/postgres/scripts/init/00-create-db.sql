-- Executado contra: banco postgres
-- Idempotente: não recria se já existir
SELECT 'CREATE DATABASE marketplace OWNER labadmin'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'marketplace')\gexec
