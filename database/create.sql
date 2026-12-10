-- Run against master. Refuse to reuse or overwrite an existing database.
IF DB_ID(N'Mizan') IS NOT NULL
    THROW 51101, 'Mizan already exists. Use a new empty database name for reproducibility tests.', 1;
CREATE DATABASE Mizan;
GO
